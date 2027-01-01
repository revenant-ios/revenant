#include "../revenant_impl.h"
#import "RevenantNW.h"
#import "RevenantNWSupport.h"
#import "../TLS/RevenantTLS/RevenantTLSEngine.h"
#import "../TLS/RevenantSecProtocolMetadata.h"

#include <errno.h>
#include <stdio.h>
#include <netdb.h>
#include <netinet/in.h>
#include <ifaddrs.h>
#include <net/if.h>
#include <net/if_dl.h>
#include <netinet/tcp.h>
#include <sys/ioctl.h>
#include <stdlib.h>
#include <string.h>
#include <sys/socket.h>
#include <unistd.h>

#include <Security/Security.h>

enum { nw_connection_state_setup = 0 };

@interface RevenantNWSocket : NSObject {
@public
    dispatch_source_t _readSource;
    dispatch_source_t _writeSource;
    BOOL _writing;
}
@end

@implementation RevenantNWSocket
@end

@interface RevenantNWConnection : NSObject <OS_nw_connection> {
@public
    RevenantNWEndpointValue *_endpoint;
    RevenantNWParameters *_parameters;
    dispatch_queue_t _queue;
    dispatch_queue_t _connectQueue;
    nw_connection_state_changed_handler_t _state;
    nw_connection_path_event_handler_t _path;
    nw_connection_boolean_event_handler_t _viability;
    nw_connection_boolean_event_handler_t _betterPath;
    nw_connection_state_t _value;
    nw_path_t _currentPath;
    nw_path_monitor_t _monitor;
    RevenantNWEndpointValue *_currentEndpoint;
    RevenantNWError *_failure;
    RevenantNWConnection *_running;
    BOOL _started, _cancelled, _finished, _secure, _viable, _viableKnown;
    int _socket;
    RevenantTLSEngine *_ssl;
    RevenantNWSocket *_sources;
    BOOL _handshaking;
    NSMutableArray *_sends;
    NSMutableArray *_receives;
    NSMutableData *_pendingRead;
    NSMutableArray *_datagrams;
    uint64_t _sentBytes, _receivedBytes;
    uint64_t _startedAtMilliseconds;
    uint32_t _attempts;
    BOOL _isDatagram;
    RevenantNWProtocolMetadata *_ipMetadata;
    RevenantNWProtocolMetadata *_transportMetadata;
    RevenantNWProtocolMetadata *_secureMetadata;
    RevenantNWFramer *_framer;
    id _lastFramerMessage;
}
@end

@implementation RevenantNWConnection
@end

@interface RevenantNWSend : NSObject {
@public
    NSData *_content;
    NSUInteger _written;
    nw_content_context_t _context;
    bool _isComplete;
    nw_connection_send_completion_t _completion;
}
@end
@implementation RevenantNWSend
@end

@interface RevenantNWReceive : NSObject {
@public
    uint32_t _minimum;
    uint32_t _maximum;
    BOOL _message;
    nw_connection_receive_completion_t _completion;
}
@end
@implementation RevenantNWReceive
@end

static RevenantNWProtocolOptions *revenant_stack_application(RevenantNWParameters *parameters, NSString *family)
{
    for (RevenantNWProtocolOptions *options in parameters->_stack->_application) {
        if ([options->_definition->_family isEqualToString:family])
            return options;
    }
    return nil;
}

static BOOL revenant_is_datagram(RevenantNWParameters *parameters)
{
    RevenantNWProtocolDefinition *transport = parameters->_stack->_transport ? parameters->_stack->_transport->_definition : nil;
    if (transport)
        return [transport->_family isEqualToString:@"nw_udp"];
    return NO;
}

static BOOL revenant_is_secure(RevenantNWParameters *parameters)
{
    return revenant_stack_application(parameters, @"nw_tls") != nil;
}

static RevenantNWProtocolOptions *revenant_stack_framer(RevenantNWParameters *parameters)
{
    for (RevenantNWProtocolOptions *options in parameters->_stack->_application) {
        if (options->_definition->_payload)
            return options;
    }
    return nil;
}

static void revenant_deliver_received(RevenantNWConnection *connection);
static void revenant_begin(RevenantNWConnection *connection);
static void revenant_flush(RevenantNWConnection *connection);
static void revenant_fail(RevenantNWConnection *connection, RevenantNWError *error);
static RevenantSecProtocolOptions *revenant_tls_options(RevenantNWParameters *parameters);

static void revenant_report_state(RevenantNWConnection *connection, nw_connection_state_t state, RevenantNWError *error)
{
    @synchronized(connection) {
        if (connection->_value == state || connection->_value == nw_connection_state_cancelled)
            return;
        connection->_value = state;
    }
    nw_connection_state_changed_handler_t handler = connection->_state;
    if (handler)
        handler(state, error);
}

static RevenantNWError *revenant_error(nw_error_domain_t domain, int code)
{
    if (!code)
        return nil;
    RevenantNWError *error = [[RevenantNWError alloc] init];
    error->_domain = domain;
    error->_code = code;
    return error;
}

static RevenantNWError *revenant_posix_error(void)
{
    return revenant_error(nw_error_domain_posix, errno);
}

#pragma mark - the socket

