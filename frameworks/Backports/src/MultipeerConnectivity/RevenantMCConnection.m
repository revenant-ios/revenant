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
#import <sys/time.h>
#import <unistd.h>

static BOOL revenant_raw_read(int descriptor, void *buffer, size_t count)
{
    uint8_t *bytes = buffer;
    size_t offset = 0;
    while (offset < count) {
        ssize_t got = recv(descriptor, bytes + offset, count - offset, 0);
        if (got > 0) {
            offset += (size_t)got;
        } else if (got < 0 && errno == EINTR) {
            continue;
        } else {
            return NO;
        }
    }
    return YES;
}

static BOOL revenant_raw_write(int descriptor, const void *buffer, size_t count)
{
    const uint8_t *bytes = buffer;
    size_t offset = 0;
    while (offset < count) {
        ssize_t sent = send(descriptor, bytes + offset, count - offset, 0);
        if (sent > 0) {
            offset += (size_t)sent;
        } else if (sent < 0 && errno == EINTR) {
            continue;
        } else {
            return NO;
        }
    }
    return YES;
}

static void revenant_set_timeouts(int descriptor, NSTimeInterval seconds)
{
    struct timeval limit = {0, 0};
    if (seconds > 0) {
        limit.tv_sec = (time_t)seconds;
        limit.tv_usec = (suseconds_t)((seconds - (double)limit.tv_sec) * 1000000);
        if (limit.tv_sec == 0 && limit.tv_usec == 0) {
            limit.tv_usec = 1000;
        }
    }
    setsockopt(descriptor, SOL_SOCKET, SO_RCVTIMEO, &limit, sizeof limit);
    setsockopt(descriptor, SOL_SOCKET, SO_SNDTIMEO, &limit, sizeof limit);
}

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
    dispatch_queue_t _writes;
    NSDate *_deadline;
    BOOL _paused;
    BOOL _closed;
    RevenantMCFrameHandler _frames;
    RevenantMCCloseHandler _closedHandler;
}

- (instancetype)initWithSocket:(int)descriptor
{
    if ((self = [super init])) {
        _descriptor = descriptor;
        int one = 1;
        setsockopt(descriptor, SOL_SOCKET, SO_NOSIGPIPE, &one, sizeof one);
        _writes = dispatch_queue_create("org.revenant.multipeer.connection.writes", DISPATCH_QUEUE_SERIAL);
    }
    return self;
}

- (void)dealloc
{
    [self close];
    if (_tls) {
        RevenantTLSEngineFree(_tls);
    }
}

- (void)setDeadline:(NSDate *)deadline
{
    _deadline = deadline;
    NSTimeInterval remaining = deadline ? [deadline timeIntervalSinceNow] : 0;
    revenant_set_timeouts(_descriptor, remaining > 0 ? remaining : 0.001);
}

- (void)clearDeadline
{
    _deadline = nil;
    revenant_set_timeouts(_descriptor, 0);
}

- (BOOL)waitFor:(short)events
{
    int milliseconds = -1;
    if (_deadline) {
        NSTimeInterval remaining = [_deadline timeIntervalSinceNow];
        if (remaining <= 0) {
            return NO;
        }
        milliseconds = (int)(remaining * 1000) + 1;
    }
    struct pollfd entry = {.fd = _descriptor, .events = events, .revents = 0};
    return poll(&entry, 1, milliseconds) == 1;
}

- (BOOL)rawRead:(void *)buffer count:(size_t)count
{
    if (_tls == NULL) {
        return revenant_raw_read(_descriptor, buffer, count);
    }
    uint8_t *bytes = buffer;
    size_t offset = 0;
    while (offset < count) {
        size_t got = 0;
        OSStatus status = RevenantTLSEngineRead(_tls, bytes + offset, count - offset, &got);
        if (status == errSSLWouldBlock) {
            if (![self waitFor:RevenantTLSEngineWantsWrite(_tls) ? POLLOUT : POLLIN]) {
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

- (BOOL)rawWrite:(const void *)buffer count:(size_t)count
{
    if (_tls == NULL) {
        return revenant_raw_write(_descriptor, buffer, count);
    }
    const uint8_t *bytes = buffer;
    size_t offset = 0;
    while (offset < count) {
        size_t written = 0;
        OSStatus status = RevenantTLSEngineWrite(_tls, bytes + offset, count - offset, &written);
        if (status == errSSLWouldBlock) {
            if (![self waitFor:RevenantTLSEngineWantsWrite(_tls) ? POLLOUT : POLLIN]) {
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
    if (![self rawRead:header count:sizeof header]) {
        return NO;
    }
    uint32_t length = ((uint32_t)header[0] << 24) | ((uint32_t)header[1] << 16) | ((uint32_t)header[2] << 8) | (uint32_t)header[3];
    if (length < 1 || length > REVENANT_MC_MAX_FRAME_PAYLOAD + 1) {
        return NO;
    }
    NSMutableData *body = [NSMutableData dataWithLength:length];
    if (![self rawRead:body.mutableBytes count:length]) {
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
    return [self rawWrite:frame.bytes count:frame.length];
}

- (void)queueFrameType:(uint8_t)type payload:(NSData *)payload
{
    dispatch_async(_writes, ^{
        if (![self writeFrameType:type payload:payload]) {
            [self close];
        }
    });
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
    while (YES) {
        OSStatus handshake = RevenantTLSEngineHandshake(_tls);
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
        if (![self waitFor:RevenantTLSEngineWantsWrite(_tls) ? POLLOUT : POLLIN]) {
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
        OSStatus handshake = RevenantTLSEngineHandshake(_tls);
        if (handshake == noErr) {
            _paused = NO;
            return YES;
        }
        if (handshake != errSSLWouldBlock) {
            return NO;
        }
        if (![self waitFor:RevenantTLSEngineWantsWrite(_tls) ? POLLOUT : POLLIN]) {
            return NO;
        }
    }
}

- (NSArray *)peerCertificates
{
    if (_tls == NULL) {
        return nil;
    }
    const void *trust = RevenantTLSEngineCopyPeerTrust(_tls);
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
    _frames = [frames copy];
    _closedHandler = [closed copy];
    NSThread *reader = [[NSThread alloc] initWithTarget:self selector:@selector(readLoop) object:nil];
    [reader start];
}

- (void)readLoop
{
    while (YES) {
        uint8_t type = 0;
        NSData *payload = nil;
        if (![self readFrameType:&type payload:&payload]) {
            break;
        }
        _frames(type, payload);
    }
    [self close];
}

- (void)close
{
    @synchronized (self) {
        if (_closed) {
            return;
        }
        _closed = YES;
    }
    shutdown(_descriptor, SHUT_RDWR);
    close(_descriptor);
    if (_closedHandler) {
        _closedHandler();
    }
}

@end
