#import <Foundation/Foundation.h>
#import <Network/Network.h>
#include <arpa/inet.h>
#include <errno.h>
#include <netinet/in.h>
#include <signal.h>
#include <stdarg.h>
#include <stdatomic.h>
#include <sys/select.h>
#include <sys/socket.h>
#include <time.h>
#include <unistd.h>

enum { STEP = 50000, QUIET_STEPS = 8, LATE = 75000, SETTLE_LIMIT = 60000000, LARGE = 6000000 };

static dispatch_queue_t queue;
static int server;
static int serverPort;
static dispatch_semaphore_t waiting;

static atomic_uint events;

static void event(const char *format, ...) __attribute__((format(printf, 1, 2)));

static void event(const char *format, ...)
{
    va_list arguments;
    va_start(arguments, format);
    vprintf(format, arguments);
    va_end(arguments);
    atomic_fetch_add(&events, 1);
}

static uint64_t microseconds(void)
{
    return clock_gettime_nsec_np(CLOCK_UPTIME_RAW) / NSEC_PER_USEC;
}

static void settle(void)
{
    uint64_t begun = microseconds();
    for (int quiet = 0; quiet < QUIET_STEPS && microseconds() - begun < SETTLE_LIMIT;) {
        unsigned seen = atomic_load(&events);
        uint64_t step = microseconds();
        usleep(STEP);
        dispatch_sync(dispatch_get_global_queue(QOS_CLASS_DEFAULT, 0), ^{});
        dispatch_sync(queue, ^{});
        quiet = atomic_load(&events) == seen && microseconds() - step < LATE ? quiet + 1 : 0;
    }
}

static int code(nw_error_t error)
{
    return error ? nw_error_get_error_code(error) : 0;
}

static int bound(int type, int port, int *chosen)
{
    int handle = socket(AF_INET, type, 0), on = 1;
    setsockopt(handle, SOL_SOCKET, SO_REUSEADDR, &on, sizeof on);
    struct sockaddr_in address = {.sin_len = sizeof address, .sin_family = AF_INET, .sin_port = htons(port), .sin_addr.s_addr = htonl(INADDR_LOOPBACK)};
    socklen_t length = sizeof address;
    if (bind(handle, (struct sockaddr *)&address, sizeof address) != 0)
        perror("bind");
    if (type == SOCK_STREAM)
        listen(handle, 8);
    getsockname(handle, (struct sockaddr *)&address, &length);
    if (chosen)
        *chosen = ntohs(address.sin_port);
    return handle;
}

static int refusingPort(void)
{
    int port;
    close(bound(SOCK_STREAM, 0, &port));
    return port;
}

static int acceptedBy(int listener)
{
    struct timeval limit = {2, 0};
    fd_set set;
    FD_ZERO(&set);
    FD_SET(listener, &set);
    if (select(listener + 1, &set, NULL, NULL, &limit) <= 0) {
        printf(" no accept\n");
        return -1;
    }
    int handle = accept(listener, NULL, NULL);
    limit.tv_sec = 2;
    setsockopt(handle, SOL_SOCKET, SO_RCVTIMEO, &limit, sizeof limit);
    settle();
    return handle;
}

static void peerReads(int handle)
{
    char bytes[64];
    ssize_t got = read(handle, bytes, sizeof bytes);
    int failure = got < 0 ? errno : 0;
    settle();
    printf(" peer reads %zd errno %d %.*s\n", got, failure, got > 0 ? (int)got : 0, bytes);
}