static void revenant_apply_options(RevenantNWConnection *connection, int handle)
{
    RevenantNWParameters *parameters = connection->_parameters;
    RevenantNWProtocolStack *stack = parameters->_stack;
    if (!connection->_isDatagram) {
        RevenantNWProtocolOptions *tcp = stack->_transport;
        NSDictionary *values = tcp ? tcp->_values : nil;
        int on = 1;
        if (revenant_nw_flag((__bridge CFDictionaryRef)values, "no_delay", false))
            setsockopt(handle, IPPROTO_TCP, TCP_NODELAY, &on, sizeof on);
        if (revenant_nw_flag((__bridge CFDictionaryRef)values, "no_options", false))
            setsockopt(handle, IPPROTO_TCP, TCP_NOOPT, &on, sizeof on);
        if (revenant_nw_flag((__bridge CFDictionaryRef)values, "no_push", false))
            setsockopt(handle, IPPROTO_TCP, TCP_NOPUSH, &on, sizeof on);
        if (revenant_nw_flag((__bridge CFDictionaryRef)values, "enable_keepalive", false)) {
            setsockopt(handle, SOL_SOCKET, SO_KEEPALIVE, &on, sizeof on);
            int count = (int)revenant_nw_integer((__bridge CFDictionaryRef)values, "keepalive_count", 0);
            if (count > 0)
                setsockopt(handle, IPPROTO_TCP, TCP_KEEPCNT, &count, sizeof count);
            int idle = (int)revenant_nw_integer((__bridge CFDictionaryRef)values, "keepalive_idle_time", 0);
            if (idle > 0)
                setsockopt(handle, IPPROTO_TCP, TCP_KEEPALIVE, &idle, sizeof idle);
            int interval = (int)revenant_nw_integer((__bridge CFDictionaryRef)values, "keepalive_interval", 0);
            if (interval > 0)
                setsockopt(handle, IPPROTO_TCP, TCP_KEEPINTVL, &interval, sizeof interval);
        }
    }
    RevenantNWProtocolOptions *ip = stack->_internet;
    NSDictionary *values = ip ? ip->_values : nil;
    int on = 1;
    if (revenant_nw_flag((__bridge CFDictionaryRef)values, "disable_multicast_loopback", false))
        setsockopt(handle, IPPROTO_IP, IP_MULTICAST_LOOP, &on, sizeof on);
    if (revenant_nw_flag((__bridge CFDictionaryRef)values, "disable_fragmentation", false))
        setsockopt(handle, IPPROTO_IP, IP_DONTFRAG, &on, sizeof on);
    if (revenant_nw_flag((__bridge CFDictionaryRef)values, "use_minimum_mtu", false))
        setsockopt(handle, IPPROTO_IP, IP_DONTFRAG, &on, sizeof on);
    if (revenant_nw_flag((__bridge CFDictionaryRef)values, "no_delay", false)) {
    }
    RevenantNWEndpointValue *local = parameters->_localEndpoint;
    if (local && local->_address.length) {
        struct sockaddr_storage address;
        memset(&address, 0, sizeof address);
        memcpy(&address, local->_address.bytes, MIN(local->_address.length, sizeof address));
        bind(handle, (const struct sockaddr *)&address, (socklen_t)local->_address.length);
    } else if (local && local->_port.length) {
        uint16_t port = (uint16_t)atoi(local->_port.UTF8String);
        if (port) {
            if (connection->_isDatagram) {
                struct sockaddr_in address;
                memset(&address, 0, sizeof address);
                address.sin_len = sizeof address;
                address.sin_family = AF_INET;
                address.sin_port = htons(port);
                address.sin_addr.s_addr = htonl(INADDR_ANY);
                bind(handle, (const struct sockaddr *)&address, sizeof address);
            } else {
                struct sockaddr_in address;
                memset(&address, 0, sizeof address);
                address.sin_len = sizeof address;
                address.sin_family = AF_INET;
                address.sin_port = htons(port);
                address.sin_addr.s_addr = htonl(INADDR_ANY);
                setsockopt(handle, SOL_SOCKET, SO_REUSEADDR, &on, sizeof on);
                bind(handle, (const struct sockaddr *)&address, sizeof address);
            }
        }
    }
    if (parameters->_reuseLocalAddress) {
        int reuse = 1;
        setsockopt(handle, SOL_SOCKET, SO_REUSEADDR, &reuse, sizeof reuse);
    }
}

#pragma mark - the bytes

static void revenant_received(RevenantNWConnection *connection, NSData *bytes)
{
    connection->_receivedBytes += bytes.length;
    if (connection->_isDatagram && !connection->_framer) {
        [connection->_datagrams addObject:bytes];
        revenant_deliver_received(connection);
        return;
    }
    if (connection->_framer) {
        [connection->_framer->_input appendData:bytes];
        if (connection->_framer->_inputHandler)
            connection->_framer->_inputHandler((nw_framer_t)connection->_framer);
        revenant_deliver_received(connection);
        return;
    }
    [connection->_pendingRead appendData:bytes];
    revenant_deliver_received(connection);
}

static NSData *revenant_framer_message(RevenantNWConnection *connection, BOOL *isComplete)
{
    RevenantNWFramer *framer = connection->_framer;
    while (framer->_delivered.count) {
        NSArray *entry = framer->_delivered.firstObject;
        [framer->_delivered removeObjectAtIndex:0];
        NSData *bytes = entry[0];
        id message = entry[1];
        id complete = entry[2];
        if (isComplete)
            *isComplete = [complete boolValue];
        if ([message isKindOfClass:[RevenantNWProtocolMetadata class]])
            connection->_lastFramerMessage = message;
        return bytes;
    }
    return nil;
}

static void revenant_answer(RevenantNWConnection *connection, RevenantNWReceive *receive, NSData *bytes, BOOL final, BOOL complete,
                            RevenantNWError *error)
{
    [connection->_receives removeObject:receive];
    if (!receive->_completion)
        return;
    nw_content_context_t context = nil;
    if (bytes || complete) {
        context = nw_content_context_create("received");
        nw_content_context_set_is_final(context, final);
        if (connection->_lastFramerMessage) {
            nw_content_context_set_metadata_for_protocol(context, (nw_protocol_metadata_t)connection->_lastFramerMessage);
            connection->_lastFramerMessage = nil;
        }
    }
    dispatch_data_t payload = bytes ? dispatch_data_create(bytes.bytes, bytes.length, connection->_queue, DISPATCH_DATA_DESTRUCTOR_DEFAULT) : nil;
    receive->_completion(payload, context, complete, error);
}

static void revenant_end_operations(RevenantNWConnection *connection, BOOL complete, RevenantNWError *receiveError, RevenantNWError *sendError)
{
    for (RevenantNWReceive *receive in [connection->_receives copy])
        revenant_answer(connection, receive, nil, YES, complete, receiveError);
    for (RevenantNWSend *send in [connection->_sends copy]) {
        [connection->_sends removeObject:send];
        if (send->_completion)
            send->_completion(sendError);
    }
}

static RevenantNWError *revenant_refusal(RevenantNWConnection *connection)
{
    switch (connection->_value) {
        case nw_connection_state_cancelled:
            return revenant_error(nw_error_domain_posix, ECANCELED);
        case nw_connection_state_failed:
            return revenant_error(nw_error_domain_posix, ENOTCONN);
        default:
            return nil;
    }
}

