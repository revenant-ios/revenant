#import "RevenantMCPrivate.h"
#import "../TLS/RevenantSecProtocolOptions.h"
#import "../TLS/RevenantTLS/RevenantTLSEngine.h"
#import <Security/SecureTransport.h>
#import <arpa/inet.h>
#import <errno.h>
#import <fcntl.h>
#import <netdb.h>
#import <netinet/in.h>
#import <poll.h>
#import <sys/socket.h>
#import <unistd.h>

static const NSTimeInterval kRevenantWriteStall = 30;

static BOOL revenant_connect_one(const struct sockaddr *address, socklen_t length, NSDate *deadline, int *out)
{
    int descriptor = socket(address->sa_family, SOCK_STREAM, 0);
    if (descriptor < 0) {
        return NO;
    }
    int one = 1;
    setsockopt(descriptor, SOL_SOCKET, SO_NOSIGPIPE, &one, sizeof one);
    int flags = fcntl(descriptor, F_GETFL, 0);
    fcntl(descriptor, F_SETFL, flags | O_NONBLOCK);
    BOOL connected = connect(descriptor, address, length) == 0;
    if (!connected && errno == EINPROGRESS) {
        NSTimeInterval remaining = [deadline timeIntervalSinceNow];
        int milliseconds = remaining > 0 ? (int)(remaining * 1000) : 0;
        struct pollfd entry = {.fd = descriptor, .events = POLLOUT, .revents = 0};
        if (milliseconds > 0 && poll(&entry, 1, milliseconds) == 1) {
            int error = 0;
            socklen_t size = sizeof error;
            getsockopt(descriptor, SOL_SOCKET, SO_ERROR, &error, &size);
            connected = error == 0;
        }
    }
    if (!connected) {
        close(descriptor);
        return NO;
    }
    fcntl(descriptor, F_SETFL, flags);
    *out = descriptor;
    return YES;
}

int RevenantMCConnectAny(NSArray *addresses, NSDate *deadline)
{
    for (NSData *address in addresses) {
        int descriptor = -1;
        if ([deadline timeIntervalSinceNow] <= 0) {
            break;
        }
        if (revenant_connect_one(address.bytes, (socklen_t)address.length, deadline, &descriptor)) {
            return descriptor;
        }
    }
    return -1;
}

NSArray *RevenantMCAddresses(NSString *host, uint16_t port)
{
    if (host.length == 0) {
        return @[];
    }
    struct addrinfo hints = {0};
    hints.ai_family = AF_UNSPEC;
    hints.ai_socktype = SOCK_STREAM;
    hints.ai_flags = AI_NUMERICHOST;
    struct addrinfo *found = NULL;
    NSString *service = [NSString stringWithFormat:@"%u", (unsigned)port];
    if (getaddrinfo(host.UTF8String, service.UTF8String, &hints, &found) != 0) {
        return @[];
    }
    NSMutableArray *addresses = [NSMutableArray array];
    for (struct addrinfo *entry = found; entry != NULL; entry = entry->ai_next) {
        [addresses addObject:[NSData dataWithBytes:entry->ai_addr length:entry->ai_addrlen]];
    }
    freeaddrinfo(found);
    return addresses;
}

NSString *RevenantMCRemoteHost(int descriptor)
{
    struct sockaddr_storage peer;
    socklen_t length = sizeof peer;
    if (getpeername(descriptor, (struct sockaddr *)&peer, &length) != 0) {
        return nil;
    }
    char text[INET6_ADDRSTRLEN] = "";
    if (peer.ss_family == AF_INET) {
        inet_ntop(AF_INET, &((struct sockaddr_in *)&peer)->sin_addr, text, sizeof text);
    } else if (peer.ss_family == AF_INET6) {
        inet_ntop(AF_INET6, &((struct sockaddr_in6 *)&peer)->sin6_addr, text, sizeof text);
    } else {
        return nil;
    }
    return [NSString stringWithUTF8String:text];
}

@implementation RevenantMCConnection {
    int _descriptor;
    RevenantTLSEngine *_tls;
    NSLock *_engine;
    NSCondition *_state;
    dispatch_queue_t _writes;
    NSDate *_deadline;
    BOOL _paused;
    BOOL _closed;
    NSUInteger _queued;
    NSUInteger _frameCount;
    RevenantMCFrameHandler _frames;
    RevenantMCCloseHandler _closedHandler;
    NSUInteger _payloadLimit;
    NSTimeInterval _silence;
    dispatch_source_t _heartbeat;
}

