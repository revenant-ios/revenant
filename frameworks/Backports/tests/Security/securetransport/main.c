#include <Security/SecIdentity.h>
#include <Security/SecImportExport.h>
#include <Security/SecPolicy.h>
#include <Security/SecTrust.h>
#include <Security/SecureTransport.h>
#include <arpa/inet.h>
#include <netinet/in.h>
#include <openssl/bio.h>
#include <openssl/pkcs12.h>
#include <openssl/ssl.h>
#include <pthread.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/socket.h>
#include <unistd.h>

#define CONNECTIONS 3
#define CLIENT_AUTH_CONNECTIONS 3

struct server {
    SSL_CTX *context;
    int listener;
    int connections;
    int names;
};

static void require(int ok, const char *what)
{
    if (!ok) {
        fprintf(stderr, "%s\n", what);
        exit(1);
    }
}

static void check(OSStatus status, const char *what)
{
    if (status != noErr) {
        fprintf(stderr, "%s: %d\n", what, (int)status);
        exit(1);
    }
}

static CFDataRef readFile(const char *path)
{
    FILE *file = fopen(path, "rb");
    require(file != NULL, "the identity file does not open");
    fseek(file, 0, SEEK_END);
    long size = ftell(file);
    fseek(file, 0, SEEK_SET);
    unsigned char *bytes = malloc((size_t)size);
    require(bytes != NULL && fread(bytes, 1, (size_t)size, file) == (size_t)size, "the identity file does not read");
    fclose(file);
    CFDataRef data = CFDataCreate(NULL, bytes, size);
    free(bytes);
    return data;
}

static int selectProtocol(SSL *ssl, const uint8_t **selected, uint8_t *length, const uint8_t *offered, unsigned offeredLength, void *argument)
{
    static const uint8_t accepted[] = "\x08" "http/1.1";
    return SSL_select_next_proto((uint8_t **)selected, length, accepted, sizeof accepted - 1, offered, offeredLength) == OPENSSL_NPN_NEGOTIATED
        ? SSL_TLSEXT_ERR_OK : SSL_TLSEXT_ERR_NOACK;
}

static SSL_CTX *serverContext(const char *path)
{
    BIO *bio = BIO_new_file(path, "rb");
    require(bio != NULL, "the identity file does not open for the server");
    PKCS12 *p12 = d2i_PKCS12_bio(bio, NULL);
    BIO_free(bio);
    require(p12 != NULL, "the identity is not PKCS#12");
    EVP_PKEY *key = NULL;
    X509 *cert = NULL;
    STACK_OF(X509) *chain = NULL;
    require(PKCS12_parse(p12, "revenant", &key, &cert, &chain) == 1, "the server identity does not parse");
    PKCS12_free(p12);
    SSL_CTX *context = SSL_CTX_new(TLS_server_method());
    require(context != NULL, "the server context does not allocate");
    require(SSL_CTX_use_certificate(context, cert) == 1, "the server certificate is not used");
    require(SSL_CTX_use_PrivateKey(context, key) == 1, "the server key is not used");
    X509_free(cert);
    EVP_PKEY_free(key);
    sk_X509_pop_free(chain, X509_free);
    SSL_CTX_set_alpn_select_cb(context, selectProtocol, NULL);
    return context;
}

static enum ssl_verify_result_t acceptClient(SSL *ssl, uint8_t *alert)
{
    return ssl_verify_ok;
}

static void askForCertificate(SSL_CTX *context)
{
    SSL_CTX_set_custom_verify(context, SSL_VERIFY_PEER, acceptClient);
    X509_NAME *name = X509_NAME_new();
    require(X509_NAME_add_entry_by_txt(name, "CN", MBSTRING_ASC, (const uint8_t *)"asked", -1, -1, 0) == 1, "the authority has no name");
    STACK_OF(X509_NAME) *names = sk_X509_NAME_new_null();
    require(sk_X509_NAME_push(names, name) > 0, "the authority is not listed");
    SSL_CTX_set_client_CA_list(context, names);
}