static nw_connection_t connectionTo(const char *host, int port, bool datagrams)
{
    char service[8];
    snprintf(service, sizeof service, "%d", port);
    nw_parameters_t parameters = datagrams ? nw_parameters_create_secure_udp(NW_PARAMETERS_DISABLE_PROTOCOL, NW_PARAMETERS_DEFAULT_CONFIGURATION)
                                           : nw_parameters_create_secure_tcp(NW_PARAMETERS_DISABLE_PROTOCOL, NW_PARAMETERS_DEFAULT_CONFIGURATION);
    nw_connection_t connection = nw_connection_create(nw_endpoint_create_host(host, service), parameters);
    nw_connection_set_queue(connection, queue);
    nw_connection_set_state_changed_handler(connection, ^(nw_connection_state_t state, nw_error_t error) {
        static const char *names[] = {"invalid", "waiting", "preparing", "ready", "failed", "cancelled"};
        event(" state %s domain %d error %d\n", names[state], error ? nw_error_get_error_domain(error) : 0, code(error));
        if (state == nw_connection_state_waiting && waiting)
            dispatch_semaphore_signal(waiting);
    });
    return connection;
}

static nw_connection_t started(int port)
{
    nw_connection_t connection = connectionTo("127.0.0.1", port, false);
    nw_connection_start(connection);
    return connection;
}

static nw_connection_receive_completion_t received(const char *name)
{
    return ^(dispatch_data_t content, nw_content_context_t context, bool complete, nw_error_t error) {
        event(" %s %zu bytes complete %d final %d error %d\n", name, content ? dispatch_data_get_size(content) : 0, complete,
               context ? nw_content_context_get_is_final(context) : -1, code(error));
    };
}

static void receive(nw_connection_t connection, uint32_t minimum, uint32_t maximum)
{
    nw_connection_receive(connection, minimum, maximum, received("received"));
}

static void sendBytes(nw_connection_t connection, const void *bytes, size_t length, nw_content_context_t context)
{
    nw_connection_send(connection, dispatch_data_create(bytes, length, nil, DISPATCH_DATA_DESTRUCTOR_DEFAULT), context, true, ^(nw_error_t error) {
        event(" sent error %d\n", code(error));
    });
}

static void sendText(nw_connection_t connection, const char *text)
{
    sendBytes(connection, text, strlen(text), NW_CONNECTION_DEFAULT_MESSAGE_CONTEXT);
}

static void finish(nw_connection_t connection, int peer)
{
    nw_connection_cancel(connection);
    settle();
    if (peer >= 0)
        close(peer);
}

static void restartWhenReady(void)
{
    nw_connection_t connection = started(serverPort);
    int peer = acceptedBy(server);
    nw_connection_restart(connection);
    settle();
    sendText(connection, "one");
    peerReads(peer);
    receive(connection, 1, 100);
    write(peer, "hi", 2);
    settle();
    finish(connection, peer);
}

static void cancelCurrentEndpointWhenReady(void)
{
    nw_connection_t connection = started(serverPort);
    int peer = acceptedBy(server);
    receive(connection, 1, 100);
    nw_connection_cancel_current_endpoint(connection);
    settle();
    acceptedBy(server);
    peerReads(peer);
    nw_connection_restart(connection);
    settle();
    sendText(connection, "late");
    receive(connection, 1, 100);
    settle();
    finish(connection, peer);
}

static void restartWhenWaiting(void)
{
    int port = refusingPort();
    nw_connection_t connection = started(port);
    settle();
    int listener = bound(SOCK_STREAM, port, NULL);
    nw_connection_restart(connection);
    int peer = acceptedBy(listener);
    sendText(connection, "three");
    peerReads(peer);
    finish(connection, peer);
    close(listener);
}

static void cancelCurrentEndpointWhenWaiting(void)
{
    nw_connection_t connection = started(refusingPort());
    settle();
    nw_connection_cancel_current_endpoint(connection);
    settle();
    finish(connection, -1);
}

static void refusedWithOperations(void)
{
    nw_connection_t connection = started(refusingPort());
    sendText(connection, "q");
    receive(connection, 1, 100);
    settle();
    finish(connection, -1);
}

static void cancelWithReceive(void)
{
    nw_connection_t connection = started(serverPort);
    int peer = acceptedBy(server);
    receive(connection, 1, 100);
    nw_connection_cancel(connection);
    settle();
    peerReads(peer);
    nw_connection_restart(connection);
    sendText(connection, "x");
    receive(connection, 1, 100);
    settle();
    finish(connection, peer);
}