static void revenant_deliver_received(RevenantNWConnection *connection)
{
    while (connection->_receives.count) {
        RevenantNWReceive *receive = connection->_receives.firstObject;
        if (connection->_framer) {
            BOOL complete = NO;
            NSData *message = revenant_framer_message(connection, &complete);
            if (!message)
                break;
            revenant_answer(connection, receive, message, complete, complete, nil);
            continue;
        }
        if (connection->_isDatagram) {
            NSData *message = connection->_datagrams.firstObject;
            if (!message)
                break;
            [connection->_datagrams removeObjectAtIndex:0];
            revenant_answer(connection, receive, message, NO, YES, nil);
            continue;
        }
        NSUInteger length = connection->_pendingRead.length;
        if (!length || (!connection->_finished && (receive->_message || length < receive->_minimum)))
            break;
        NSUInteger take = receive->_maximum ? MIN(length, receive->_maximum) : length;
        NSData *bytes = [connection->_pendingRead subdataWithRange:NSMakeRange(0, take)];
        [connection->_pendingRead replaceBytesInRange:NSMakeRange(0, take) withBytes:NULL length:0];
        revenant_answer(connection, receive, bytes, YES, connection->_finished && take == length, nil);
    }
}

static void revenant_finish_reading(RevenantNWConnection *connection)
{
    connection->_finished = YES;
    if (connection->_sources)
        dispatch_source_cancel(connection->_sources->_readSource);
    revenant_deliver_received(connection);
    for (RevenantNWReceive *receive in [connection->_receives copy])
        revenant_answer(connection, receive, nil, YES, YES, nil);
}

static void revenant_want_write(RevenantNWConnection *connection, BOOL wanted)
{
    RevenantNWSocket *sources = connection->_sources;
    if (!sources || sources->_writing == wanted)
        return;
    sources->_writing = wanted;
    if (wanted)
        dispatch_resume(sources->_writeSource);
    else
        dispatch_suspend(sources->_writeSource);
}

static RevenantNWError *revenant_put(RevenantNWConnection *connection, RevenantNWSend *send, BOOL *blocked)
{
    NSUInteger length = send->_content.length;
    while (send->_written < length) {
        const uint8_t *bytes = (const uint8_t *)send->_content.bytes + send->_written;
        if (connection->_ssl) {
            size_t put = 0;
            OSStatus status = RevenantTLSEngineWrite(connection->_ssl, bytes, length - send->_written, &put);
            send->_written += put;
            connection->_sentBytes += put;
            *blocked = status == errSSLWouldBlock;
            if (*blocked)
                return nil;
            if (status != noErr)
                return revenant_error(nw_error_domain_tls, (int)status);
            continue;
        }
        ssize_t result = write(connection->_socket, bytes, length - send->_written);
        if (result < 0 && errno == EINTR)
            continue;
        if (result < 0) {
            *blocked = errno == EAGAIN || errno == ENOBUFS;
            return *blocked ? nil : revenant_posix_error();
        }
        send->_written += (NSUInteger)result;
        connection->_sentBytes += (uint64_t)result;
    }
    return nil;
}

static void revenant_flush(RevenantNWConnection *connection)
{
    BOOL blocked = NO;
    while (connection->_value == nw_connection_state_ready && connection->_sends.count) {
        RevenantNWSend *send = connection->_sends.firstObject;
        RevenantNWError *error = revenant_put(connection, send, &blocked);
        if (blocked)
            break;
        if (error) {
            revenant_fail(connection, error);
            return;
        }
        [connection->_sends removeObjectAtIndex:0];
        if (send->_isComplete && send->_context && nw_content_context_get_is_final(send->_context) && !connection->_isDatagram) {
            if (connection->_ssl)
                RevenantTLSEngineClose(connection->_ssl);
            shutdown(connection->_socket, SHUT_WR);
        }
        if (send->_completion)
            send->_completion(nil);
    }
    revenant_want_write(connection, blocked);
}

static void revenant_tls_pump(RevenantNWConnection *connection)
{
    uint8_t buffer[16384];
    while (connection->_ssl && !connection->_finished) {
        size_t length = 0;
        OSStatus status = RevenantTLSEngineRead(connection->_ssl, buffer, sizeof buffer, &length);
        if (status == errSSLWouldBlock)
            return;
        if (status == errSSLClosedGraceful || status == errSSLClosedNoNotify) {
            revenant_finish_reading(connection);
            return;
        }
        if (status != noErr) {
            revenant_fail(connection, revenant_error(nw_error_domain_tls, (int)status));
            return;
        }
        revenant_received(connection, [NSData dataWithBytes:buffer length:length]);
    }
}

static void revenant_readable(RevenantNWConnection *connection)
{
    uint8_t buffer[65536];
    while (connection->_socket >= 0 && !connection->_finished) {
        ssize_t got = read(connection->_socket, buffer, sizeof buffer);
        if (got > 0 || (got == 0 && connection->_isDatagram)) {
            revenant_received(connection, [NSData dataWithBytes:buffer length:(NSUInteger)got]);
            continue;
        }
        if (got == 0) {
            revenant_finish_reading(connection);
            return;
        }
        if (errno == EINTR)
            continue;
        if (errno != EAGAIN)
            revenant_fail(connection, revenant_posix_error());
        return;
    }
}

static void revenant_tls_publish_metadata(RevenantNWConnection *connection)
{
    if (!connection->_secureMetadata)
        return;
    RevenantSecProtocolMetadata *metadata = (RevenantSecProtocolMetadata *)nw_tls_copy_sec_protocol_metadata((nw_protocol_metadata_t)connection->_secureMetadata);
    if (!metadata)
        return;
    metadata.negotiatedVersion = RevenantTLSEngineNegotiatedVersion(connection->_ssl);
    metadata.negotiatedCipherSuite = RevenantTLSEngineNegotiatedCipherSuite(connection->_ssl);
    size_t length = 0;
    const uint8_t *protocol = RevenantTLSEngineNegotiatedProtocol(connection->_ssl, &length);
    metadata.negotiatedProtocol = protocol ? [[NSString alloc] initWithBytes:protocol length:length encoding:NSUTF8StringEncoding] : nil;
    const uint8_t *ocsp = RevenantTLSEngineOCSPResponse(connection->_ssl, &length);
    metadata.ocspResponse = ocsp ? [NSData dataWithBytes:ocsp length:length] : nil;
}

static void revenant_established(RevenantNWConnection *connection)
{
    revenant_report_state(connection, nw_connection_state_ready, nil);
    connection->_viable = YES;
    connection->_viableKnown = YES;
    if (connection->_viability)
        connection->_viability(true);
    revenant_flush(connection);
}

