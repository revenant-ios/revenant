#import "revenant_loopback.h"

#import <arpa/inet.h>
#import <netinet/in.h>
#import <stdio.h>
#import <sys/select.h>
#import <sys/socket.h>
#import <unistd.h>

@implementation RevenantLoopbackRequest

@synthesize method = _method;
@synthesize path = _path;
@synthesize headers = _headers;
@synthesize body = _body;

@end

@implementation RevenantLoopbackResponse

@synthesize status = _status;
@synthesize body = _body;
@synthesize filePath = _filePath;
@synthesize closesWithoutAnswer = _closesWithoutAnswer;
@synthesize secondsPerChunk = _secondsPerChunk;

+ (instancetype)responseWithStatus:(NSInteger)status body:(NSData *)body
{
    RevenantLoopbackResponse *response = [[self alloc] init];
    response.status = status;
    response.body = body ?: [NSData data];
    return response;
}

+ (instancetype)responseThatClosesWithoutAnswer
{
    RevenantLoopbackResponse *response = [[self alloc] init];
    response.closesWithoutAnswer = YES;
    response.body = [NSData data];
    return response;
}

+ (instancetype)responseWithJSON:(id)json
{
    return [self responseWithStatus:200 body:[NSJSONSerialization dataWithJSONObject:json options:0 error:NULL]];
}

+ (instancetype)responseWithFile:(NSString *)filePath
{
    RevenantLoopbackResponse *response = [self responseWithStatus:200 body:nil];
    response.filePath = filePath;
    return response;
}

@end

@implementation RevenantLoopbackServer
{
    RevenantLoopbackHandler _handler;
    int _listener;
    BOOL _stopping;
    NSUInteger _port;
}

@synthesize port = _port;

- (instancetype)initWithHandler:(RevenantLoopbackHandler)handler
{
    self = [super init];
    if (self) {
        _handler = [handler copy];
        _listener = -1;
    }
    return self;
}

- (BOOL)start
{
    int listener = socket(AF_INET, SOCK_STREAM, 0);
    if (listener < 0) {
        return NO;
    }
    int yes = 1;
    setsockopt(listener, SOL_SOCKET, SO_REUSEADDR, &yes, sizeof yes);
    struct sockaddr_in address;
    memset(&address, 0, sizeof address);
    address.sin_len = sizeof address;
    address.sin_family = AF_INET;
    address.sin_addr.s_addr = htonl(INADDR_LOOPBACK);
    address.sin_port = 0;
    socklen_t length = sizeof address;
    if (bind(listener, (struct sockaddr *)&address, sizeof address) != 0
        || getsockname(listener, (struct sockaddr *)&address, &length) != 0
        || listen(listener, 16) != 0) {
        close(listener);
        return NO;
    }
    @synchronized (self) {
        _listener = listener;
        _stopping = NO;
        _port = ntohs(address.sin_port);
    }
    [NSThread detachNewThreadSelector:@selector(acceptConnections) toTarget:self withObject:nil];
    return YES;
}

- (void)stop
{
    @synchronized (self) {
        _stopping = YES;
    }
}

- (void)acceptConnections
{
    for (;;) {
        int listener;
        BOOL stopping;
        @synchronized (self) {
            listener = _listener;
            stopping = _stopping;
        }
        if (stopping) {
            close(listener);
            @synchronized (self) {
                _listener = -1;
            }
            return;
        }
        fd_set set;
        FD_ZERO(&set);
        FD_SET(listener, &set);
        struct timeval timeout = {0, 100000};
        if (select(listener + 1, &set, NULL, NULL, &timeout) <= 0) {
            continue;
        }
        int client = accept(listener, NULL, NULL);
        if (client < 0) {
            continue;
        }
        int yes = 1;
        setsockopt(client, SOL_SOCKET, SO_NOSIGPIPE, &yes, sizeof yes);
        [NSThread detachNewThreadSelector:@selector(serveConnection:) toTarget:self withObject:@(client)];
    }
}

- (void)serveConnection:(NSNumber *)descriptor
{
    int client = descriptor.intValue;
    RevenantLoopbackRequest *request = [self readRequestFrom:client];
    RevenantLoopbackResponse *response = request ? _handler(request) : nil;
    if (response.closesWithoutAnswer) {
        close(client);
        return;
    }
    if (!response) {
        response = [RevenantLoopbackResponse responseWithStatus:404 body:nil];
    }
    [self writeResponse:response to:client];
    close(client);
}

