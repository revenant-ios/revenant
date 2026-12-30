#import <Foundation/Foundation.h>
#import <Security/SecCertificate.h>
#import <Security/SecIdentity.h>
#import <Security/SecProtocolTypes.h>
#import <Security/SecureTransport.h>
#import <Security/SecTrust.h>
#import <dispatch/dispatch.h>
#import <dlfcn.h>
#import <stdio.h>
#import <string.h>
#import "../../TLS/RevenantSecProtocolOptions.h"
#import "../../TLS/RevenantTLS/RevenantTLSEngine.h"

#if !defined(REVENANT_SECURITY_LIBRARY)
#define REVENANT_SECURITY_LIBRARY "/System/Library/Frameworks/Security.framework/Security"
#endif

#if !defined(REVENANT_SYSTEM_PROBE)
#define REVENANT_SYSTEM_PROBE "SecTrustGetTrustResult"
#endif

@interface RevenantSSLContext : NSObject {
@public
    RevenantSecProtocolOptions *options;
    SSLConnectionRef connection;
    SSLReadFunc readFunc;
    SSLWriteFunc writeFunc;
    NSString *peerDomainName;
    RevenantTLSEngine *engine;
    NSData *peerIdentifier;
    SSLSessionState ending;
    Boolean breaksOnClientAuth;
    Boolean breaksOnClientHello;
}
@end

@implementation RevenantSSLContext

- (void)dealloc
{
    if (engine)
        RevenantTLSEngineFree(engine);
}

@end

static RevenantSSLContext *RevenantSSLOf(SSLContextRef context)
{
    return (__bridge RevenantSSLContext *)(void *)context;
}

static void *RevenantSecurityLibrary(void)
{
    static void *library;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        library = dlopen(REVENANT_SECURITY_LIBRARY, RTLD_LAZY);
    });
    return library;
}

static void *RevenantSystemSymbol(const char *name)
{
    void *library = RevenantSecurityLibrary();
    return library ? dlsym(library, name) : NULL;
}

static BOOL RevenantSystemTransportIsAdequate(void)
{
    static BOOL adequate;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        adequate = RevenantSystemSymbol(REVENANT_SYSTEM_PROBE) != NULL;
    });
    return adequate;
}

static CFMutableSetRef RevenantVeneerContexts(void)
{
    static CFMutableSetRef contexts;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        contexts = CFSetCreateMutable(NULL, 0, NULL);
    });
    return contexts;
}

static void RevenantRememberContext(SSLContextRef context)
{
    @synchronized (RevenantSSLContext.class) {
        CFSetAddValue(RevenantVeneerContexts(), context);
    }
}

static void RevenantForgetContext(SSLContextRef context)
{
    @synchronized (RevenantSSLContext.class) {
        CFSetRemoveValue(RevenantVeneerContexts(), context);
    }
}

static BOOL RevenantOwnsContext(SSLContextRef context)
{
    if (!context || RevenantSystemTransportIsAdequate())
        return NO;
    @synchronized (RevenantSSLContext.class) {
        return CFSetContainsValue(RevenantVeneerContexts(), context);
    }
}