- (instancetype)initWithSocket:(int)descriptor
{
    if ((self = [super init])) {
        _descriptor = descriptor;
        int one = 1;
        setsockopt(descriptor, SOL_SOCKET, SO_NOSIGPIPE, &one, sizeof one);
        fcntl(descriptor, F_SETFL, fcntl(descriptor, F_GETFL, 0) | O_NONBLOCK);
        _engine = [[NSLock alloc] init];
        _state = [[NSCondition alloc] init];
        _writes = dispatch_queue_create("org.revenant.multipeer.connection.writes", DISPATCH_QUEUE_SERIAL);
        _payloadLimit = REVENANT_MC_MAX_FRAME_PAYLOAD;
    }
    return self;
}

- (void)setPayloadLimit:(NSUInteger)limit
{
    @synchronized (self) {
        _payloadLimit = limit;
    }
}

- (void)dealloc
{
    [self close];
    if (_tls) {
        RevenantTLSEngineFree(_tls);
    }
    close(_descriptor);
}

- (void)setDeadline:(NSDate *)deadline
{
    @synchronized (self) {
        _deadline = deadline;
    }
}

- (void)clearDeadline
{
    [self setDeadline:nil];
}

- (BOOL)waitFor:(short)events stall:(BOOL)stall
{
    NSDate *deadline;
    NSTimeInterval patience;
    @synchronized (self) {
        deadline = _deadline;
        patience = stall ? kRevenantWriteStall : _silence;
    }
    while (YES) {
        int milliseconds = -1;
        if (deadline) {
            NSTimeInterval remaining = [deadline timeIntervalSinceNow];
            if (remaining <= 0) {
                return NO;
            }
            milliseconds = (int)(remaining * 1000) + 1;
        } else if (patience > 0) {
            milliseconds = (int)(patience * 1000);
        }
        struct pollfd entry = {.fd = _descriptor, .events = events, .revents = 0};
        int ready = poll(&entry, 1, milliseconds);
        if (ready == 1) {
            return YES;
        }
        if (ready < 0 && errno == EINTR) {
            continue;
        }
        return NO;
    }
}

- (BOOL)readBytes:(uint8_t *)bytes count:(size_t)count
{
    size_t offset = 0;
    while (offset < count) {
        if (_tls == NULL) {
            ssize_t got = recv(_descriptor, bytes + offset, count - offset, 0);
            if (got > 0) {
                offset += (size_t)got;
            } else if (got < 0 && (errno == EAGAIN || errno == EINTR)) {
                if (![self waitFor:POLLIN stall:NO]) {
                    return NO;
                }
            } else {
                return NO;
            }
            continue;
        }
        size_t got = 0;
        [_engine lock];
        OSStatus status = RevenantTLSEngineRead(_tls, bytes + offset, count - offset, &got);
        BOOL wantsWrite = RevenantTLSEngineWantsWrite(_tls);
        [_engine unlock];
        if (status == errSSLWouldBlock) {
            if (![self waitFor:wantsWrite ? POLLOUT : POLLIN stall:wantsWrite]) {
                return NO;
            }
            continue;
        }
        if (status != noErr || got == 0) {
            return NO;
        }
        offset += got;
    }
    return YES;
}

- (BOOL)writeBytes:(const uint8_t *)bytes count:(size_t)count
{
    size_t offset = 0;
    while (offset < count) {
        if (_tls == NULL) {
            ssize_t sent = send(_descriptor, bytes + offset, count - offset, 0);
            if (sent > 0) {
                offset += (size_t)sent;
            } else if (sent < 0 && (errno == EAGAIN || errno == EINTR)) {
                if (![self waitFor:POLLOUT stall:YES]) {
                    return NO;
                }
            } else {
                return NO;
            }
            continue;
        }
        size_t written = 0;
        [_engine lock];
        OSStatus status = RevenantTLSEngineWrite(_tls, bytes + offset, count - offset, &written);
        BOOL wantsWrite = RevenantTLSEngineWantsWrite(_tls);
        [_engine unlock];
        if (status == errSSLWouldBlock) {
            if (![self waitFor:wantsWrite ? POLLOUT : POLLIN stall:YES]) {
                return NO;
            }
            continue;
        }
        if (status != noErr || written == 0) {
            return NO;
        }
        offset += written;
    }
    return YES;
}