static int ticketOffered;

static enum ssl_select_cert_result_t readTicketOffer(const SSL_CLIENT_HELLO *hello)
{
    const uint8_t *data;
    size_t length;
    ticketOffered = SSL_early_callback_ctx_extension_get(hello, TLSEXT_TYPE_session_ticket, &data, &length);
    return ssl_select_cert_success;
}

static unsigned short listenOn(struct server *state)
{
    state->listener = socket(AF_INET, SOCK_STREAM, 0);
    require(state->listener >= 0, "the listener does not open");
    struct sockaddr_in address;
    memset(&address, 0, sizeof address);
    address.sin_len = sizeof address;
    address.sin_family = AF_INET;
    address.sin_addr.s_addr = htonl(INADDR_LOOPBACK);
    require(bind(state->listener, (struct sockaddr *)&address, sizeof address) == 0, "the listener does not bind");
    require(listen(state->listener, state->connections) == 0, "the listener does not listen");
    socklen_t length = sizeof address;
    require(getsockname(state->listener, (struct sockaddr *)&address, &length) == 0, "the listener has no port");
    return ntohs(address.sin_port);
}

static void *serve(void *argument)
{
    struct server *state = argument;
    for (int connection = 0; connection < state->connections; connection++) {
        int descriptor = accept(state->listener, NULL, NULL);
        require(descriptor >= 0, "the server does not accept");
        SSL *ssl = SSL_new(state->context);
        SSL_set_fd(ssl, descriptor);
        if (SSL_accept(ssl) == 1) {
            char buffer[16];
            int count = SSL_read(ssl, buffer, sizeof buffer);
            if (count > 0 && state->names) {
                char answer[32];
                const STACK_OF(CRYPTO_BUFFER) *chain = SSL_get0_peer_certificates(ssl);
                snprintf(answer, sizeof answer, "chain of %zu", chain ? sk_CRYPTO_BUFFER_num(chain) : 0);
                SSL_write(ssl, answer, (int)strlen(answer));
            }
            else if (count > 0)
                SSL_write(ssl, "pong", 4);
        }
        ERR_clear_error();
        SSL_free(ssl);
        close(descriptor);
    }
    return NULL;
}

static int connectTo(unsigned short port)
{
    int descriptor = socket(AF_INET, SOCK_STREAM, 0);
    require(descriptor >= 0, "the client socket does not open");
    struct sockaddr_in address;
    memset(&address, 0, sizeof address);
    address.sin_len = sizeof address;
    address.sin_family = AF_INET;
    address.sin_port = htons(port);
    address.sin_addr.s_addr = htonl(INADDR_LOOPBACK);
    require(connect(descriptor, (struct sockaddr *)&address, sizeof address) == 0, "the client does not connect");
    return descriptor;
}

#if defined(REVENANT_FIXTURE_IO_FUNCS)
static unsigned reads;
static unsigned writes;

static OSStatus readDescriptor(SSLConnectionRef connection, void *data, size_t *length)
{
    reads++;
    ssize_t count = read((int)(intptr_t)connection, data, *length);
    *length = count > 0 ? (size_t)count : 0;
    return count > 0 ? noErr : count == 0 ? errSSLClosedGraceful : errSSLClosedAbort;
}

static OSStatus writeDescriptor(SSLConnectionRef connection, const void *data, size_t *length)
{
    writes++;
    size_t sent = 0;
    while (sent < *length) {
        ssize_t count = write((int)(intptr_t)connection, (const char *)data + sent, *length - sent);
        if (count <= 0) {
            *length = sent;
            return errSSLClosedAbort;
        }
        sent += (size_t)count;
    }
    *length = sent;
    return noErr;
}
#endif

