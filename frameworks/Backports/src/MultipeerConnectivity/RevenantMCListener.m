#import "RevenantMCPrivate.h"
#import <errno.h>
#import <netinet/in.h>
#import <sys/socket.h>
#import <unistd.h>

@implementation RevenantMCListener {
    void (^_handler)(int descriptor);
    int _descriptor;
    uint16_t _port;
}

- (instancetype)initWithHandler:(void (^)(int descriptor))handler
{
    if ((self = [super init])) {
        _handler = [handler copy];
        _descriptor = -1;
    }
    return self;
}

- (uint16_t)port
{
    return _port;
}

- (BOOL)start
{
    if (_descriptor >= 0) {
        return YES;
    }
    int descriptor = socket(AF_INET6, SOCK_STREAM, 0);
    if (descriptor < 0) {
        return NO;
    }
    int one = 1;
    int zero = 0;
    setsockopt(descriptor, SOL_SOCKET, SO_REUSEADDR, &one, sizeof one);
    setsockopt(descriptor, IPPROTO_IPV6, IPV6_V6ONLY, &zero, sizeof zero);
    struct sockaddr_in6 address = {0};
    address.sin6_len = sizeof address;
    address.sin6_family = AF_INET6;
    address.sin6_addr = in6addr_any;
    if (bind(descriptor, (struct sockaddr *)&address, sizeof address) != 0 || listen(descriptor, 32) != 0) {
        close(descriptor);
        return NO;
    }
    socklen_t length = sizeof address;
    getsockname(descriptor, (struct sockaddr *)&address, &length);
    _port = ntohs(address.sin6_port);
    _descriptor = descriptor;
    RevenantMCListener *keep = self;
    [NSThread detachNewThreadWithBlock:^{
        [keep acceptLoop:descriptor];
    }];
    return YES;
}

- (void)acceptLoop:(int)descriptor
{
    while (YES) {
        int accepted = accept(descriptor, NULL, NULL);
        if (accepted < 0) {
            if (errno == EINTR) {
                continue;
            }
            break;
        }
        void (^handler)(int) = _handler;
        [NSThread detachNewThreadWithBlock:^{
            handler(accepted);
        }];
    }
    close(descriptor);
    _descriptor = -1;
}

- (void)stop
{
    if (_descriptor >= 0) {
        shutdown(_descriptor, SHUT_RDWR);
    }
}

@end