- (BOOL)readFrameType:(uint8_t *)type payload:(NSData **)payload
{
    uint8_t header[4];
    if (![self readBytes:header count:sizeof header]) {
        return NO;
    }
    uint32_t length = ((uint32_t)header[0] << 24) | ((uint32_t)header[1] << 16) | ((uint32_t)header[2] << 8) | (uint32_t)header[3];
    NSUInteger limit;
    @synchronized (self) {
        limit = _payloadLimit;
    }
    if (length < 1 || length > limit + 1) {
        return NO;
    }
    NSMutableData *body = [NSMutableData dataWithLength:length];
    if (![self readBytes:body.mutableBytes count:length]) {
        return NO;
    }
    uint8_t *bytes = body.mutableBytes;
    *type = bytes[0];
    *payload = [body subdataWithRange:NSMakeRange(1, length - 1)];
    return YES;
}

- (BOOL)writeFrameType:(uint8_t)type payload:(NSData *)payload
{
    if (payload.length > REVENANT_MC_MAX_FRAME_PAYLOAD) {
        return NO;
    }
    uint32_t length = (uint32_t)payload.length + 1;
    NSMutableData *frame = [NSMutableData dataWithCapacity:length + 4];
    uint8_t header[5] = {length >> 24, length >> 16, length >> 8, length, type};
    [frame appendBytes:header length:sizeof header];
    [frame appendData:payload];
    return [self writeBytes:frame.bytes count:frame.length];
}

- (void)writeFrameTypeInBackground:(uint8_t)type payload:(NSData *)payload written:(void (^)(void))written
{
    [_state lock];
    _queued += payload.length;
    _frameCount++;
    [_state unlock];
    NSUInteger size = payload.length;
    dispatch_async(_writes, ^{
        BOOL sent = [self writeFrameType:type payload:payload];
        [_state lock];
        _queued -= size;
        _frameCount--;
        [_state broadcast];
        [_state unlock];
        if (sent) {
            if (written) {
                written();
            }
        } else {
            [self close];
        }
    });
}

- (void)queueFrameType:(uint8_t)type payload:(NSData *)payload
{
    [self writeFrameTypeInBackground:type payload:payload written:nil];
}

- (void)queueFrameType:(uint8_t)type payload:(NSData *)payload written:(void (^)(void))written
{
    [self writeFrameTypeInBackground:type payload:payload written:written];
}

- (BOOL)waitUntilQueuedBelow:(NSUInteger)bytes
{
    [_state lock];
    while (_queued > bytes && !_closed) {
        [_state wait];
    }
    BOOL open = !_closed;
    [_state unlock];
    return open;
}

- (BOOL)secureAsServer:(BOOL)server identity:(SecIdentityRef)identity
{
    RevenantSecProtocolOptions *options = (__bridge_transfer RevenantSecProtocolOptions *)RevenantTLSOptionsCreate();
    options.peerAuthenticationRequired = !server;
    options.requestsPeerCertificate = server;
    options.breaksOnServerAuth = YES;
    if (identity != NULL) {
        options.localIdentity = sec_identity_create(identity);
    } else if (server) {
        options.ephemeralIdentity = YES;
    }
    char reason[512] = "";
    OSStatus status = noErr;
    _tls = RevenantTLSEngineCreate((__bridge const void *)options, _descriptor, NULL, server, reason, sizeof reason, &status);
    if (_tls == NULL) {
        return NO;
    }
    return [self advanceHandshake];
}

- (BOOL)advanceHandshake
{
    while (YES) {
        [_engine lock];
        OSStatus handshake = RevenantTLSEngineHandshake(_tls);
        BOOL wantsWrite = RevenantTLSEngineWantsWrite(_tls);
        [_engine unlock];
        if (handshake == noErr) {
            return YES;
        }
        if (handshake == errSSLServerAuthCompleted) {
            _paused = YES;
            return YES;
        }
        if (handshake != errSSLWouldBlock) {
            return NO;
        }
        if (![self waitFor:wantsWrite ? POLLOUT : POLLIN stall:wantsWrite]) {
            return NO;
        }
    }
}