#define RevenantDefer(Name, Unavailable, ...) \
    do { \
        __typeof__(&Name) function = (__typeof__(&Name))RevenantSystemSymbol(#Name); \
        return function ? function(__VA_ARGS__) : (Unavailable); \
    } while (0)

const CFStringRef kSSLSessionConfig_default = CFSTR("default");
const CFStringRef kSSLSessionConfig_ATSv1 = CFSTR("ATSv1");
const CFStringRef kSSLSessionConfig_ATSv1_noPFS = CFSTR("ATSv1_noPFS");
const CFStringRef kSSLSessionConfig_standard = CFSTR("standard");
const CFStringRef kSSLSessionConfig_RC4_fallback = CFSTR("RC4_fallback");
const CFStringRef kSSLSessionConfig_TLSv1_fallback = CFSTR("TLSv1_fallback");
const CFStringRef kSSLSessionConfig_TLSv1_RC4_fallback = CFSTR("TLSv1_RC4_fallback");
const CFStringRef kSSLSessionConfig_legacy = CFSTR("legacy");
const CFStringRef kSSLSessionConfig_legacy_DHE = CFSTR("legacy_DHE");
const CFStringRef kSSLSessionConfig_anonymous = CFSTR("anonymous");
const CFStringRef kSSLSessionConfig_3DES_fallback = CFSTR("3DES_fallback");
const CFStringRef kSSLSessionConfig_TLSv1_3DES_fallback = CFSTR("TLSv1_3DES_fallback");

static const uint16_t kRevenantForwardSecretSuites[] = {0xC02C, 0xC02B, 0xC024, 0xC023, 0xC00A, 0xC009, 0xC030, 0xC02F, 0xC028, 0xC027, 0xC014, 0xC013};
static const uint16_t kRevenantStaticKeySuites[] = {0x009D, 0x009C, 0x003D, 0x003C, 0x0035, 0x002F};
static const uint16_t kRevenantTripleDESSuites[] = {0xC008, 0xC012, 0x000A};
static const uint16_t kRevenantFiniteFieldSuites[] = {0x009F, 0x009E, 0x006B, 0x0067, 0x0039, 0x0033, 0x0016};
static const uint16_t kRevenantAnonymousSuites[] = {0xC019, 0xC018, 0x006D, 0x003A, 0x006C, 0x0034};

#define RevenantSuites(Table) RevenantSuiteNumbers(Table, sizeof Table / sizeof Table[0])

static NSArray<NSNumber *> *RevenantSuiteNumbers(const uint16_t *suites, size_t count)
{
    NSMutableArray<NSNumber *> *numbers = [NSMutableArray arrayWithCapacity:count];
    for (size_t index = 0; index < count; index++)
        [numbers addObject:@(suites[index])];
    return numbers;
}

static NSDictionary<NSString *, NSArray<NSNumber *> *> *RevenantConfigurations(void)
{
    static NSDictionary<NSString *, NSArray<NSNumber *> *> *configurations;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        NSArray<NSNumber *> *forward = RevenantSuites(kRevenantForwardSecretSuites);
        NSArray<NSNumber *> *standard = [forward arrayByAddingObjectsFromArray:RevenantSuites(kRevenantStaticKeySuites)];
        NSArray<NSNumber *> *all = [standard arrayByAddingObjectsFromArray:RevenantSuites(kRevenantTripleDESSuites)];
        NSMutableDictionary<NSString *, NSArray<NSNumber *> *> *lists = [NSMutableDictionary dictionary];
        for (NSString *name in @[@"default", @"RC4_fallback", @"TLSv1_fallback", @"TLSv1_RC4_fallback", @"legacy", @"3DES_fallback", @"TLSv1_3DES_fallback"])
            lists[name] = all;
        lists[@"ATSv1"] = forward;
        lists[@"ATSv1_noPFS"] = standard;
        lists[@"standard"] = standard;
        lists[@"legacy_DHE"] = [all arrayByAddingObjectsFromArray:RevenantSuites(kRevenantFiniteFieldSuites)];
        lists[@"anonymous"] = RevenantSuites(kRevenantAnonymousSuites);
        configurations = [lists copy];
    });
    return configurations;
}

static NSArray<NSNumber *> *RevenantSupportedSuites(void)
{
    static NSArray<NSNumber *> *supported;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        uint16_t suites[64];
        supported = RevenantSuiteNumbers(suites, RevenantTLSSupportedSuites(suites, sizeof suites / sizeof suites[0]));
    });
    return supported;
}

static NSArray<NSNumber *> *RevenantSupportedAmong(NSArray<NSNumber *> *listed)
{
    NSArray<NSNumber *> *supported = RevenantSupportedSuites();
    return [listed filteredArrayUsingPredicate:[NSPredicate predicateWithBlock:^BOOL(NSNumber *suite, NSDictionary *bindings) {
        return [supported containsObject:suite];
    }]];
}

static NSArray<NSNumber *> *RevenantEnabledSuites(RevenantSSLContext *context)
{
    if (context->options.ciphersuites.count > 0)
        return context->options.ciphersuites;
    uint16_t suites[64];
    return RevenantSuiteNumbers(suites, RevenantTLSDefaultSuites(suites, sizeof suites / sizeof suites[0]));
}

static OSStatus RevenantCopySuiteList(NSArray<NSNumber *> *suites, SSLCipherSuite *ciphers, size_t *count)
{
    if (!ciphers || !count)
        return errSecParam;
    if (*count < suites.count)
        return errSSLBufferOverflow;
    *count = suites.count;
    for (NSUInteger index = 0; index < suites.count; index++)
        ciphers[index] = suites[index].unsignedShortValue;
    return noErr;
}

static OSStatus RevenantCheckCertificates(CFArrayRef certificates)
{
    CFIndex count = CFArrayGetCount(certificates);
    if (count == 0)
        return errSSLBadCert;
    for (CFIndex index = 0; index < count; index++) {
        CFTypeRef value = CFArrayGetValueAtIndex(certificates, index);
        if (CFGetTypeID(value) != (index == 0 ? SecIdentityGetTypeID() : SecCertificateGetTypeID()))
            return errSecParam;
    }
    return noErr;
}