static SSLContextRef newClient(int descriptor, Boolean breaksOnServerAuth)
{
    SSLContextRef context = SSLCreateContext(NULL, kSSLClientSide, kSSLStreamType);
    require(context != NULL, "SSLCreateContext returned NULL");
#if defined(REVENANT_FIXTURE_IO_FUNCS)
    check(SSLSetIOFuncs(context, readDescriptor, writeDescriptor), "SSLSetIOFuncs");
#endif
    check(SSLSetConnection(context, (SSLConnectionRef)(intptr_t)descriptor), "SSLSetConnection");
    check(SSLSetPeerDomainName(context, "localhost", 9), "SSLSetPeerDomainName");
    if (breaksOnServerAuth)
        check(SSLSetSessionOption(context, kSSLSessionOptionBreakOnServerAuth, true), "SSLSetSessionOption");
    return context;
}

static OSStatus drive(SSLContextRef context)
{
    OSStatus status;
    do {
        status = SSLHandshake(context);
    } while (status == errSSLWouldBlock);
    return status;
}

static int evaluate(SecTrustRef trust, CFArrayRef anchors)
{
    SecPolicyRef policy = SecPolicyCreateBasicX509();
    check(SecTrustSetPolicies(trust, policy), "SecTrustSetPolicies");
    CFRelease(policy);
    if (anchors) {
        check(SecTrustSetAnchorCertificates(trust, anchors), "SecTrustSetAnchorCertificates");
        check(SecTrustSetAnchorCertificatesOnly(trust, true), "SecTrustSetAnchorCertificatesOnly");
    }
    SecTrustResultType result = kSecTrustResultInvalid;
    check(SecTrustEvaluate(trust, &result), "SecTrustEvaluate");
    return result == kSecTrustResultProceed || result == kSecTrustResultUnspecified;
}

static void printSession(const char *when, SSLContextRef context)
{
    SSLSessionState value = (SSLSessionState)99;
    OSStatus status = SSLGetSessionState(context, &value);
    printf("state %s %d %d\n", when, (int)status, (int)value);
}

static void printProtocols(const char *when, SSLContextRef context)
{
    CFArrayRef protocols = NULL;
    OSStatus status = SSLCopyALPNProtocols(context, &protocols);
    printf("protocols %s %d", when, (int)status);
    for (CFIndex index = 0; protocols && index < CFArrayGetCount(protocols); index++) {
        char name[64] = "";
        CFStringGetCString(CFArrayGetValueAtIndex(protocols, index), name, sizeof name, kCFStringEncodingUTF8);
        printf(" %s", name);
    }
    printf("%s\n", protocols ? "" : " none");
    if (protocols)
        CFRelease(protocols);
}

static void offerProtocols(SSLContextRef context)
{
    CFArrayRef names = CFArrayCreate(NULL, (const void **)(const CFStringRef[]){CFSTR("h2"), CFSTR("http/1.1")}, 2, &kCFTypeArrayCallBacks);
    check(SSLSetALPNProtocols(context, names), "SSLSetALPNProtocols");
    CFRelease(names);
}