static void forceCancel(void)
{
    nw_connection_t connection = started(serverPort);
    int peer = acceptedBy(server);
    receive(connection, 1, 100);
    nw_connection_force_cancel(connection);
    settle();
    peerReads(peer);
    finish(connection, peer);
}

static void cancelBeforeStart(void)
{
    finish(connectionTo("127.0.0.1", serverPort, false), -1);
}

static void sendBeforeReady(void)
{
    nw_connection_t connection = connectionTo("127.0.0.1", serverPort, false);
    sendText(connection, "early ");
    nw_connection_start(connection);
    sendText(connection, "later");
    int peer = acceptedBy(server);
    peerReads(peer);
    finish(connection, peer);
}

static void unknownName(void)
{
    waiting = dispatch_semaphore_create(0);
    nw_connection_t connection = connectionTo("nothing.invalid", 80, false);
    nw_connection_start(connection);
    if (dispatch_semaphore_wait(waiting, dispatch_time(DISPATCH_TIME_NOW, 30 * NSEC_PER_SEC)) != 0)
        printf(" never waited\n");
    finish(connection, -1);
}

static void peerCloses(void)
{
    nw_connection_t connection = started(serverPort);
    int peer = acceptedBy(server);
    receive(connection, 1, 100);
    receive(connection, 1, 100);
    write(peer, "ab", 2);
    settle();
    close(peer);
    settle();
    receive(connection, 1, 100);
    settle();
    finish(connection, -1);
}

static void peerResets(void)
{
    nw_connection_t connection = started(serverPort);
    int peer = acceptedBy(server);
    receive(connection, 1, 100);
    struct linger reset = {1, 0};
    setsockopt(peer, SOL_SOCKET, SO_LINGER, &reset, sizeof reset);
    close(peer);
    settle();
    sendText(connection, "r");
    settle();
    finish(connection, -1);
}

static void finalMessage(void)
{
    nw_connection_t connection = started(serverPort);
    int peer = acceptedBy(server);
    sendBytes(connection, "bye", 3, NW_CONNECTION_FINAL_MESSAGE_CONTEXT);
    settle();
    peerReads(peer);
    peerReads(peer);
    write(peer, "ok", 2);
    receive(connection, 1, 100);
    settle();
    finish(connection, peer);
}

static void lengthLimits(void)
{
    nw_connection_t connection = started(serverPort);
    int peer = acceptedBy(server);
    receive(connection, 4, 100);
    write(peer, "ab", 2);
    settle();
    printf(" the rest\n");
    write(peer, "cd", 2);
    settle();
    write(peer, "abcdef", 6);
    settle();
    receive(connection, 1, 4);
    receive(connection, 1, 4);
    settle();
    receive(connection, 4, 100);
    write(peer, "e", 1);
    close(peer);
    settle();
    finish(connection, -1);
}

static void messageOnStream(void)
{
    nw_connection_t connection = started(serverPort);
    int peer = acceptedBy(server);
    nw_connection_receive_message(connection, received("message"));
    write(peer, "ab", 2);
    settle();
    printf(" closing\n");
    write(peer, "cd", 2);
    close(peer);
    settle();
    finish(connection, -1);
}

static void largeSend(void)
{
    nw_connection_t connection = started(serverPort);
    int peer = acceptedBy(server);
    NSMutableData *content = [NSMutableData dataWithLength:LARGE];
    char *bytes = content.mutableBytes;
    for (size_t i = 0; i < LARGE; i++)
        bytes[i] = (char)(i * 7 + (i >> 9));
    sendBytes(connection, bytes, LARGE, NW_CONNECTION_DEFAULT_MESSAGE_CONTEXT);
    sendText(connection, "end");
    settle();
    NSMutableData *arrived = [NSMutableData data];
    char part[65536];
    for (ssize_t got; arrived.length < LARGE + 3 && (got = read(peer, part, sizeof part)) > 0;)
        [arrived appendBytes:part length:(NSUInteger)got];
    [content appendBytes:"end" length:3];
    settle();
    printf(" peer has %zu bytes, the same %d\n", (size_t)arrived.length, [arrived isEqual:content]);
    finish(connection, peer);
}