static BOOL RevenantWireVersion(SSLProtocol protocol, uint16_t *version)
{
    switch (protocol) {
    case kSSLProtocol3:
        *version = 0x0300;
        return YES;
    case kTLSProtocol1:
        *version = 0x0301;
        return YES;
    case kTLSProtocol11:
        *version = 0x0302;
        return YES;
    case kTLSProtocol12:
        *version = 0x0303;
        return YES;
    case kTLSProtocol13:
        *version = 0x0304;
        return YES;
    default:
        return NO;
    }
}

static SSLProtocol RevenantProtocolOfWireVersion(uint16_t version)
{
    switch (version) {
    case 0x0300:
        return kSSLProtocol3;
    case 0x0301:
        return kTLSProtocol1;
    case 0x0302:
        return kTLSProtocol11;
    case 0x0303:
        return kTLSProtocol12;
    case 0x0304:
        return kTLSProtocol13;
    default:
        return kSSLProtocolUnknown;
    }
}

SSLContextRef SSLCreateContext(CFAllocatorRef alloc, SSLProtocolSide protocolSide, SSLConnectionType connectionType)
{
    if (RevenantSystemTransportIsAdequate() || protocolSide != kSSLClientSide || connectionType != kSSLStreamType)
        RevenantDefer(SSLCreateContext, NULL, alloc, protocolSide, connectionType);
    RevenantSSLContext *context = [[RevenantSSLContext alloc] init];
    context->options = [[RevenantSecProtocolOptions alloc] init];
    SSLContextRef reference = (SSLContextRef)(__bridge_retained void *)context;
    RevenantRememberContext(reference);
    return reference;
}

OSStatus SSLDisposeContext(SSLContextRef context)
{
    if (!RevenantOwnsContext(context))
        RevenantDefer(SSLDisposeContext, errSecParam, context);
    RevenantForgetContext(context);
    RevenantSSLContext *value = (__bridge_transfer RevenantSSLContext *)(void *)context;
    return value ? noErr : errSecParam;
}

OSStatus SSLSetConnection(SSLContextRef context, SSLConnectionRef connection)
{
    if (!RevenantOwnsContext(context))
        RevenantDefer(SSLSetConnection, errSecParam, context, connection);
    RevenantSSLContext *value = RevenantSSLOf(context);
    if (value->engine)
        return errSecBadReq;
    value->connection = connection;
    return noErr;
}

OSStatus SSLGetConnection(SSLContextRef context, SSLConnectionRef *connection)
{
    if (!RevenantOwnsContext(context))
        RevenantDefer(SSLGetConnection, errSecParam, context, connection);
    RevenantSSLContext *value = RevenantSSLOf(context);
    if (!connection)
        return errSecParam;
    *connection = value->connection;
    return noErr;
}

OSStatus SSLSetIOFuncs(SSLContextRef context, SSLReadFunc readFunc, SSLWriteFunc writeFunc)
{
    if (!RevenantOwnsContext(context))
        RevenantDefer(SSLSetIOFuncs, errSecParam, context, readFunc, writeFunc);
    RevenantSSLContext *value = RevenantSSLOf(context);
    if (!readFunc || !writeFunc)
        return errSecParam;
    if (value->engine)
        return errSecBadReq;
    value->readFunc = readFunc;
    value->writeFunc = writeFunc;
    return noErr;
}

OSStatus SSLSetPeerDomainName(SSLContextRef context, const char *peerName, size_t peerNameLen)
{
    if (!RevenantOwnsContext(context))
        RevenantDefer(SSLSetPeerDomainName, errSecParam, context, peerName, peerNameLen);
    RevenantSSLContext *value = RevenantSSLOf(context);
    if (!peerName && peerNameLen)
        return errSecParam;
    if (value->engine)
        return errSecBadReq;
    NSString *name = peerNameLen ? [[NSString alloc] initWithBytes:peerName length:peerNameLen encoding:NSUTF8StringEncoding] : nil;
    if (peerNameLen && !name)
        return errSecParam;
    value->peerDomainName = name;
    value->options.serverName = name;
    return noErr;
}

OSStatus SSLGetPeerDomainNameLength(SSLContextRef context, size_t *peerNameLen)
{
    if (!RevenantOwnsContext(context))
        RevenantDefer(SSLGetPeerDomainNameLength, errSecParam, context, peerNameLen);
    RevenantSSLContext *value = RevenantSSLOf(context);
    if (!peerNameLen)
        return errSecParam;
    *peerNameLen = [value->peerDomainName lengthOfBytesUsingEncoding:NSUTF8StringEncoding];
    return noErr;
}