static void answersOfAClient(void)
{
    SSLContextRef context = SSLCreateContext(NULL, kSSLClientSide, kSSLStreamType);
    printSession("fresh", context);
    size_t size = 12345;
    OSStatus status = SSLGetBufferedReadSize(context, &size);
    printf("fresh buffered read size %d %zu\n", (int)status, size);
    const void *peer = "unset";
    size_t length = 12345;
    status = SSLGetPeerID(context, &peer, &length);
    printf("unset peer id %d %s %zu\n", (int)status, peer ? "set" : "null", length);
    char identifier[] = "abc";
    printf("empty peer id %d\n", (int)SSLSetPeerID(context, NULL, 0));
    status = SSLSetPeerID(context, identifier, 3);
    identifier[0] = 'x';
    check(SSLGetPeerID(context, &peer, &length), "SSLGetPeerID");
    printf("peer id %d %.*s\n", (int)status, (int)length, (const char *)peer);
    size = 12345;
    status = SSLCopyRequestedPeerNameLength(context, &size);
    printf("requested peer name length %d %zu\n", (int)status, size);
    char name[8];
    size = sizeof name;
    status = SSLCopyRequestedPeerName(context, name, &size);
    printf("requested peer name %d %zu\n", (int)status, size);
    printProtocols("unset", context);
    offerProtocols(context);
    printProtocols("offered", context);
    SSLContextRef named = SSLCreateContext(NULL, kSSLClientSide, kSSLStreamType);
    printf("server settings %d %d %d\n", (int)SSLSetClientSideAuthenticate(context, kTryAuthenticate), (int)SSLAddDistinguishedName(named, "\x30\x00", 2),
           (int)SSLSetOCSPResponse(context, CFDataCreate(NULL, (const UInt8 *)"x", 1)));
    size = 12345;
    printf("datagram settings %d %d %d %d\n", (int)SSLSetDatagramHelloCookie(context, "x", 1), (int)SSLSetMaxDatagramRecordSize(context, 1000),
           (int)SSLGetMaxDatagramRecordSize(context, &size), (int)SSLGetDatagramWriteSize(context, &size));
    SSLSessionOption options[] = {kSSLSessionOptionBreakOnClientAuth, kSSLSessionOptionBreakOnClientHello};
    for (size_t index = 0; index < sizeof options / sizeof *options; index++) {
        Boolean before = 9, after = 9;
        OSStatus first = SSLGetSessionOption(context, options[index], &before);
        OSStatus second = SSLSetSessionOption(context, options[index], true);
        OSStatus third = SSLGetSessionOption(context, options[index], &after);
        printf("server option %d %d %d %d %d\n", (int)first, before, (int)second, (int)third, after);
    }
    printf("close before the handshake %d\n", (int)SSLClose(context));
    printSession("closed unused", context);
    SSLDisposeContext(context);
}

static void printCiphers(const char *when, SSLContextRef context)
{
    size_t count = 0, length = 256;
    SSLCipherSuite suites[256];
    OSStatus counted = SSLGetNumberEnabledCiphers(context, &count);
    OSStatus listed = SSLGetEnabledCiphers(context, suites, &length);
    printf("ciphers %s %d %d %s", when, (int)counted, (int)listed, count == length ? "same" : "different");
    for (size_t index = 0; index < length && length < 8; index++)
        printf(" %04x", suites[index]);
    printf("\n");
}

static int enables(SSLContextRef context, SSLCipherSuite wanted)
{
    size_t length = 256;
    SSLCipherSuite suites[256];
    check(SSLGetEnabledCiphers(context, suites, &length), "SSLGetEnabledCiphers");
    for (size_t index = 0; index < length; index++)
        if (suites[index] == wanted)
            return 1;
    return 0;
}

static void answersOnCiphers(void)
{
    SSLContextRef context = SSLCreateContext(NULL, kSSLClientSide, kSSLStreamType);
    size_t count = 0, length = 256;
    SSLCipherSuite suites[256];
    OSStatus counted = SSLGetNumberSupportedCiphers(context, &count);
    OSStatus listed = SSLGetSupportedCiphers(context, suites, &length);
    printf("supported ciphers %d %d %s\n", (int)counted, (int)listed, count == length && count > 10 ? "same" : "different");
    length = 1;
    printf("supported ciphers in no room %d\n", (int)SSLGetSupportedCiphers(context, suites, &length));
    length = 1;
    printf("enabled ciphers in no room %d\n", (int)SSLGetEnabledCiphers(context, suites, &length));
    printCiphers("at first", context);
    SSLCipherSuite chosen[] = {TLS_ECDHE_RSA_WITH_AES_128_GCM_SHA256, 0xfafa, TLS_RSA_WITH_AES_128_CBC_SHA};
    printf("choose ciphers %d\n", (int)SSLSetEnabledCiphers(context, chosen, 3));
    printCiphers("chosen", context);
    printf("choose unknown ciphers %d\n", (int)SSLSetEnabledCiphers(context, chosen + 1, 1));
    printCiphers("after unknown", context);
    CFStringRef configurations[] = {kSSLSessionConfig_default, kSSLSessionConfig_ATSv1, kSSLSessionConfig_ATSv1_noPFS,
                                    kSSLSessionConfig_standard, kSSLSessionConfig_legacy, CFSTR("unknown")};
    for (size_t index = 0; index < sizeof configurations / sizeof *configurations; index++) {
        OSStatus status = SSLSetSessionConfig(context, configurations[index]);
        printf("configuration %zu %d ecdhe %d rsa %d 3des %d\n", index, (int)status, enables(context, TLS_ECDHE_RSA_WITH_AES_128_GCM_SHA256),
               enables(context, TLS_RSA_WITH_AES_128_CBC_SHA), enables(context, TLS_RSA_WITH_3DES_EDE_CBC_SHA));
    }
    printf("session tickets %d\n", (int)SSLSetSessionTicketsEnabled(context, true));
    SSLDisposeContext(context);
}