static void revenant_handshake(RevenantNWConnection *connection)
{
    OSStatus status = RevenantTLSEngineHandshake(connection->_ssl);
    if (status == errSSLWouldBlock) {
        revenant_want_write(connection, RevenantTLSEngineWantsWrite(connection->_ssl));
        return;
    }
    if (status != noErr) {
        revenant_fail(connection, revenant_error(nw_error_domain_tls, (int)status));
        return;
    }
    connection->_handshaking = NO;
    revenant_want_write(connection, NO);
    revenant_tls_publish_metadata(connection);
    revenant_established(connection);
    revenant_tls_pump(connection);
}

#pragma mark - opening and closing

static void revenant_watch_path(RevenantNWConnection *connection)
{
    nw_path_monitor_t monitor = nw_path_monitor_create();
    connection->_monitor = monitor;
    nw_path_monitor_set_queue(monitor, connection->_queue);
    __weak RevenantNWConnection *weak = connection;
    nw_path_monitor_set_update_handler(monitor, ^(nw_path_t path) {
        RevenantNWConnection *self = weak;
        if (!self || self->_cancelled)
            return;
        nw_path_t before = self->_currentPath;
        if (before && nw_path_is_equal(before, path))
            return;
        self->_currentPath = path;
        BOOL satisfied = nw_path_get_status(path) == nw_path_status_satisfied;
        if (self->_path)
            self->_path(path);
        if (!before) {
            revenant_begin(self);
            return;
        }
        if (satisfied && self->_value == nw_connection_state_waiting) {
            nw_connection_restart((nw_connection_t)self);
            return;
        }
        if (self->_viableKnown && self->_viable != satisfied) {
            self->_viable = satisfied;
            if (self->_viability)
                self->_viability(satisfied);
        }
    });
    nw_path_monitor_start(monitor);
}

static void revenant_make_framer(RevenantNWConnection *connection)
{
    RevenantNWProtocolOptions *options = revenant_stack_framer(connection->_parameters);
    if (!options)
        return;
    RevenantNWFramer *framer = [[RevenantNWFramer alloc] init];
    framer->_definition = options->_definition;
    framer->_options = options;
    framer->_parameters = connection->_parameters;
    framer->_localEndpoint = connection->_parameters->_localEndpoint;
    framer->_remoteEndpoint = connection->_endpoint;
    framer->_queue = connection->_queue;
    framer->_input = [NSMutableData data];
    framer->_output = [NSMutableData data];
    framer->_delivered = [NSMutableArray array];
    framer->_pendingWakeups = [NSMutableArray array];
    connection->_framer = framer;
}

static void revenant_release_socket(RevenantNWConnection *connection)
{
    if (connection->_ssl) {
        RevenantTLSEngineClose(connection->_ssl);
        RevenantTLSEngineFree(connection->_ssl);
        connection->_ssl = NULL;
    }
    connection->_handshaking = NO;
    if (connection->_sources) {
        revenant_want_write(connection, YES);
        dispatch_source_cancel(connection->_sources->_readSource);
        dispatch_source_cancel(connection->_sources->_writeSource);
        connection->_sources = nil;
    } else if (connection->_socket >= 0) {
        close(connection->_socket);
    }
    connection->_socket = -1;
}

static void revenant_install_sources(RevenantNWConnection *connection)
{
    RevenantNWSocket *sources = [[RevenantNWSocket alloc] init];
    int handle = connection->_socket;
    sources->_readSource = dispatch_source_create(DISPATCH_SOURCE_TYPE_READ, (uintptr_t)handle, 0, connection->_queue);
    sources->_writeSource = dispatch_source_create(DISPATCH_SOURCE_TYPE_WRITE, (uintptr_t)handle, 0, connection->_queue);
    dispatch_group_t cancelled = dispatch_group_create();
    dispatch_block_t leave = ^{
        dispatch_group_leave(cancelled);
    };
    dispatch_group_enter(cancelled);
    dispatch_group_enter(cancelled);
    dispatch_source_set_cancel_handler(sources->_readSource, leave);
    dispatch_source_set_cancel_handler(sources->_writeSource, leave);
    dispatch_group_notify(cancelled, connection->_queue, ^{
        close(handle);
    });
    __weak RevenantNWConnection *weak = connection;
    __weak RevenantNWSocket *current = sources;
    dispatch_source_set_event_handler(sources->_readSource, ^{
        RevenantNWConnection *self = weak;
        if (!self || !self->_sources || self->_sources != current)
            return;
        if (self->_handshaking)
            revenant_handshake(self);
        else if (self->_ssl)
            revenant_tls_pump(self);
        else
            revenant_readable(self);
    });
    dispatch_source_set_event_handler(sources->_writeSource, ^{
        RevenantNWConnection *self = weak;
        if (!self || !self->_sources || self->_sources != current)
            return;
        if (self->_handshaking)
            revenant_handshake(self);
        else
            revenant_flush(self);
    });
    connection->_sources = sources;
    dispatch_resume(sources->_readSource);
}

void RevenantNWConnectionAttach(nw_connection_t value, int handle, BOOL connected)
{
    RevenantNWConnection *connection = (RevenantNWConnection *)value;
    (void)connected;
    if (!connection || handle < 0)
        return;
    @synchronized(connection) {
        if (connection->_cancelled)
            return;
        connection->_socket = handle;
        connection->_currentEndpoint = connection->_endpoint;
    }
    revenant_nw_set_nonblocking(handle);
    RevenantNWParameters *parameters = connection->_parameters;
    connection->_isDatagram = revenant_is_datagram(parameters);
    connection->_secure = revenant_is_secure(parameters);
}

int revenant_nw_connection_socket(nw_connection_t value)
{
    return ((RevenantNWConnection *)value)->_socket;
}

BOOL RevenantNWConnectionHasQueue(nw_connection_t value)
{
    return ((RevenantNWConnection *)value)->_queue != NULL;
}

BOOL RevenantNWConnectionTakeSocket(nw_connection_t value, int *out_handle, void *out_endpoint, void *out_parameters)
{
    RevenantNWConnection *connection = (RevenantNWConnection *)value;
    if (!connection)
        return NO;
    @synchronized(connection) {
        if (connection->_socket < 0)
            return NO;
        if (out_handle)
            *out_handle = connection->_socket;
        if (out_endpoint)
            *(RevenantNWEndpointValue * _Nonnull __unsafe_unretained *)out_endpoint = connection->_currentEndpoint;
        if (out_parameters)
            *(nw_parameters_t __unsafe_unretained *)out_parameters = connection->_parameters;
        connection->_socket = -1;
    }
    return YES;
}