OSStatus SSLGetPeerDomainName(SSLContextRef context, char *peerName, size_t *peerNameLen)
{
    if (!RevenantOwnsContext(context))
        RevenantDefer(SSLGetPeerDomainName, errSecParam, context, peerName, peerNameLen);
    RevenantSSLContext *value = RevenantSSLOf(context);
    if (!peerName || !peerNameLen)
        return errSecParam;
    size_t length = [value->peerDomainName lengthOfBytesUsingEncoding:NSUTF8StringEncoding];
    if (*peerNameLen < length)
        return errSecBufferTooSmall;
    memcpy(peerName, value->peerDomainName.UTF8String, length);
    *peerNameLen = length;
    return noErr;
}

OSStatus SSLSetProtocolVersionMin(SSLContextRef context, SSLProtocol minVersion)
{
    if (!RevenantOwnsContext(context))
        RevenantDefer(SSLSetProtocolVersionMin, errSecParam, context, minVersion);
    RevenantSSLContext *value = RevenantSSLOf(context);
    uint16_t version = 0;
    if (!RevenantWireVersion(minVersion, &version))
        return errSecParam;
    if (value->engine)
        return errSecBadReq;
    value->options.minTLSVersion = version;
    return noErr;
}

OSStatus SSLSetProtocolVersionMax(SSLContextRef context, SSLProtocol maxVersion)
{
    if (!RevenantOwnsContext(context))
        RevenantDefer(SSLSetProtocolVersionMax, errSecParam, context, maxVersion);
    RevenantSSLContext *value = RevenantSSLOf(context);
    uint16_t version = 0;
    if (!RevenantWireVersion(maxVersion, &version))
        return errSecParam;
    if (value->engine)
        return errSecBadReq;
    value->options.maxTLSVersion = version;
    return noErr;
}

OSStatus SSLSetEnabledCiphers(SSLContextRef context, const SSLCipherSuite *ciphers, size_t numCiphers)
{
    if (!RevenantOwnsContext(context))
        RevenantDefer(SSLSetEnabledCiphers, errSecParam, context, ciphers, numCiphers);
    RevenantSSLContext *value = RevenantSSLOf(context);
    if (!ciphers && numCiphers)
        return errSecParam;
    if (value->engine)
        return errSecBadReq;
    NSMutableArray<NSNumber *> *listed = [NSMutableArray arrayWithCapacity:numCiphers];
    for (size_t index = 0; index < numCiphers; index++)
        [listed addObject:@(ciphers[index])];
    NSArray<NSNumber *> *suites = RevenantSupportedAmong(listed);
    if (suites.count == 0)
        return errSecParam;
    value->options.ciphersuites = [suites mutableCopy];
    return noErr;
}

OSStatus SSLSetSessionOption(SSLContextRef context, SSLSessionOption option, Boolean value)
{
    if (!RevenantOwnsContext(context))
        RevenantDefer(SSLSetSessionOption, errSecParam, context, option, value);
    RevenantSSLContext *target = RevenantSSLOf(context);
    if (target->engine)
        return errSecBadReq;
    switch ((int)option) {
    case kSSLSessionOptionBreakOnServerAuth:
        target->options.breaksOnServerAuth = value;
        return noErr;
    case kSSLSessionOptionBreakOnCertRequested:
        target->options.breaksOnCertificateRequest = value;
        return noErr;
    case kSSLSessionOptionBreakOnClientAuth:
        target->breaksOnClientAuth = value;
        return noErr;
    case kSSLSessionOptionBreakOnClientHello:
        target->breaksOnClientHello = value;
        return noErr;
    default:
        return errSecUnimplemented;
    }
}

OSStatus SSLHandshake(SSLContextRef context)
{
    if (!RevenantOwnsContext(context))
        RevenantDefer(SSLHandshake, errSecParam, context);
    RevenantSSLContext *value = RevenantSSLOf(context);
    if (!value->engine) {
        char reason[512] = "";
        OSStatus status = noErr;
        if (value->readFunc)
            value->engine = RevenantTLSEngineCreateWithCallbacks((__bridge const void *)value->options, value->connection,
                                                                 value->readFunc, value->writeFunc, value->peerDomainName.UTF8String,
                                                                 false, reason, sizeof reason, &status);
        else
            value->engine = RevenantTLSEngineCreate((__bridge const void *)value->options, (int)(intptr_t)value->connection,
                                                    value->peerDomainName.UTF8String, false, reason, sizeof reason, &status);
        if (!value->engine) {
            fprintf(stderr, "SecureTransport: TLS setting refused: %s\n", reason);
            return status == noErr ? errSSLBadConfiguration : status;
        }
    }
    return RevenantTLSEngineHandshake(value->engine);
}