static void printRequest(const char *when, SSLContextRef context)
{
    CFArrayRef names = NULL;
    SSLClientCertificateState state = (SSLClientCertificateState)9;
    OSStatus copied = SSLCopyDistinguishedNames(context, &names);
    OSStatus status = SSLGetClientCertificateState(context, &state);
    printf("certificate %s %d %d names %d %ld", when, (int)status, (int)state, (int)copied, names ? CFArrayGetCount(names) : -1L);
    if (names) {
        CFDataRef name = CFArrayGetValueAtIndex(names, 0);
        printf(" %ld %.5s", CFDataGetLength(name), CFDataGetBytePtr(name) + CFDataGetLength(name) - 5);
        CFRelease(names);
    }
    printf("\n");
}

static void talk(SSLContextRef context)
{
    size_t count = 0;
    char buffer[32];
    check(SSLWrite(context, "ping", 4, &count), "SSLWrite");
    check(SSLRead(context, buffer, sizeof buffer, &count), "SSLRead");
    printf("the server sees a %.*s, ticket offered %d\n", (int)count, buffer, ticketOffered);
}

static OSStatus pastServerAuth(const char *when, SSLContextRef context)
{
    OSStatus status;
    printf("%s", when);
    do {
        status = drive(context);
        printf(" %d", (int)status);
    } while (status == errSSLServerAuthCompleted);
    printf("\n");
    return status;
}

static SecCertificateRef anotherCertificate(SecIdentityRef identity)
{
    SecCertificateRef certificate = NULL;
    check(SecIdentityCopyCertificate(identity, &certificate), "SecIdentityCopyCertificate");
    CFMutableDataRef data = CFDataCreateMutableCopy(NULL, 0, SecCertificateCopyData(certificate));
    CFDataGetMutableBytePtr(data)[CFDataGetLength(data) - 1] ^= 1;
    SecCertificateRef other = SecCertificateCreateWithData(NULL, data);
    require(other != NULL, "the second certificate is unreadable");
    return other;
}