static void revenant_ready(RevenantNWConnection *connection)
{
    RevenantNWProtocolMetadata *ip = [[RevenantNWProtocolMetadata alloc] init];
    ip->_definition = (RevenantNWProtocolDefinition *)nw_protocol_copy_ip_definition();
    ip->_values = [NSMutableDictionary dictionary];
    ip->_objects = [NSMutableDictionary dictionary];
    revenant_nw_set_integer((__bridge CFMutableDictionaryRef)ip->_values, "service_class", connection->_parameters->_serviceClass);
    connection->_ipMetadata = ip;

    if (!connection->_isDatagram) {
        RevenantNWProtocolMetadata *tcp = [[RevenantNWProtocolMetadata alloc] init];
        tcp->_definition = (RevenantNWProtocolDefinition *)nw_protocol_copy_tcp_definition();
        tcp->_values = [NSMutableDictionary dictionary];
        tcp->_objects = [NSMutableDictionary dictionary];
        revenant_nw_set_integer((__bridge CFMutableDictionaryRef)tcp->_values, "available_send_buffer",
                              revenant_nw_available_send_buffer(connection->_socket));
        revenant_nw_set_integer((__bridge CFMutableDictionaryRef)tcp->_values, "available_receive_buffer",
                              revenant_nw_available_receive_buffer(connection->_socket));
        connection->_transportMetadata = tcp;
    } else {
        RevenantNWProtocolMetadata *udp = [[RevenantNWProtocolMetadata alloc] init];
        udp->_definition = (RevenantNWProtocolDefinition *)nw_protocol_copy_udp_definition();
        udp->_values = [NSMutableDictionary dictionary];
        udp->_objects = [NSMutableDictionary dictionary];
        connection->_transportMetadata = udp;
    }

    revenant_make_framer(connection);
    revenant_install_sources(connection);

    if (connection->_secure) {
        RevenantNWProtocolMetadata *tls = [[RevenantNWProtocolMetadata alloc] init];
        tls->_definition = (RevenantNWProtocolDefinition *)nw_protocol_copy_tls_definition();
        tls->_values = [NSMutableDictionary dictionary];
        tls->_objects = [NSMutableDictionary dictionary];
        connection->_secureMetadata = tls;
        RevenantSecProtocolOptions *secOptions = revenant_tls_options(connection->_parameters) ?: [[RevenantSecProtocolOptions alloc] init];
        NSString *hostname = connection->_endpoint->_hostname.length ? connection->_endpoint->_hostname : nil;
        char reason[512] = "";
        OSStatus status = noErr;
        connection->_ssl = RevenantTLSEngineCreate((__bridge const void *)secOptions, connection->_socket, hostname.UTF8String, false,
                                                   reason, sizeof reason, &status);
        if (!connection->_ssl) {
            fprintf(stderr, "Network: TLS setting refused: %s\n", reason);
            revenant_fail(connection, revenant_error(nw_error_domain_tls, (int)status));
            return;
        }
        connection->_handshaking = YES;
        revenant_handshake(connection);
        return;
    }
    revenant_established(connection);
}

static void revenant_connected(RevenantNWConnection *connection, int handle, uint32_t attempt)
{
    dispatch_async(connection->_queue, ^{
        if (connection->_value != nw_connection_state_preparing || connection->_attempts != attempt) {
            close(handle);
            return;
        }
        connection->_socket = handle;
        connection->_currentEndpoint = connection->_endpoint;
        revenant_nw_set_nonblocking(handle);
        revenant_ready(connection);
    });
}

static void revenant_wait(RevenantNWConnection *connection, RevenantNWError *error, uint32_t attempt)
{
    dispatch_async(connection->_queue, ^{
        if (connection->_value != nw_connection_state_preparing || connection->_attempts != attempt)
            return;
        connection->_failure = error;
        revenant_end_operations(connection, YES, error, error);
        revenant_report_state(connection, nw_connection_state_waiting, error);
    });
}

static RevenantNWError *revenant_resolution_error(int failure)
{
    enum { NO_SUCH_RECORD = -65554, UNKNOWN = -65537, TIMED_OUT = -65568 };
    int code = failure == EAI_NONAME || failure == EAI_NODATA ? NO_SUCH_RECORD : failure == EAI_AGAIN ? TIMED_OUT : UNKNOWN;
    return revenant_error(nw_error_domain_dns, code);
}

static RevenantSecProtocolOptions *revenant_tls_options(RevenantNWParameters *parameters)
{
    RevenantNWProtocolOptions *tls = revenant_stack_application(parameters, @"nw_tls");
    return tls ? tls->_objects[@"sec_protocol_options"] : nil;
}

static int revenant_connect(RevenantNWConnection *connection, int family, int type, int protocol, const struct sockaddr *address,
                            socklen_t length, int *failure)
{
    int handle = revenant_nw_blocking_socket(family, type, protocol);
    if (handle < 0) {
        *failure = errno;
        return -1;
    }
    revenant_apply_options(connection, handle);
    if (connect(handle, address, length) == 0)
        return handle;
    *failure = errno;
    close(handle);
    return -1;
}

static void revenant_open(RevenantNWConnection *connection)
{
    RevenantNWEndpointValue *endpoint = connection->_endpoint;
    uint32_t attempt = connection->_attempts;
    int type = connection->_isDatagram ? SOCK_DGRAM : SOCK_STREAM;
    int protocol = connection->_isDatagram ? IPPROTO_UDP : IPPROTO_TCP;
    RevenantNWPrivacyContext *privacy = connection->_parameters->_privacyContext;
    if (endpoint->_hostname && privacy && privacy->_requireEncrypted) {
        revenant_fail(connection, revenant_error(nw_error_domain_dns, EAI_FAIL));
        return;
    }
    dispatch_async(connection->_connectQueue, ^{
        int failure = ECONNREFUSED;
        int handle = -1;
        if (endpoint->_hostname) {
            struct addrinfo hints = {.ai_family = AF_UNSPEC, .ai_socktype = type, .ai_protocol = protocol};
            struct addrinfo *list = NULL;
            const char *service = endpoint->_port.length ? endpoint->_port.UTF8String : NULL;
            int unresolved = getaddrinfo(endpoint->_hostname.UTF8String, service, &hints, &list);
            if (unresolved) {
                revenant_wait(connection, revenant_resolution_error(unresolved), attempt);
                return;
            }
            for (struct addrinfo *entry = list; entry && handle < 0; entry = entry->ai_next)
                handle = revenant_connect(connection, entry->ai_family, type, protocol, entry->ai_addr, entry->ai_addrlen, &failure);
            freeaddrinfo(list);
        } else if (endpoint->_address.length) {
            const struct sockaddr *address = endpoint->_address.bytes;
            handle = revenant_connect(connection, address->sa_family, type, protocol, address, (socklen_t)endpoint->_address.length, &failure);
        } else {
            revenant_wait(connection, revenant_resolution_error(EAI_NONAME), attempt);
            return;
        }
        if (handle < 0)
            revenant_wait(connection, revenant_error(nw_error_domain_posix, failure), attempt);
        else
            revenant_connected(connection, handle, attempt);
    });
}