OSStatus SSLRead(SSLContextRef context, void *data, size_t dataLength, size_t *processed)
{
    if (!RevenantOwnsContext(context))
        RevenantDefer(SSLRead, errSecParam, context, data, dataLength, processed);
    RevenantSSLContext *value = RevenantSSLOf(context);
    if (!processed)
        return errSecParam;
    if (value->ending == kSSLAborted)
        return errSSLClosedAbort;
    if (!value->engine || !RevenantTLSEngineIsEstablished(value->engine))
        return errSSLProtocol;
    OSStatus status = RevenantTLSEngineRead(value->engine, data, dataLength, processed);
    if (status == errSSLClosedGraceful)
        value->ending = kSSLClosed;
    else if (status != noErr && status != errSSLWouldBlock)
        value->ending = kSSLAborted;
    return status;
}

OSStatus SSLWrite(SSLContextRef context, const void *data, size_t dataLength, size_t *processed)
{
    if (!RevenantOwnsContext(context))
        RevenantDefer(SSLWrite, errSecParam, context, data, dataLength, processed);
    RevenantSSLContext *value = RevenantSSLOf(context);
    if (!processed)
        return errSecParam;
    if (value->ending == kSSLAborted)
        return errSSLClosedAbort;
    if (!value->engine || !RevenantTLSEngineIsEstablished(value->engine))
        return errSSLProtocol;
    return RevenantTLSEngineWrite(value->engine, data, dataLength, processed);
}

OSStatus SSLClose(SSLContextRef context)
{
    if (!RevenantOwnsContext(context))
        RevenantDefer(SSLClose, errSecParam, context);
    RevenantSSLContext *value = RevenantSSLOf(context);
    if (value->engine)
        RevenantTLSEngineClose(value->engine);
    value->ending = kSSLClosed;
    return noErr;
}

OSStatus SSLGetNegotiatedProtocolVersion(SSLContextRef context, SSLProtocol *protocol)
{
    if (!RevenantOwnsContext(context))
        RevenantDefer(SSLGetNegotiatedProtocolVersion, errSecParam, context, protocol);
    RevenantSSLContext *value = RevenantSSLOf(context);
    if (!protocol)
        return errSecParam;
    uint16_t version = value->engine ? RevenantTLSEngineNegotiatedVersion(value->engine) : 0;
    *protocol = RevenantProtocolOfWireVersion(version);
    return noErr;
}

OSStatus SSLGetNegotiatedCipher(SSLContextRef context, SSLCipherSuite *cipherSuite)
{
    if (!RevenantOwnsContext(context))
        RevenantDefer(SSLGetNegotiatedCipher, errSecParam, context, cipherSuite);
    RevenantSSLContext *value = RevenantSSLOf(context);
    if (!cipherSuite)
        return errSecParam;
    *cipherSuite = value->engine ? RevenantTLSEngineNegotiatedCipherSuite(value->engine) : 0;
    return noErr;
}

OSStatus SSLCopyPeerTrust(SSLContextRef context, SecTrustRef *trust)
{
    if (!RevenantOwnsContext(context))
        RevenantDefer(SSLCopyPeerTrust, errSecParam, context, trust);
    RevenantSSLContext *value = RevenantSSLOf(context);
    if (!trust)
        return errSecParam;
    *trust = value->engine ? (SecTrustRef)RevenantTLSEngineCopyPeerTrust(value->engine) : NULL;
    return noErr;
}

OSStatus SSLGetSessionOption(SSLContextRef context, SSLSessionOption option, Boolean *value)
{
    if (!RevenantOwnsContext(context))
        RevenantDefer(SSLGetSessionOption, errSecUnimplemented, context, option, value);
    RevenantSSLContext *target = RevenantSSLOf(context);
    if (!value)
        return errSecParam;
    switch ((int)option) {
    case kSSLSessionOptionBreakOnServerAuth:
        *value = target->options.breaksOnServerAuth;
        return noErr;
    case kSSLSessionOptionBreakOnCertRequested:
        *value = target->options.breaksOnCertificateRequest;
        return noErr;
    case kSSLSessionOptionBreakOnClientAuth:
        *value = target->breaksOnClientAuth;
        return noErr;
    case kSSLSessionOptionBreakOnClientHello:
        *value = target->breaksOnClientHello;
        return noErr;
    default:
        return errSecUnimplemented;
    }
}