static void answersToARequest(const char *path, SecIdentityRef identity)
{
    struct server state = {serverContext(path), -1, CLIENT_AUTH_CONNECTIONS, 1};
    askForCertificate(state.context);
    SSL_CTX_set_select_certificate_cb(state.context, readTicketOffer);
    unsigned short port = listenOn(&state);
    pthread_t thread;
    require(pthread_create(&thread, NULL, serve, &state) == 0, "the server thread does not start");
    CFArrayRef credentials = CFArrayCreate(NULL, (const void **)&identity, 1, &kCFTypeArrayCallBacks);
    CFArrayRef nothing = CFArrayCreate(NULL, NULL, 0, &kCFTypeArrayCallBacks);
    CFTypeRef text = CFSTR("text");
    CFArrayRef wrong = CFArrayCreate(NULL, &text, 1, &kCFTypeArrayCallBacks);
    CFArrayRef mixed = CFArrayCreate(NULL, (const void *[]){identity, text}, 2, &kCFTypeArrayCallBacks);
    CFArrayRef chain = CFArrayCreate(NULL, (const void *[]){identity, anotherCertificate(identity)}, 2, &kCFTypeArrayCallBacks);

    int descriptor = connectTo(port);
    SSLContextRef context = newClient(descriptor, true);
    check(SSLSetSessionOption(context, kSSLSessionOptionBreakOnCertRequested, true), "SSLSetSessionOption");
    printRequest("before", context);
    printf("set certificate %d %d %d %d\n", (int)SSLSetCertificate(context, NULL), (int)SSLSetCertificate(context, nothing),
           (int)SSLSetCertificate(context, wrong), (int)SSLSetCertificate(context, mixed));
    printf("set encryption certificate %d\n", (int)SSLSetEncryptionCertificate(context, credentials));
    pastServerAuth("pauses", context);
    printRequest("asked", context);
    printf("set while paused %d %d %d", (int)SSLSetSessionOption(context, kSSLSessionOptionBreakOnServerAuth, true),
           (int)SSLSetEnabledCiphers(context, (const SSLCipherSuite[]){TLS_ECDHE_RSA_WITH_AES_128_GCM_SHA256}, 1),
           (int)SSLSetEncryptionCertificate(context, credentials));
    printf(" certificate %d\n", (int)SSLSetCertificate(context, credentials));
    printRequest("set", context);
    pastServerAuth("handshake with a certificate", context);
    printRequest("given", context);
    talk(context);
    SSLClose(context);
    SSLDisposeContext(context);
    close(descriptor);

    descriptor = connectTo(port);
    context = newClient(descriptor, true);
    check(SSLSetCertificate(context, chain), "SSLSetCertificate");
    check(SSLSetSessionTicketsEnabled(context, true), "SSLSetSessionTicketsEnabled");
    pastServerAuth("handshake with a certificate set before", context);
    talk(context);
    SSLClose(context);
    SSLDisposeContext(context);
    close(descriptor);

    descriptor = connectTo(port);
    context = newClient(descriptor, true);
    pastServerAuth("handshake without a certificate", context);
    printRequest("not given", context);
    talk(context);
    printf("error set %d %d", (int)SSLSetError(context, noErr), (int)SSLSetError(context, errSSLXCertChainInvalid));
    size_t count = 0;
    printf(" write %d\n", (int)SSLWrite(context, "ping", 4, &count));
    printSession("in error", context);
    SSLDisposeContext(context);
    close(descriptor);
    pthread_join(thread, NULL);
}