- (RevenantLoopbackRequest *)readRequestFrom:(int)client
{
    NSMutableData *received = [NSMutableData data];
    NSData *terminator = [NSData dataWithBytes:"\r\n\r\n" length:4];
    char buffer[8192];
    NSRange head;
    for (;;) {
        head = [received rangeOfData:terminator options:0 range:NSMakeRange(0, received.length)];
        if (head.location != NSNotFound) {
            break;
        }
        ssize_t count = recv(client, buffer, sizeof buffer, 0);
        if (count <= 0) {
            return nil;
        }
        [received appendBytes:buffer length:(NSUInteger)count];
    }
    NSString *text = [[NSString alloc] initWithData:[received subdataWithRange:NSMakeRange(0, head.location)]
                                           encoding:NSUTF8StringEncoding];
    NSArray *lines = [text componentsSeparatedByString:@"\r\n"];
    NSArray *requestLine = [lines[0] componentsSeparatedByString:@" "];
    if (requestLine.count < 2) {
        return nil;
    }
    NSMutableDictionary *headers = [NSMutableDictionary dictionary];
    for (NSString *field in [lines subarrayWithRange:NSMakeRange(1, lines.count - 1)]) {
        NSRange colon = [field rangeOfString:@":"];
        if (colon.location == NSNotFound) {
            continue;
        }
        NSString *name = [[field substringToIndex:colon.location] lowercaseString];
        headers[name] = [[field substringFromIndex:colon.location + 1]
                         stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceCharacterSet]];
    }
    NSUInteger length = (NSUInteger)[headers[@"content-length"] longLongValue];
    NSUInteger bodyStart = NSMaxRange(head);
    NSMutableData *body = [[received subdataWithRange:NSMakeRange(bodyStart, received.length - bodyStart)] mutableCopy];
    while (body.length < length) {
        ssize_t count = recv(client, buffer, MIN(sizeof buffer, length - body.length), 0);
        if (count <= 0) {
            return nil;
        }
        [body appendBytes:buffer length:(NSUInteger)count];
    }
    RevenantLoopbackRequest *request = [[RevenantLoopbackRequest alloc] init];
    request.method = requestLine[0];
    request.path = requestLine[1];
    request.headers = headers;
    request.body = [body subdataWithRange:NSMakeRange(0, length)];
    return request;
}

- (void)writeResponse:(RevenantLoopbackResponse *)response to:(int)client
{
    unsigned long long length = response.body.length;
    if (response.filePath) {
        NSDictionary *attributes = [[NSFileManager defaultManager] attributesOfItemAtPath:response.filePath error:NULL];
        length = [[attributes objectForKey:NSFileSize] unsignedLongLongValue];
    }
    NSString *head = [NSString stringWithFormat:@"HTTP/1.1 %ld %@\r\nContent-Type: application/json\r\nContent-Length: %llu\r\nConnection: close\r\n\r\n",
                      (long)response.status, response.status < 400 ? @"OK" : @"Error", length];
    NSData *headData = [head dataUsingEncoding:NSUTF8StringEncoding];
    if (![self sendBytes:headData.bytes length:headData.length to:client]) {
        return;
    }
    if (!response.filePath) {
        [self sendBytes:response.body.bytes length:response.body.length to:client];
        return;
    }
    FILE *file = fopen([response.filePath fileSystemRepresentation], "rb");
    if (!file) {
        return;
    }
    char chunk[65536];
    size_t count;
    while ((count = fread(chunk, 1, sizeof chunk, file)) > 0) {
        if (![self sendBytes:chunk length:count to:client]) {
            break;
        }
        if (response.secondsPerChunk > 0) {
            [NSThread sleepForTimeInterval:response.secondsPerChunk];
        }
    }
    fclose(file);
}

- (BOOL)sendBytes:(const void *)bytes length:(size_t)length to:(int)client
{
    const char *cursor = bytes;
    while (length > 0) {
        ssize_t sent = send(client, cursor, length, 0);
        if (sent <= 0) {
            return NO;
        }
        cursor += sent;
        length -= (size_t)sent;
    }
    return YES;
}

@end

static NSUInteger RevenantLoopbackRoutedPort;

static NSOperationQueue *RevenantLoopbackDelegateQueue(void)
{
    static NSOperationQueue *queue;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        queue = [[NSOperationQueue alloc] init];
    });
    return queue;
}

@implementation RevenantLoopbackProtocol
{
    NSURLConnection *_inner;
}

+ (void)routeAppleCloudKitToPort:(NSUInteger)port
{
    RevenantLoopbackRoutedPort = port;
    [NSURLProtocol registerClass:self];
}

+ (void)unroute
{
    [NSURLProtocol unregisterClass:self];
    RevenantLoopbackRoutedPort = 0;
}

+ (BOOL)canInitWithRequest:(NSURLRequest *)request
{
    NSURL *url = request.URL;
    return RevenantLoopbackRoutedPort != 0 && [url.scheme isEqualToString:@"https"]
        && [url.host hasSuffix:@".apple-cloudkit.com"];
}

+ (NSURLRequest *)canonicalRequestForRequest:(NSURLRequest *)request
{
    return request;
}

- (void)startLoading
{
    NSURL *url = self.request.URL;
    NSString *query = url.query.length ? [@"?" stringByAppendingString:url.query] : @"";
    NSString *target = [NSString stringWithFormat:@"http://127.0.0.1:%lu%@%@", (unsigned long)RevenantLoopbackRoutedPort,
                        url.path, query];
    NSMutableURLRequest *inner = [self.request mutableCopy];
    inner.URL = [NSURL URLWithString:target];
    _inner = [[NSURLConnection alloc] initWithRequest:inner delegate:self startImmediately:NO];
    [_inner setDelegateQueue:RevenantLoopbackDelegateQueue()];
    [_inner start];
}

- (void)stopLoading
{
    [_inner cancel];
    _inner = nil;
}

- (void)connection:(NSURLConnection *)connection didReceiveResponse:(NSURLResponse *)response
{
    [self.client URLProtocol:self didReceiveResponse:response cacheStoragePolicy:NSURLCacheStorageNotAllowed];
}

- (void)connection:(NSURLConnection *)connection didReceiveData:(NSData *)data
{
    [self.client URLProtocol:self didLoadData:data];
}

- (void)connectionDidFinishLoading:(NSURLConnection *)connection
{
    [self.client URLProtocolDidFinishLoading:self];
}

- (void)connection:(NSURLConnection *)connection didFailWithError:(NSError *)error
{
    [self.client URLProtocol:self didFailWithError:error];
}

@end