static void revenant_fail(RevenantNWConnection *connection, RevenantNWError *error)
{
    if (connection->_value == nw_connection_state_failed || connection->_value == nw_connection_state_cancelled)
        return;
    revenant_release_socket(connection);
    connection->_failure = error;
    revenant_end_operations(connection, YES, error, error);
    revenant_report_state(connection, nw_connection_state_failed, error);
}

static void revenant_cancel(RevenantNWConnection *connection, BOOL force)
{
    @synchronized(connection) {
        if (connection->_cancelled)
            return;
        connection->_cancelled = YES;
    }
    if (force && connection->_socket >= 0) {
        struct linger reset = {1, 0};
        setsockopt(connection->_socket, SOL_SOCKET, SO_LINGER, &reset, sizeof reset);
    }
    revenant_release_socket(connection);
    if (connection->_monitor) {
        nw_path_monitor_cancel(connection->_monitor);
        connection->_monitor = nil;
    }
    RevenantNWError *cancelled = revenant_error(nw_error_domain_posix, ECANCELED);
    revenant_end_operations(connection, NO, cancelled, cancelled);
    revenant_report_state(connection, nw_connection_state_cancelled, connection->_failure);
    connection->_path = nil;
    connection->_viability = nil;
    connection->_betterPath = nil;
    connection->_state = nil;
    connection->_running = nil;
}

static void revenant_begin(RevenantNWConnection *connection)
{
    revenant_report_state(connection, nw_connection_state_preparing, nil);
    if (connection->_socket >= 0)
        revenant_ready(connection);
    else
        revenant_open(connection);
}

static dispatch_queue_t revenant_queue(RevenantNWConnection *connection)
{
    return connection->_queue ?: dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_DEFAULT, 0);
}

#pragma mark - the calls

BACKPORT_RETAINED nw_connection_t BACKPORT_IMPL(nw_connection_create)(nw_endpoint_t endpoint, nw_parameters_t parameters)
{
    if (!endpoint || !parameters)
        return nil;
    RevenantNWConnection *connection = [[RevenantNWConnection alloc] init];
    connection->_endpoint = (RevenantNWEndpointValue *)endpoint;
    connection->_parameters = (RevenantNWParameters *)parameters;
    connection->_socket = -1;
    connection->_connectQueue = dispatch_queue_create("revenant.connect", DISPATCH_QUEUE_SERIAL);
    connection->_sends = [NSMutableArray array];
    connection->_receives = [NSMutableArray array];
    connection->_datagrams = [NSMutableArray array];
    connection->_pendingRead = [NSMutableData data];
    connection->_value = nw_connection_state_setup;
    return connection;
}

BACKPORT_RETAINED nw_endpoint_t BACKPORT_IMPL(nw_connection_copy_endpoint)(nw_connection_t connection)
{
    return connection ? ((RevenantNWConnection *)connection)->_endpoint : NULL;
}

BACKPORT_RETAINED nw_parameters_t BACKPORT_IMPL(nw_connection_copy_parameters)(nw_connection_t connection)
{
    return connection ? ((RevenantNWConnection *)connection)->_parameters : NULL;
}

void BACKPORT_IMPL(nw_connection_set_queue)(nw_connection_t connection, dispatch_queue_t queue)
{
    if (connection)
        ((RevenantNWConnection *)connection)->_queue = queue;
}

void BACKPORT_IMPL(nw_connection_set_path_changed_handler)(nw_connection_t connection, nw_connection_path_event_handler_t handler)
{
    if (connection)
        ((RevenantNWConnection *)connection)->_path = [handler copy];
}

void BACKPORT_IMPL(nw_connection_set_viability_changed_handler)(nw_connection_t connection, nw_connection_boolean_event_handler_t handler)
{
    if (connection)
        ((RevenantNWConnection *)connection)->_viability = [handler copy];
}

void BACKPORT_IMPL(nw_connection_set_better_path_available_handler)(nw_connection_t connection, nw_connection_boolean_event_handler_t handler)
{
    if (connection)
        ((RevenantNWConnection *)connection)->_betterPath = [handler copy];
}

void BACKPORT_IMPL(nw_connection_set_state_changed_handler)(nw_connection_t connection, nw_connection_state_changed_handler_t handler)
{
    if (connection)
        ((RevenantNWConnection *)connection)->_state = [handler copy];
}

void BACKPORT_IMPL(nw_connection_start)(nw_connection_t connection)
{
    if (!connection)
        return;
    RevenantNWConnection *self = (RevenantNWConnection *)connection;
    @synchronized(self) {
        if (self->_started || self->_cancelled || !self->_queue)
            return;
        self->_started = YES;
        self->_running = self;
    }
    dispatch_async(self->_queue, ^{
        if (self->_cancelled)
            return;
        self->_startedAtMilliseconds = revenant_nw_uptime_milliseconds();
        self->_isDatagram = revenant_is_datagram(self->_parameters);
        self->_secure = revenant_is_secure(self->_parameters);
        revenant_watch_path(self);
    });
}

void BACKPORT_IMPL(nw_connection_cancel)(nw_connection_t connection)
{
    if (!connection)
        return;
    RevenantNWConnection *self = (RevenantNWConnection *)connection;
    dispatch_async(revenant_queue(self), ^{
        revenant_cancel(self, NO);
    });
}

void BACKPORT_IMPL(nw_connection_force_cancel)(nw_connection_t connection)
{
    if (!connection)
        return;
    RevenantNWConnection *self = (RevenantNWConnection *)connection;
    dispatch_async(revenant_queue(self), ^{
        revenant_cancel(self, YES);
    });
}

void BACKPORT_IMPL(nw_connection_restart)(nw_connection_t connection)
{
    if (!connection)
        return;
    RevenantNWConnection *self = (RevenantNWConnection *)connection;
    dispatch_async(revenant_queue(self), ^{
        if (self->_value != nw_connection_state_waiting)
            return;
        self->_attempts++;
        self->_failure = nil;
        revenant_report_state(self, nw_connection_state_preparing, nil);
        revenant_open(self);
    });
}