int main(int argc, char **argv)
{
    require(argc == 2, "usage: securetransport IDENTITY.p12");
    setvbuf(stdout, NULL, _IOLBF, 0);

    struct server state;
    state.context = serverContext(argv[1]);
    state.connections = CONNECTIONS;
    state.names = 0;
    unsigned short port = listenOn(&state);
    pthread_t thread;
    require(pthread_create(&thread, NULL, serve, &state) == 0, "the server thread does not start");

    CFDataRef data = readFile(argv[1]);
    CFDictionaryRef importOptions = CFDictionaryCreate(NULL, (const void *[]){kSecImportExportPassphrase, kSecImportToMemoryOnly}, (const void *[]){CFSTR("revenant"), kCFBooleanTrue}, 2, &kCFTypeDictionaryKeyCallBacks, &kCFTypeDictionaryValueCallBacks);
    CFArrayRef items = NULL;
    check(SecPKCS12Import(data, importOptions, &items), "SecPKCS12Import");
    SecIdentityRef identity = (SecIdentityRef)CFDictionaryGetValue((CFDictionaryRef)CFArrayGetValueAtIndex(items, 0), kSecImportItemIdentity);
    SecCertificateRef leaf = NULL;
    check(SecIdentityCopyCertificate(identity, &leaf), "SecIdentityCopyCertificate");
    CFArrayRef anchors = CFArrayCreate(NULL, (const void **)&leaf, 1, &kCFTypeArrayCallBacks);

    int descriptor = connectTo(port);
    SSLContextRef strict = newClient(descriptor, false);
    printf("strict untrusted handshake status %d\n", (int)drive(strict));
    printSession("refused", strict);
    SSLClose(strict);
    SSLDisposeContext(strict);
    close(descriptor);

    descriptor = connectTo(port);
    SSLContextRef client = newClient(descriptor, true);
    offerProtocols(client);
    OSStatus status = drive(client);
    printf("break on server auth status %d\n", (int)status);
    printSession("paused", client);
#if defined(REVENANT_FIXTURE_VENEER)
    size_t refused = 0;
    printf("write before server auth accepted status %d\n", (int)SSLWrite(client, "ping", 4, &refused));
#endif
    SecTrustRef trust = NULL;
    check(SSLCopyPeerTrust(client, &trust), "SSLCopyPeerTrust");
    printf("anchored trust evaluation %s\n", evaluate(trust, anchors) ? "trusted" : "not trusted");
    CFRelease(trust);
    status = drive(client);
    printf("second handshake status %d\n", (int)status);
    printSession("connected", client);
    printProtocols("negotiated", client);
    SSLProtocol protocol = kSSLProtocolUnknown;
    check(SSLGetNegotiatedProtocolVersion(client, &protocol), "SSLGetNegotiatedProtocolVersion");
    printf("negotiated protocol %d\n", (int)protocol);
    SSLCipherSuite suite = 0;
    check(SSLGetNegotiatedCipher(client, &suite), "SSLGetNegotiatedCipher");
    printf("negotiated cipher 0x%04x\n", (unsigned)suite);
    size_t written = 0;
    check(SSLWrite(client, "ping", 4, &written), "SSLWrite");
    char buffer[16];
    size_t received = 0;
    check(SSLRead(client, buffer, sizeof buffer, &received), "SSLRead");
    printf("client received %.*s\n", (int)received, buffer);
    size_t buffered = 12345;
    check(SSLGetBufferedReadSize(client, &buffered), "SSLGetBufferedReadSize");
    printf("buffered read size %zu\n", buffered);
    status = SSLRead(client, buffer, sizeof buffer, &received);
    printf("read after the server left %d\n", (int)status);
    printSession("left", client);
    SSLClose(client);
    printSession("closed", client);
    SSLDisposeContext(client);
    close(descriptor);

    descriptor = connectTo(port);
    SSLContextRef rejecting = newClient(descriptor, true);
    printf("rejecting break on server auth status %d\n", (int)drive(rejecting));
    SecTrustRef untrusted = NULL;
    check(SSLCopyPeerTrust(rejecting, &untrusted), "SSLCopyPeerTrust");
    printf("rejected untrusted evaluation %s\n", evaluate(untrusted, NULL) ? "trusted" : "not trusted");
    CFRelease(untrusted);
    SSLClose(rejecting);
    SSLDisposeContext(rejecting);
    close(descriptor);

    answersOfAClient();
    answersOnCiphers();
    answersToARequest(argv[1], identity);
    SSLContextRef probe = SSLCreateContext(NULL, kSSLClientSide, kSSLStreamType);
    printf("client option status %d\n", (int)SSLSetSessionOption(probe, kSSLSessionOptionBreakOnClientAuth, true));
    SSLDisposeContext(probe);
    SSLContextRef server = SSLCreateContext(NULL, kSSLServerSide, kSSLStreamType);
    printf("server context %s\n", server ? "created" : "refused");
    if (server)
        SSLDisposeContext(server);
#if defined(REVENANT_FIXTURE_IO_FUNCS)
    printf("io callbacks read %u write %u\n", reads, writes);
#endif

    pthread_join(thread, NULL);
    return 0;
}