- (BOOL)completeHandshake
{
    if (!_paused) {
        return YES;
    }
    while (YES) {
        [_engine lock];
        OSStatus handshake = RevenantTLSEngineHandshake(_tls);
        BOOL wantsWrite = RevenantTLSEngineWantsWrite(_tls);
        [_engine unlock];
        if (handshake == noErr) {
            _paused = NO;
            return YES;
        }
        if (handshake != errSSLWouldBlock) {
            return NO;
        }
        if (![self waitFor:wantsWrite ? POLLOUT : POLLIN stall:wantsWrite]) {
            return NO;
        }
    }
}

- (NSArray *)peerCertificates
{
    if (_tls == NULL) {
        return nil;
    }
    [_engine lock];
    const void *trust = RevenantTLSEngineCopyPeerTrust(_tls);
    [_engine unlock];
    if (trust == NULL) {
        return nil;
    }
    NSMutableArray *certificates = [NSMutableArray array];
    CFIndex count = SecTrustGetCertificateCount((SecTrustRef)trust);
    for (CFIndex index = 0; index < count; index++) {
        [certificates addObject:(__bridge id)SecTrustGetCertificateAtIndex((SecTrustRef)trust, index)];
    }
    CFRelease(trust);
    return certificates.count > 0 ? certificates : nil;
}

- (BOOL)isSecure
{
    return _tls != NULL;
}

- (NSString *)remoteHost
{
    return RevenantMCRemoteHost(_descriptor);
}

- (void)startReadingWithFrames:(RevenantMCFrameHandler)frames closed:(RevenantMCCloseHandler)closed
{
    [_state lock];
    _frames = [frames copy];
    _closedHandler = [closed copy];
    [_state unlock];
    @synchronized (self) {
        _silence = REVENANT_MC_SILENCE_SECONDS;
    }
    [self startHeartbeat];
    NSThread *reader = [[NSThread alloc] initWithTarget:self selector:@selector(readLoop) object:nil];
    [reader start];
}

- (void)startHeartbeat
{
    dispatch_source_t heartbeat = dispatch_source_create(DISPATCH_SOURCE_TYPE_TIMER, 0, 0, dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_DEFAULT, 0));
    uint64_t interval = REVENANT_MC_HEARTBEAT_SECONDS * NSEC_PER_SEC;
    dispatch_source_set_timer(heartbeat, dispatch_time(DISPATCH_TIME_NOW, (int64_t)interval), interval, NSEC_PER_SEC);
    __weak RevenantMCConnection *weakSelf = self;
    dispatch_source_set_event_handler(heartbeat, ^{
        RevenantMCConnection *connection = weakSelf;
        if ([connection isIdle]) {
            [connection queueFrameType:RevenantMCFrameHeartbeat payload:[NSData data]];
        }
    });
    [_state lock];
    BOOL open = !_closed;
    if (open) {
        _heartbeat = heartbeat;
    }
    [_state unlock];
    dispatch_resume(heartbeat);
    if (!open) {
        dispatch_source_cancel(heartbeat);
    }
}

- (BOOL)isIdle
{
    [_state lock];
    BOOL idle = _frameCount == 0 && !_closed;
    [_state unlock];
    return idle;
}

- (void)readLoop
{
    while (YES) {
        uint8_t type = 0;
        NSData *payload = nil;
        if (![self readFrameType:&type payload:&payload]) {
            break;
        }
        [_state lock];
        RevenantMCFrameHandler frames = _frames;
        [_state unlock];
        if (frames == nil) {
            break;
        }
        frames(type, payload);
    }
    [self close];
}

- (void)close
{
    [_state lock];
    BOOL first = !_closed;
    _closed = YES;
    RevenantMCCloseHandler closedHandler = _closedHandler;
    _closedHandler = nil;
    _frames = nil;
    dispatch_source_t heartbeat = _heartbeat;
    _heartbeat = nil;
    [_state broadcast];
    [_state unlock];
    if (heartbeat) {
        dispatch_source_cancel(heartbeat);
    }
    if (!first) {
        return;
    }
    shutdown(_descriptor, SHUT_RDWR);
    if (closedHandler) {
        closedHandler();
    }
}

- (void)closeAfterDraining:(NSTimeInterval)seconds
{
    dispatch_semaphore_t drained = dispatch_semaphore_create(0);
    dispatch_async(_writes, ^{
        dispatch_semaphore_signal(drained);
    });
    dispatch_async(dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_DEFAULT, 0), ^{
        dispatch_semaphore_wait(drained, dispatch_time(DISPATCH_TIME_NOW, (int64_t)(seconds * NSEC_PER_SEC)));
        [self close];
    });
}

@end
