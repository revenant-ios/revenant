#import "RevenantMCPrivate.h"
#import <errno.h>
#import <netinet/in.h>
#import <sys/socket.h>
#import <unistd.h>

static const uint16_t kRevenantListenFirstPort = 49152;
static const uint32_t kRevenantListenPortCount = 16384;
static const int kRevenantListenAttempts = 64;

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

static int revenant_listen_on(int family, uint16_t port)
{
    int descriptor = socket(family, SOCK_STREAM, 0);
    if (descriptor < 0) {
        return -1;
    }
    int one = 1;
    int zero = 0;
    setsockopt(descriptor, SOL_SOCKET, SO_REUSEADDR, &one, sizeof one);
    struct sockaddr_storage address = {0};
    socklen_t length;
    if (family == AF_INET6) {
        setsockopt(descriptor, IPPROTO_IPV6, IPV6_V6ONLY, &zero, sizeof zero);
        struct sockaddr_in6 *six = (struct sockaddr_in6 *)&address;
        six->sin6_len = sizeof *six;
        six->sin6_family = AF_INET6;
        six->sin6_port = htons(port);
        six->sin6_addr = in6addr_any;
        length = sizeof *six;
    } else {
        struct sockaddr_in *four = (struct sockaddr_in *)&address;
        four->sin_len = sizeof *four;
        four->sin_family = AF_INET;
        four->sin_port = htons(port);
        four->sin_addr.s_addr = htonl(INADDR_ANY);
        length = sizeof *four;
    }
    if (bind(descriptor, (struct sockaddr *)&address, length) != 0 || listen(descriptor, 32) != 0) {
        close(descriptor);
        return -1;
    }
    return descriptor;
}

static int revenant_listen(int family, uint16_t *port)
{
    for (int attempt = 0; attempt < kRevenantListenAttempts; attempt++) {
        uint16_t candidate = (uint16_t)(kRevenantListenFirstPort + arc4random_uniform(kRevenantListenPortCount));
        int descriptor = revenant_listen_on(family, candidate);
        if (descriptor >= 0) {
            *port = candidate;
            return descriptor;
        }
    }
    return -1;
}

- (BOOL)start
{
    if (_descriptor >= 0) {
        return YES;
    }
    uint16_t port = 0;
    int descriptor = revenant_listen(AF_INET6, &port);
    if (descriptor < 0) {
        descriptor = revenant_listen(AF_INET, &port);
    }
    if (descriptor < 0) {
        return NO;
    }
    _port = port;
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