OSStatus SSLGetProtocolVersionMin(SSLContextRef context, SSLProtocol *minVersion)
{
    if (!RevenantOwnsContext(context))
        RevenantDefer(SSLGetProtocolVersionMin, errSecUnimplemented, context, minVersion);
    RevenantSSLContext *value = RevenantSSLOf(context);
    if (!minVersion)
        return errSecParam;
    *minVersion = RevenantProtocolOfWireVersion(value->options.minTLSVersion);
    return noErr;
}

OSStatus SSLGetProtocolVersionMax(SSLContextRef context, SSLProtocol *maxVersion)
{
    if (!RevenantOwnsContext(context))
        RevenantDefer(SSLGetProtocolVersionMax, errSecUnimplemented, context, maxVersion);
    RevenantSSLContext *value = RevenantSSLOf(context);
    if (!maxVersion)
        return errSecParam;
    *maxVersion = RevenantProtocolOfWireVersion(value->options.maxTLSVersion);
    return noErr;
}

OSStatus SSLSetALPNProtocols(SSLContextRef context, CFArrayRef protocols)
{
    if (!RevenantOwnsContext(context))
        RevenantDefer(SSLSetALPNProtocols, errSecUnimplemented, context, protocols);
    RevenantSSLContext *value = RevenantSSLOf(context);
    if (value->engine)
        return errSecBadReq;
    NSMutableArray<NSString *> *names = [NSMutableArray array];
    for (id name in (__bridge NSArray *)protocols) {
        if (![name isKindOfClass:NSString.class])
            return errSecParam;
        NSUInteger length = [name lengthOfBytesUsingEncoding:NSUTF8StringEncoding];
        if (length == 0 || length > UINT8_MAX)
            return errSecParam;
        [names addObject:name];
    }
    value->options.applicationProtocols = names;
    return noErr;
}

OSStatus SSLGetSessionState(SSLContextRef context, SSLSessionState *state)
{
    if (!RevenantOwnsContext(context))
        RevenantDefer(SSLGetSessionState, errSecUnimplemented, context, state);
    RevenantSSLContext *value = RevenantSSLOf(context);
    if (!state)
        return errSecParam;
    if (value->ending != kSSLIdle)
        *state = value->ending;
    else if (!value->engine)
        *state = kSSLIdle;
    else
        *state = RevenantTLSEngineIsEstablished(value->engine) ? kSSLConnected : kSSLHandshake;
    return noErr;
}

OSStatus SSLSetSessionConfig(SSLContextRef context, CFStringRef config)
{
    if (!RevenantOwnsContext(context))
        RevenantDefer(SSLSetSessionConfig, errSecUnimplemented, context, config);
    RevenantSSLContext *value = RevenantSSLOf(context);
    if (!config)
        return errSecParam;
    NSDictionary<NSString *, NSArray<NSNumber *> *> *configurations = RevenantConfigurations();
    NSArray<NSNumber *> *listed = configurations[(__bridge NSString *)config];
    if (!listed)
        return errSecParam;
    NSArray<NSNumber *> *suites = RevenantSupportedAmong(listed);
    if (suites.count == 0)
        return errSSLBadCipherSuite;
    value->options.ciphersuites = [suites mutableCopy];
    return noErr;
}

OSStatus SSLSetCertificate(SSLContextRef context, CFArrayRef certRefs)
{
    if (!RevenantOwnsContext(context))
        RevenantDefer(SSLSetCertificate, errSecUnimplemented, context, certRefs);
    RevenantSSLContext *value = RevenantSSLOf(context);
    if (!certRefs) {
        value->options.localIdentity = nil;
        return noErr;
    }
    OSStatus status = RevenantCheckCertificates(certRefs);
    if (status != noErr)
        return status;
    NSArray *certificates = (__bridge NSArray *)certRefs;
    NSArray *chain = [certificates subarrayWithRange:NSMakeRange(1, certificates.count - 1)];
    value->options.localIdentity = sec_identity_create_with_certificates((__bridge SecIdentityRef)certificates[0], (__bridge CFArrayRef)chain);
    return noErr;
}

OSStatus SSLCopyRequestedPeerNameLength(SSLContextRef ctx, size_t *peerNameLen)
{
    if (!RevenantOwnsContext(ctx))
        RevenantDefer(SSLCopyRequestedPeerNameLength, errSecUnimplemented, ctx, peerNameLen);
    if (!peerNameLen)
        return errSecParam;
    *peerNameLen = 0;
    return noErr;
}

OSStatus SSLCopyRequestedPeerName(SSLContextRef context, char *peerName, size_t *peerNameLen)
{
    if (!RevenantOwnsContext(context))
        RevenantDefer(SSLCopyRequestedPeerName, errSecUnimplemented, context, peerName, peerNameLen);
    if (!peerNameLen)
        return errSecParam;
    *peerNameLen = 0;
    return noErr;
}