void BACKPORT_IMPL(nw_connection_cancel_current_endpoint)(nw_connection_t connection)
{
    if (!connection)
        return;
    RevenantNWConnection *self = (RevenantNWConnection *)connection;
    dispatch_async(revenant_queue(self), ^{
        if (self->_value != nw_connection_state_ready)
            return;
        self->_currentEndpoint = nil;
        revenant_want_write(self, NO);
        if (!self->_finished)
            dispatch_source_cancel(self->_sources->_readSource);
        RevenantNWError *down = revenant_error(nw_error_domain_posix, ENETDOWN);
        revenant_report_state(self, nw_connection_state_failed, down);
        revenant_end_operations(self, YES, nil, down);
    });
}

void BACKPORT_IMPL(nw_connection_batch)(nw_connection_t connection, dispatch_block_t batch_block)
{
    if (!connection)
        return;
    RevenantNWConnection *self = (RevenantNWConnection *)connection;
    if (!batch_block)
        return;
    dispatch_async(self->_queue ?: dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_DEFAULT, 0), ^{
        @synchronized(self) {
            batch_block();
        }
    });
}

BACKPORT_RETAINED nw_path_t BACKPORT_IMPL(nw_connection_copy_current_path)(nw_connection_t connection)
{
    RevenantNWConnection *value = (RevenantNWConnection *)connection;
    return value ? value->_currentPath : NULL;
}

uint32_t BACKPORT_IMPL(nw_connection_get_maximum_datagram_size)(nw_connection_t connection)
{
    RevenantNWConnection *self = (RevenantNWConnection *)connection;
    if (!self || self->_socket < 0)
        return 0;
    struct sockaddr_storage local;
    memset(&local, 0, sizeof local);
    socklen_t length = sizeof local;
    if (getsockname(self->_socket, (struct sockaddr *)&local, &length) != 0)
        return 0;
    struct ifaddrs *list = NULL;
    if (getifaddrs(&list) != 0 || !list)
        return 0;
    const void *wanted = local.ss_family == AF_INET ? (const void *)&((struct sockaddr_in *)&local)->sin_addr
                                                    : (const void *)&((struct sockaddr_in6 *)&local)->sin6_addr;
    size_t family = local.ss_family == AF_INET ? sizeof(struct in_addr) : sizeof(struct in6_addr);
    uint32_t mtu = 1500;
    for (struct ifaddrs *item = list; item; item = item->ifa_next) {
        if (!item->ifa_addr)
            continue;
        BOOL matches = NO;
        if (item->ifa_addr->sa_family == AF_INET)
            matches = !memcmp(&((struct sockaddr_in *)item->ifa_addr)->sin_addr, wanted, family);
        else if (item->ifa_addr->sa_family == AF_INET6)
            matches = !memcmp(&((struct sockaddr_in6 *)item->ifa_addr)->sin6_addr, wanted, family);
        if (!matches)
            continue;
        int probe = revenant_nw_socket(AF_INET, SOCK_DGRAM, 0);
        if (probe >= 0) {
            struct ifreq request;
            memset(&request, 0, sizeof request);
            strncpy(request.ifr_name, item->ifa_name, IFNAMSIZ - 1);
            if (ioctl(probe, SIOCGIFMTU, &request) == 0 && request.ifr_mtu > 0)
                mtu = (uint32_t)request.ifr_mtu;
            close(probe);
        }
        break;
    }
    freeifaddrs(list);
    size_t overhead = self->_isDatagram ? 20u + 8u : 20u + 20u;
    return mtu > overhead ? mtu - (uint32_t)overhead : 0;
}

char *BACKPORT_IMPL(nw_connection_copy_description)(nw_connection_t connection)
{
    RevenantNWConnection *self = (RevenantNWConnection *)connection;
    if (!self)
        return NULL;
    NSMutableString *text = [NSMutableString string];
    [text appendFormat:@"[C1 %@ ", self->_endpoint->_hostname.length ? self->_endpoint->_hostname : @"?"];
    if (self->_endpoint->_port.length)
        [text appendFormat:@":%@", self->_endpoint->_port];
    [text appendString:self->_isDatagram ? @" udp" : @" tcp"];
    if (self->_secure)
        [text appendString:@", tls"];
    if (self->_framer)
        [text appendFormat:@", %@", self->_framer->_definition->_family];
    [text appendFormat:@", attribution: %@", self->_parameters->_attribution == nw_parameters_attribution_user ? @"user" : @"developer"];
    if (self->_currentPath) {
        nw_path_status_t status = nw_path_get_status(self->_currentPath);
        [text appendFormat:@", path %@", status == nw_path_status_satisfied ? @"satisfied" :
                                      status == nw_path_status_satisfiable ? @"satisfiable" : @"unsatisfied"];
        __block NSString *interface = nil;
        nw_path_enumerate_interfaces(self->_currentPath, ^bool(nw_interface_t found) {
            interface = @(nw_interface_get_name(found) ?: "?");
            return false;
        });
        if (interface)
            [text appendFormat:@", interface: %@", interface];
    }
    if (self->_viableKnown)
        [text appendFormat:@", viable"];
    [text appendString:@"]"];
    return revenant_nw_copy_cstring(text.UTF8String);
}

void BACKPORT_IMPL(nw_connection_send)(nw_connection_t connection, dispatch_data_t content, nw_content_context_t context,
                        bool is_complete, nw_connection_send_completion_t completion)
{
    if (!connection)
        return;
    RevenantNWConnection *self = (RevenantNWConnection *)connection;
    if (!self->_queue) {
        if (completion)
            completion(revenant_error(nw_error_domain_posix, EINVAL));
        return;
    }
    dispatch_async(self->_queue, ^{
        RevenantNWError *refusal = revenant_refusal(self);
        if (refusal) {
            if (completion)
                completion(refusal);
            return;
        }
        RevenantNWSend *send = [[RevenantNWSend alloc] init];
        size_t length = content ? dispatch_data_get_size(content) : 0;
        NSMutableData *bytes = [NSMutableData dataWithLength:length];
        if (length) {
            __block size_t written = 0;
            dispatch_data_apply(content, ^bool(dispatch_data_t region, size_t offset, const void *buffer, size_t size) {
                memcpy((uint8_t *)bytes.mutableBytes + offset, buffer, size);
                written += size;
                return true;
            });
            (void)written;
        }
        send->_content = bytes;
        send->_context = context;
        send->_isComplete = is_complete;
        send->_completion = completion;
        [self->_sends addObject:send];
        revenant_flush(self);
    });
}