static void pathAndViability(int port, int listener)
{
    nw_connection_t connection = connectionTo("127.0.0.1", port, false);
    nw_connection_set_path_changed_handler(connection, ^(nw_path_t path) {
        event(" path %d\n", nw_path_get_status(path));
    });
    nw_connection_set_viability_changed_handler(connection, ^(bool viable) {
        event(" viable %d\n", viable);
    });
    nw_connection_start(connection);
    int peer = listener >= 0 ? acceptedBy(listener) : -1;
    settle();
    finish(connection, peer);
}

static void datagrams(void)
{
    int port;
    int peer = bound(SOCK_DGRAM, 0, &port);
    nw_connection_t connection = connectionTo("127.0.0.1", port, true);
    nw_connection_start(connection);
    settle();
    sendText(connection, "abc");
    char bytes[8];
    struct sockaddr_in from;
    socklen_t length = sizeof from;
    ssize_t got = recvfrom(peer, bytes, sizeof bytes, 0, (struct sockaddr *)&from, &length);
    settle();
    printf(" peer got %zd\n", got);
    sendto(peer, "one", 3, 0, (struct sockaddr *)&from, length);
    sendto(peer, "three", 5, 0, (struct sockaddr *)&from, length);
    settle();
    nw_connection_receive_message(connection, received("message"));
    nw_connection_receive_message(connection, received("message"));
    settle();
    finish(connection, peer);
}

static void contexts(void)
{
    nw_content_context_t shared[] = {NW_CONNECTION_DEFAULT_MESSAGE_CONTEXT, NW_CONNECTION_FINAL_MESSAGE_CONTEXT, NW_CONNECTION_DEFAULT_STREAM_CONTEXT};
    for (int i = 0; i < 3; i++)
        printf(" %s final %d\n", nw_content_context_get_identifier(shared[i]), nw_content_context_get_is_final(shared[i]));
}

static void scenario(const char *name, dispatch_block_t body)
{
    printf("%s\n", name);
    @autoreleasepool {
        body();
    }
}

int main(void)
{
    setvbuf(stdout, NULL, _IONBF, 0);
    signal(SIGPIPE, SIG_DFL);
    queue = dispatch_queue_create("connection-test", DISPATCH_QUEUE_SERIAL);
    server = bound(SOCK_STREAM, 0, &serverPort);
    scenario("the shared contexts", ^{ contexts(); });
    scenario("restart when ready", ^{ restartWhenReady(); });
    scenario("cancel the current endpoint when ready", ^{ cancelCurrentEndpointWhenReady(); });
    scenario("restart when waiting", ^{ restartWhenWaiting(); });
    scenario("cancel the current endpoint when waiting", ^{ cancelCurrentEndpointWhenWaiting(); });
    scenario("refused with a send and a receive", ^{ refusedWithOperations(); });
    scenario("cancel with a receive", ^{ cancelWithReceive(); });
    scenario("force cancel", ^{ forceCancel(); });
    scenario("cancel before start", ^{ cancelBeforeStart(); });
    scenario("send before ready", ^{ sendBeforeReady(); });
    scenario("a name that does not resolve", ^{ unknownName(); });
    scenario("the peer closes", ^{ peerCloses(); });
    scenario("the peer resets", ^{ peerResets(); });
    scenario("the final message", ^{ finalMessage(); });
    scenario("the length limits of a receive", ^{ lengthLimits(); });
    scenario("a message on a stream", ^{ messageOnStream(); });
    scenario("a large send", ^{ largeSend(); });
    scenario("path and viability when connected", ^{ pathAndViability(serverPort, server); });
    scenario("path and viability when refused", ^{ pathAndViability(refusingPort(), -1); });
    scenario("datagrams", ^{ datagrams(); });
    return 0;
}