OSStatus SSLSetDatagramHelloCookie(SSLContextRef dtlsContext, const void *cookie, size_t cookieLen)
{
    if (!RevenantOwnsContext(dtlsContext))
        RevenantDefer(SSLSetDatagramHelloCookie, errSecUnimplemented, dtlsContext, cookie, cookieLen);
    return errSecParam;
}

OSStatus SSLSetMaxDatagramRecordSize(SSLContextRef dtlsContext, size_t maxSize)
{
    if (!RevenantOwnsContext(dtlsContext))
        RevenantDefer(SSLSetMaxDatagramRecordSize, errSecUnimplemented, dtlsContext, maxSize);
    return errSecParam;
}

OSStatus SSLGetMaxDatagramRecordSize(SSLContextRef dtlsContext, size_t *maxSize)
{
    if (!RevenantOwnsContext(dtlsContext))
        RevenantDefer(SSLGetMaxDatagramRecordSize, errSecUnimplemented, dtlsContext, maxSize);
    return errSecParam;
}

OSStatus SSLGetNumberSupportedCiphers(SSLContextRef context, size_t *numCiphers)
{
    if (!RevenantOwnsContext(context))
        RevenantDefer(SSLGetNumberSupportedCiphers, errSecUnimplemented, context, numCiphers);
    if (!numCiphers)
        return errSecParam;
    *numCiphers = RevenantSupportedSuites().count;
    return noErr;
}

OSStatus SSLGetSupportedCiphers(SSLContextRef context, SSLCipherSuite *ciphers, size_t *numCiphers)
{
    if (!RevenantOwnsContext(context))
        RevenantDefer(SSLGetSupportedCiphers, errSecUnimplemented, context, ciphers, numCiphers);
    return RevenantCopySuiteList(RevenantSupportedSuites(), ciphers, numCiphers);
}

OSStatus SSLGetNumberEnabledCiphers(SSLContextRef context, size_t *numCiphers)
{
    if (!RevenantOwnsContext(context))
        RevenantDefer(SSLGetNumberEnabledCiphers, errSecUnimplemented, context, numCiphers);
    if (!numCiphers)
        return errSecParam;
    *numCiphers = RevenantEnabledSuites(RevenantSSLOf(context)).count;
    return noErr;
}

OSStatus SSLGetEnabledCiphers(SSLContextRef context, SSLCipherSuite *ciphers, size_t *numCiphers)
{
    if (!RevenantOwnsContext(context))
        RevenantDefer(SSLGetEnabledCiphers, errSecUnimplemented, context, ciphers, numCiphers);
    return RevenantCopySuiteList(RevenantEnabledSuites(RevenantSSLOf(context)), ciphers, numCiphers);
}

OSStatus SSLSetSessionTicketsEnabled(SSLContextRef context, Boolean enabled)
{
    if (!RevenantOwnsContext(context))
        RevenantDefer(SSLSetSessionTicketsEnabled, errSecUnimplemented, context, enabled);
    RevenantSSLOf(context)->options.ticketsEnabled = enabled;
    return noErr;
}

OSStatus SSLSetPeerID(SSLContextRef context, const void *peerID, size_t peerIDLen)
{
    if (!RevenantOwnsContext(context))
        RevenantDefer(SSLSetPeerID, errSecUnimplemented, context, peerID, peerIDLen);
    RevenantSSLContext *value = RevenantSSLOf(context);
    if (!peerID || !peerIDLen)
        return errSecParam;
    if (value->engine)
        return errSecBadReq;
    value->peerIdentifier = [[NSData alloc] initWithBytes:peerID length:peerIDLen];
    return noErr;
}

OSStatus SSLGetPeerID(SSLContextRef context, const void **peerID, size_t *peerIDLen)
{
    if (!RevenantOwnsContext(context))
        RevenantDefer(SSLGetPeerID, errSecUnimplemented, context, peerID, peerIDLen);
    RevenantSSLContext *value = RevenantSSLOf(context);
    if (!peerID || !peerIDLen)
        return errSecParam;
    *peerID = value->peerIdentifier.bytes;
    *peerIDLen = value->peerIdentifier.length;
    return noErr;
}