static void revenant_receive(nw_connection_t connection, uint32_t minimum, uint32_t maximum, BOOL message,
                             nw_connection_receive_completion_t completion)
{
    if (!connection)
        return;
    RevenantNWConnection *self = (RevenantNWConnection *)connection;
    if (!self->_queue) {
        if (completion)
            completion(NULL, NULL, true, NULL);
        return;
    }
    dispatch_async(self->_queue, ^{
        RevenantNWReceive *receive = [[RevenantNWReceive alloc] init];
        receive->_minimum = minimum;
        receive->_maximum = maximum;
        receive->_message = message;
        receive->_completion = completion;
        [self->_receives addObject:receive];
        RevenantNWError *refusal = revenant_refusal(self);
        if (refusal) {
            revenant_answer(self, receive, nil, NO, NO, refusal);
            return;
        }
        revenant_deliver_received(self);
        if (self->_finished && [self->_receives containsObject:receive])
            revenant_answer(self, receive, nil, NO, NO, revenant_error(nw_error_domain_posix, ENODATA));
    });
}

void BACKPORT_IMPL(nw_connection_receive)(nw_connection_t connection, uint32_t minimum_incomplete_length, uint32_t maximum_length,
                           nw_connection_receive_completion_t completion)
{
    revenant_receive(connection, minimum_incomplete_length, maximum_length, NO, completion);
}

void BACKPORT_IMPL(nw_connection_receive_message)(nw_connection_t connection, nw_connection_receive_completion_t completion)
{
    revenant_receive(connection, 0, 0, YES, completion);
}

BACKPORT_RETAINED nw_protocol_metadata_t BACKPORT_IMPL(nw_connection_copy_protocol_metadata)(nw_connection_t connection, nw_protocol_definition_t definition)
{
    RevenantNWConnection *self = (RevenantNWConnection *)connection;
    if (!self || !definition)
        return NULL;
    RevenantNWProtocolDefinition *wanted = (RevenantNWProtocolDefinition *)definition;
    if (self->_ipMetadata && [self->_ipMetadata->_definition->_family isEqualToString:wanted->_family])
        return self->_ipMetadata;
    if (self->_transportMetadata && [self->_transportMetadata->_definition->_family isEqualToString:wanted->_family])
        return self->_transportMetadata;
    if (self->_secureMetadata && [self->_secureMetadata->_definition->_family isEqualToString:wanted->_family])
        return self->_secureMetadata;
    return NULL;
}

nw_establishment_report_t RevenantNWConnectionEstablishmentReport(nw_connection_t connection)
{
    RevenantNWConnection *self = (RevenantNWConnection *)connection;
    if (!self)
        return NULL;
    RevenantNWEstablishmentReport *report = [[RevenantNWEstablishmentReport alloc] init];
    report->_protocols = [NSMutableArray array];
    report->_protocolHandshakeMilliseconds = [NSMutableArray array];
    report->_protocolHandshakeRTTMilliseconds = [NSMutableArray array];
    report->_resolutions = [NSMutableArray array];
    report->_resolutionReports = [NSMutableArray array];
    report->_durationMilliseconds = self->_startedAtMilliseconds
        ? revenant_nw_uptime_milliseconds() - self->_startedAtMilliseconds : 0;
    report->_previousAttemptCount = self->_attempts;
    [report->_protocols addObject:(RevenantNWProtocolDefinition *)nw_protocol_copy_udp_definition()];
    if (!self->_isDatagram)
        [report->_protocols addObject:(RevenantNWProtocolDefinition *)nw_protocol_copy_tcp_definition()];
    if (self->_secure)
        [report->_protocols addObject:(RevenantNWProtocolDefinition *)nw_protocol_copy_tls_definition()];
    [report->_protocols addObject:(RevenantNWProtocolDefinition *)nw_protocol_copy_ip_definition()];
    while (report->_protocolHandshakeMilliseconds.count < report->_protocols.count) {
        [report->_protocolHandshakeMilliseconds addObject:@(0)];
        [report->_protocolHandshakeRTTMilliseconds addObject:@(0)];
    }
    if (self->_currentEndpoint) {
        [report->_resolutions addObject:self->_currentEndpoint];
        RevenantNWResolutionReport *resolution = [[RevenantNWResolutionReport alloc] init];
        resolution->_endpoints = [NSMutableArray arrayWithObject:self->_currentEndpoint];
        resolution->_endpointCount = 1;
        resolution->_milliseconds = report->_durationMilliseconds;
        resolution->_protocol = self->_isDatagram ? nw_report_resolution_protocol_udp
            : (self->_secure ? nw_report_resolution_protocol_tls : nw_report_resolution_protocol_tcp);
        resolution->_source = nw_report_resolution_source_query;
        resolution->_successful = self->_currentEndpoint;
        resolution->_preferred = self->_currentEndpoint;
        [report->_resolutionReports addObject:resolution];
    }
    return report;
}

nw_data_transfer_report_t RevenantNWConnectionDataTransferReport(nw_connection_t connection)
{
    RevenantNWConnection *self = (RevenantNWConnection *)connection;
    if (!self)
        return NULL;
    RevenantNWDataTransferReport *report = [[RevenantNWDataTransferReport alloc] init];
    report->_sentApplicationBytes = self->_sentBytes;
    report->_receivedApplicationBytes = self->_receivedBytes;
    report->_sentTransportBytes = self->_sentBytes;
    report->_receivedTransportBytes = self->_receivedBytes;
    report->_durationMilliseconds = self->_startedAtMilliseconds
        ? revenant_nw_uptime_milliseconds() - self->_startedAtMilliseconds : 0;
    if (self->_socket >= 0 && !self->_isDatagram) {
        uint64_t smoothed = 0, minimum = 0, variance = 0;
        if (revenant_nw_tcp_round_trips(self->_socket, &smoothed, &minimum, &variance)) {
            report->_smoothedRTTMilliseconds = smoothed;
            report->_minimumRTTMilliseconds = minimum;
            report->_rttVarianceMilliseconds = variance;
        }
    }
    if (self->_currentPath) {
        __block nw_interface_t interface = NULL;
        nw_path_enumerate_interfaces(self->_currentPath, ^bool(nw_interface_t found) {
            interface = found;
            return false;
        });
        report->_interface = interface;
    }
    return report;
}