OSStatus SSLCopyALPNProtocols(SSLContextRef context, CFArrayRef *protocols)
{
    if (!RevenantOwnsContext(context))
        RevenantDefer(SSLCopyALPNProtocols, errSecUnimplemented, context, protocols);
    RevenantSSLContext *value = RevenantSSLOf(context);
    if (!protocols)
        return errSecParam;
    size_t length = 0;
    const uint8_t *name = value->engine ? RevenantTLSEngineNegotiatedProtocol(value->engine, &length) : NULL;
    *protocols = NULL;
    if (!name)
        return errSecParam;
    NSString *protocol = [[NSString alloc] initWithBytes:name length:length encoding:NSUTF8StringEncoding];
    if (!protocol)
        return errSecParam;
    *protocols = (__bridge_retained CFArrayRef)@[protocol];
    return noErr;
}

OSStatus SSLSetOCSPResponse(SSLContextRef context, CFDataRef response)
{
    if (!RevenantOwnsContext(context))
        RevenantDefer(SSLSetOCSPResponse, errSecUnimplemented, context, response);
    return response ? noErr : errSecParam;
}

OSStatus SSLSetEncryptionCertificate(SSLContextRef context, CFArrayRef certRefs)
{
    if (!RevenantOwnsContext(context))
        RevenantDefer(SSLSetEncryptionCertificate, errSecUnimplemented, context, certRefs);
    if (RevenantSSLOf(context)->engine)
        return errSecBadReq;
    return certRefs ? RevenantCheckCertificates(certRefs) : noErr;
}

OSStatus SSLSetClientSideAuthenticate(SSLContextRef context, SSLAuthenticate auth)
{
    if (!RevenantOwnsContext(context))
        RevenantDefer(SSLSetClientSideAuthenticate, errSecUnimplemented, context, auth);
    return noErr;
}

OSStatus SSLAddDistinguishedName(SSLContextRef context, const void *derDN, size_t derDNLen)
{
    if (!RevenantOwnsContext(context))
        RevenantDefer(SSLAddDistinguishedName, errSecUnimplemented, context, derDN, derDNLen);
    return derDN && derDNLen ? noErr : errSecParam;
}

OSStatus SSLCopyDistinguishedNames(SSLContextRef context, CFArrayRef *names)
{
    if (!RevenantOwnsContext(context))
        RevenantDefer(SSLCopyDistinguishedNames, errSecUnimplemented, context, names);
    RevenantSSLContext *value = RevenantSSLOf(context);
    if (!names)
        return errSecParam;
    *names = value->engine ? (CFArrayRef)RevenantTLSEngineCopyRequestedAuthorities(value->engine) : NULL;
    return noErr;
}

OSStatus SSLGetClientCertificateState(SSLContextRef context, SSLClientCertificateState *clientState)
{
    if (!RevenantOwnsContext(context))
        RevenantDefer(SSLGetClientCertificateState, errSecUnimplemented, context, clientState);
    RevenantSSLContext *value = RevenantSSLOf(context);
    if (!clientState)
        return errSecParam;
    if (!value->engine || !RevenantTLSEngineCertificateWasRequested(value->engine))
        *clientState = kSSLClientCertNone;
    else
        *clientState = value->options.localIdentity ? kSSLClientCertSent : kSSLClientCertRequested;
    return noErr;
}

OSStatus SSLReHandshake(SSLContextRef context)
{
    if (!RevenantOwnsContext(context))
        RevenantDefer(SSLReHandshake, errSecUnimplemented, context);
    RevenantSSLContext *value = RevenantSSLOf(context);
    if (!value->engine || !RevenantTLSEngineIsEstablished(value->engine))
        return errSSLClosedAbort;
    return errSecUnimplemented;
}

OSStatus SSLGetBufferedReadSize(SSLContextRef context, size_t *bufferSize)
{
    if (!RevenantOwnsContext(context))
        RevenantDefer(SSLGetBufferedReadSize, errSecUnimplemented, context, bufferSize);
    RevenantSSLContext *value = RevenantSSLOf(context);
    if (!bufferSize)
        return errSecParam;
    *bufferSize = value->engine && RevenantTLSEngineIsEstablished(value->engine) ? RevenantTLSEngineBufferedReadSize(value->engine) : 0;
    return noErr;
}

OSStatus SSLGetDatagramWriteSize(SSLContextRef dtlsContext, size_t *bufSize)
{
    if (!RevenantOwnsContext(dtlsContext))
        RevenantDefer(SSLGetDatagramWriteSize, errSecUnimplemented, dtlsContext, bufSize);
    return errSecParam;
}

OSStatus SSLSetError(SSLContextRef context, OSStatus status)
{
    if (!RevenantOwnsContext(context))
        RevenantDefer(SSLSetError, errSecUnimplemented, context, status);
    RevenantSSLContext *value = RevenantSSLOf(context);
    if (!value->engine || status == noErr)
        return noErr;
    RevenantTLSEngineFail(value->engine, status);
    value->ending = kSSLAborted;
    return noErr;
}
