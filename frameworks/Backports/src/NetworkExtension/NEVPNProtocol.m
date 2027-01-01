#if defined(REVENANT_HOST_BUILD)
#define NEVPNProtocol RevenantNEVPNProtocol
#define NEVPNProtocolIPSec RevenantNEVPNProtocolIPSec
#define NEVPNProtocolIKEv2 RevenantNEVPNProtocolIKEv2
#define NEVPNIKEv2SecurityAssociationParameters RevenantNEVPNIKEv2SecurityAssociationParameters
#endif

#import <Foundation/Foundation.h>
#import <TargetConditionals.h>
#import <NetworkExtension/NetworkExtension.h>

@implementation NEVPNIKEv2SecurityAssociationParameters {
    NEVPNIKEv2EncryptionAlgorithm _encryptionAlgorithm;
    NEVPNIKEv2IntegrityAlgorithm _integrityAlgorithm;
    NEVPNIKEv2DiffieHellmanGroup _diffieHellmanGroup;
    NSArray<NSNumber *> *_postQuantumKeyExchangeMethods;
    int32_t _lifetimeMinutes;
}

- (instancetype)init
{
    if ((self = [super init])) {
        _encryptionAlgorithm = NEVPNIKEv2EncryptionAlgorithmAES256;
        _integrityAlgorithm = NEVPNIKEv2IntegrityAlgorithmSHA256;
        _diffieHellmanGroup = NEVPNIKEv2DiffieHellmanGroup14;
        _postQuantumKeyExchangeMethods = @[];
        _lifetimeMinutes = 10;
    }
    return self;
}

- (NEVPNIKEv2EncryptionAlgorithm)encryptionAlgorithm { return _encryptionAlgorithm; }
- (void)setEncryptionAlgorithm:(NEVPNIKEv2EncryptionAlgorithm)algorithm { _encryptionAlgorithm = algorithm; }

- (NEVPNIKEv2IntegrityAlgorithm)integrityAlgorithm { return _integrityAlgorithm; }
- (void)setIntegrityAlgorithm:(NEVPNIKEv2IntegrityAlgorithm)algorithm { _integrityAlgorithm = algorithm; }

- (NEVPNIKEv2DiffieHellmanGroup)diffieHellmanGroup { return _diffieHellmanGroup; }
- (void)setDiffieHellmanGroup:(NEVPNIKEv2DiffieHellmanGroup)group { _diffieHellmanGroup = group; }

- (NSArray<NSNumber *> *)postQuantumKeyExchangeMethods { return _postQuantumKeyExchangeMethods; }
- (void)setPostQuantumKeyExchangeMethods:(NSArray<NSNumber *> *)methods { _postQuantumKeyExchangeMethods = [methods copy]; }

- (int32_t)lifetimeMinutes { return _lifetimeMinutes; }
- (void)setLifetimeMinutes:(int32_t)minutes { _lifetimeMinutes = minutes; }

- (id)copyWithZone:(NSZone *)zone
{
    NEVPNIKEv2SecurityAssociationParameters *copy = [[[self class] allocWithZone:zone] init];
    copy->_encryptionAlgorithm = _encryptionAlgorithm;
    copy->_integrityAlgorithm = _integrityAlgorithm;
    copy->_diffieHellmanGroup = _diffieHellmanGroup;
    copy->_postQuantumKeyExchangeMethods = [_postQuantumKeyExchangeMethods copy];
    copy->_lifetimeMinutes = _lifetimeMinutes;
    return copy;
}

- (instancetype)initWithCoder:(NSCoder *)coder
{
    if ((self = [self init])) {
        _encryptionAlgorithm = [coder decodeIntegerForKey:@"encryptionAlgorithm"];
        _integrityAlgorithm = [coder decodeIntegerForKey:@"integrityAlgorithm"];
        _diffieHellmanGroup = [coder decodeIntegerForKey:@"diffieHellmanGroup"];
        _postQuantumKeyExchangeMethods = [[coder decodeObjectOfClasses:[NSSet setWithObjects:[NSArray class], [NSNumber class], nil] forKey:@"postQuantumKeyExchangeMethods"] copy];
        _lifetimeMinutes = [coder decodeIntForKey:@"lifetimeMinutes"];
    }
    return self;
}

- (void)encodeWithCoder:(NSCoder *)coder
{
    [coder encodeInteger:_encryptionAlgorithm forKey:@"encryptionAlgorithm"];
    [coder encodeInteger:_integrityAlgorithm forKey:@"integrityAlgorithm"];
    [coder encodeInteger:_diffieHellmanGroup forKey:@"diffieHellmanGroup"];
    [coder encodeObject:_postQuantumKeyExchangeMethods forKey:@"postQuantumKeyExchangeMethods"];
    [coder encodeInt:_lifetimeMinutes forKey:@"lifetimeMinutes"];
}

+ (BOOL)supportsSecureCoding { return YES; }

@end

@implementation NEVPNProtocol {
    NSString *_serverAddress;
    NSString *_username;
    NSData *_passwordReference;
    NSData *_identityReference;
    NSData *_identityData;
    NSString *_identityDataPassword;
    BOOL _disconnectOnSleep;
    NEProxySettings *_proxySettings;
    BOOL _includeAllNetworks;
    BOOL _excludeLocalNetworks;
    BOOL _excludeCellularServices;
    BOOL _excludeAPNs;
    BOOL _excludeDeviceCommunication;
    BOOL _enforceRoutes;
#if TARGET_OS_IPHONE
    NSString *_sliceUUID;
#endif
}

- (NSString *)serverAddress { return _serverAddress; }
- (void)setServerAddress:(NSString *)address { _serverAddress = [address copy]; }

- (NSString *)username { return _username; }
- (void)setUsername:(NSString *)username { _username = [username copy]; }

- (NSData *)passwordReference { return _passwordReference; }
- (void)setPasswordReference:(NSData *)reference { _passwordReference = [reference copy]; }

- (NSData *)identityReference { return _identityReference; }
- (void)setIdentityReference:(NSData *)reference { _identityReference = [reference copy]; }

- (NSData *)identityData { return _identityData; }
- (void)setIdentityData:(NSData *)data { _identityData = [data copy]; }

- (NSString *)identityDataPassword { return _identityDataPassword; }
- (void)setIdentityDataPassword:(NSString *)password { _identityDataPassword = [password copy]; }

- (BOOL)disconnectOnSleep { return _disconnectOnSleep; }
- (void)setDisconnectOnSleep:(BOOL)flag { _disconnectOnSleep = flag; }

- (NEProxySettings *)proxySettings { return _proxySettings; }
- (void)setProxySettings:(NEProxySettings *)settings { _proxySettings = [settings copy]; }

- (BOOL)includeAllNetworks { return _includeAllNetworks; }
- (void)setIncludeAllNetworks:(BOOL)flag { _includeAllNetworks = flag; }

- (BOOL)excludeLocalNetworks { return _excludeLocalNetworks; }
- (void)setExcludeLocalNetworks:(BOOL)flag { _excludeLocalNetworks = flag; }

- (BOOL)excludeCellularServices { return _excludeCellularServices; }
- (void)setExcludeCellularServices:(BOOL)flag { _excludeCellularServices = flag; }

- (BOOL)excludeAPNs { return _excludeAPNs; }
- (void)setExcludeAPNs:(BOOL)flag { _excludeAPNs = flag; }

- (BOOL)excludeDeviceCommunication { return _excludeDeviceCommunication; }
- (void)setExcludeDeviceCommunication:(BOOL)flag { _excludeDeviceCommunication = flag; }

- (BOOL)enforceRoutes { return _enforceRoutes; }
- (void)setEnforceRoutes:(BOOL)flag { _enforceRoutes = flag; }

#if TARGET_OS_IPHONE
- (NSString *)sliceUUID { return _sliceUUID; }
- (void)setSliceUUID:(NSString *)UUID { _sliceUUID = [UUID copy]; }
#endif

- (id)copyWithZone:(NSZone *)zone
{
    NEVPNProtocol *copy = [[[self class] allocWithZone:zone] init];
    copy->_serverAddress = [_serverAddress copy];
    copy->_username = [_username copy];
    copy->_passwordReference = [_passwordReference copy];
    copy->_identityReference = [_identityReference copy];
    copy->_identityData = [_identityData copy];
    copy->_identityDataPassword = [_identityDataPassword copy];
    copy->_disconnectOnSleep = _disconnectOnSleep;
    copy->_proxySettings = [_proxySettings copy];
    copy->_includeAllNetworks = _includeAllNetworks;
    copy->_excludeLocalNetworks = _excludeLocalNetworks;
    copy->_excludeCellularServices = _excludeCellularServices;
    copy->_excludeAPNs = _excludeAPNs;
    copy->_excludeDeviceCommunication = _excludeDeviceCommunication;
    copy->_enforceRoutes = _enforceRoutes;
#if TARGET_OS_IPHONE
    copy->_sliceUUID = [_sliceUUID copy];
#endif
    return copy;
}

- (instancetype)initWithCoder:(NSCoder *)coder
{
    if ((self = [self init])) {
        _serverAddress = [[coder decodeObjectOfClass:[NSString class] forKey:@"serverAddress"] copy];
        _username = [[coder decodeObjectOfClass:[NSString class] forKey:@"username"] copy];
        _passwordReference = [[coder decodeObjectOfClass:[NSData class] forKey:@"passwordReference"] copy];
        _identityReference = [[coder decodeObjectOfClass:[NSData class] forKey:@"identityReference"] copy];
        _identityData = [[coder decodeObjectOfClass:[NSData class] forKey:@"identityData"] copy];
        _identityDataPassword = [[coder decodeObjectOfClass:[NSString class] forKey:@"identityDataPassword"] copy];
        _disconnectOnSleep = [coder decodeBoolForKey:@"disconnectOnSleep"];
        _proxySettings = [[coder decodeObjectOfClass:[NEProxySettings class] forKey:@"proxySettings"] copy];
        _includeAllNetworks = [coder decodeBoolForKey:@"includeAllNetworks"];
        _excludeLocalNetworks = [coder decodeBoolForKey:@"excludeLocalNetworks"];
        _excludeCellularServices = [coder decodeBoolForKey:@"excludeCellularServices"];
        _excludeAPNs = [coder decodeBoolForKey:@"excludeAPNs"];
        _excludeDeviceCommunication = [coder decodeBoolForKey:@"excludeDeviceCommunication"];
        _enforceRoutes = [coder decodeBoolForKey:@"enforceRoutes"];
#if TARGET_OS_IPHONE
        _sliceUUID = [[coder decodeObjectOfClass:[NSString class] forKey:@"sliceUUID"] copy];
#endif
    }
    return self;
}

- (void)encodeWithCoder:(NSCoder *)coder
{
    [coder encodeObject:_serverAddress forKey:@"serverAddress"];
    [coder encodeObject:_username forKey:@"username"];
    [coder encodeObject:_passwordReference forKey:@"passwordReference"];
    [coder encodeObject:_identityReference forKey:@"identityReference"];
    [coder encodeObject:_identityData forKey:@"identityData"];
    [coder encodeObject:_identityDataPassword forKey:@"identityDataPassword"];
    [coder encodeBool:_disconnectOnSleep forKey:@"disconnectOnSleep"];
    [coder encodeObject:_proxySettings forKey:@"proxySettings"];
    [coder encodeBool:_includeAllNetworks forKey:@"includeAllNetworks"];
    [coder encodeBool:_excludeLocalNetworks forKey:@"excludeLocalNetworks"];
    [coder encodeBool:_excludeCellularServices forKey:@"excludeCellularServices"];
    [coder encodeBool:_excludeAPNs forKey:@"excludeAPNs"];
    [coder encodeBool:_excludeDeviceCommunication forKey:@"excludeDeviceCommunication"];
    [coder encodeBool:_enforceRoutes forKey:@"enforceRoutes"];
#if TARGET_OS_IPHONE
    [coder encodeObject:_sliceUUID forKey:@"sliceUUID"];
#endif
}

+ (BOOL)supportsSecureCoding { return YES; }

@end

@implementation NEVPNProtocolIPSec {
    NEVPNIKEAuthenticationMethod _authenticationMethod;
    BOOL _useExtendedAuthentication;
    NSData *_sharedSecretReference;
    NSString *_localIdentifier;
    NSString *_remoteIdentifier;
}

- (instancetype)init
{
    if ((self = [super init])) {
        self.excludeCellularServices = YES;
        self.excludeAPNs = YES;
        self.excludeDeviceCommunication = YES;
        _useExtendedAuthentication = YES;
    }
    return self;
}

- (NEVPNIKEAuthenticationMethod)authenticationMethod { return _authenticationMethod; }
- (void)setAuthenticationMethod:(NEVPNIKEAuthenticationMethod)method { _authenticationMethod = method; }

- (BOOL)useExtendedAuthentication { return _useExtendedAuthentication; }
- (void)setUseExtendedAuthentication:(BOOL)flag { _useExtendedAuthentication = flag; }

- (NSData *)sharedSecretReference { return _sharedSecretReference; }
- (void)setSharedSecretReference:(NSData *)reference { _sharedSecretReference = [reference copy]; }

- (NSString *)localIdentifier { return _localIdentifier; }
- (void)setLocalIdentifier:(NSString *)identifier { _localIdentifier = [identifier copy]; }

- (NSString *)remoteIdentifier { return _remoteIdentifier; }
- (void)setRemoteIdentifier:(NSString *)identifier { _remoteIdentifier = [identifier copy]; }

- (id)copyWithZone:(NSZone *)zone
{
    NEVPNProtocolIPSec *copy = [super copyWithZone:zone];
    copy->_authenticationMethod = _authenticationMethod;
    copy->_useExtendedAuthentication = _useExtendedAuthentication;
    copy->_sharedSecretReference = [_sharedSecretReference copy];
    copy->_localIdentifier = [_localIdentifier copy];
    copy->_remoteIdentifier = [_remoteIdentifier copy];
    return copy;
}

- (instancetype)initWithCoder:(NSCoder *)coder
{
    if ((self = [super initWithCoder:coder])) {
        _authenticationMethod = [coder decodeIntegerForKey:@"authenticationMethod"];
        _useExtendedAuthentication = [coder decodeBoolForKey:@"useExtendedAuthentication"];
        _sharedSecretReference = [[coder decodeObjectOfClass:[NSData class] forKey:@"sharedSecretReference"] copy];
        _localIdentifier = [[coder decodeObjectOfClass:[NSString class] forKey:@"localIdentifier"] copy];
        _remoteIdentifier = [[coder decodeObjectOfClass:[NSString class] forKey:@"remoteIdentifier"] copy];
    }
    return self;
}

- (void)encodeWithCoder:(NSCoder *)coder
{
    [super encodeWithCoder:coder];
    [coder encodeInteger:_authenticationMethod forKey:@"authenticationMethod"];
    [coder encodeBool:_useExtendedAuthentication forKey:@"useExtendedAuthentication"];
    [coder encodeObject:_sharedSecretReference forKey:@"sharedSecretReference"];
    [coder encodeObject:_localIdentifier forKey:@"localIdentifier"];
    [coder encodeObject:_remoteIdentifier forKey:@"remoteIdentifier"];
}

+ (BOOL)supportsSecureCoding { return YES; }

@end

@implementation NEVPNProtocolIKEv2 {
    NEVPNIKEv2DeadPeerDetectionRate _deadPeerDetectionRate;
    NSString *_serverCertificateIssuerCommonName;
    NSString *_serverCertificateCommonName;
    NEVPNIKEv2CertificateType _certificateType;
    BOOL _useConfigurationAttributeInternalIPSubnet;
    NEVPNIKEv2SecurityAssociationParameters *_IKESecurityAssociationParameters;
    NEVPNIKEv2SecurityAssociationParameters *_childSecurityAssociationParameters;
    BOOL _disableMOBIKE;
    BOOL _disableRedirect;
    BOOL _enablePFS;
    BOOL _allowPostQuantumKeyExchangeFallback;
    BOOL _enableRevocationCheck;
    BOOL _strictRevocationCheck;
    NEVPNIKEv2TLSVersion _minimumTLSVersion;
    NEVPNIKEv2TLSVersion _maximumTLSVersion;
    NSUInteger _mtu;
    NEVPNIKEv2PPKConfiguration *_ppkConfiguration;
#if TARGET_OS_IPHONE
    BOOL _enableFallback;
#endif
}

- (instancetype)init
{
    if ((self = [super init])) {
        self.useExtendedAuthentication = NO;
        _deadPeerDetectionRate = NEVPNIKEv2DeadPeerDetectionRateMedium;
        _certificateType = NEVPNIKEv2CertificateTypeRSA;
        _IKESecurityAssociationParameters = [[NEVPNIKEv2SecurityAssociationParameters alloc] init];
        _IKESecurityAssociationParameters.lifetimeMinutes = 60;
        _childSecurityAssociationParameters = [[NEVPNIKEv2SecurityAssociationParameters alloc] init];
        _childSecurityAssociationParameters.lifetimeMinutes = 30;
    }
    return self;
}

- (NEVPNIKEv2DeadPeerDetectionRate)deadPeerDetectionRate { return _deadPeerDetectionRate; }
- (void)setDeadPeerDetectionRate:(NEVPNIKEv2DeadPeerDetectionRate)rate { _deadPeerDetectionRate = rate; }

- (NSString *)serverCertificateIssuerCommonName { return _serverCertificateIssuerCommonName; }
- (void)setServerCertificateIssuerCommonName:(NSString *)name { _serverCertificateIssuerCommonName = [name copy]; }

- (NSString *)serverCertificateCommonName { return _serverCertificateCommonName; }
- (void)setServerCertificateCommonName:(NSString *)name { _serverCertificateCommonName = [name copy]; }

- (NEVPNIKEv2CertificateType)certificateType { return _certificateType; }
- (void)setCertificateType:(NEVPNIKEv2CertificateType)type { _certificateType = type; }

- (BOOL)useConfigurationAttributeInternalIPSubnet { return _useConfigurationAttributeInternalIPSubnet; }
- (void)setUseConfigurationAttributeInternalIPSubnet:(BOOL)flag { _useConfigurationAttributeInternalIPSubnet = flag; }

- (NEVPNIKEv2SecurityAssociationParameters *)IKESecurityAssociationParameters { return _IKESecurityAssociationParameters; }

- (NEVPNIKEv2SecurityAssociationParameters *)childSecurityAssociationParameters { return _childSecurityAssociationParameters; }

- (BOOL)disableMOBIKE { return _disableMOBIKE; }
- (void)setDisableMOBIKE:(BOOL)flag { _disableMOBIKE = flag; }

- (BOOL)disableRedirect { return _disableRedirect; }
- (void)setDisableRedirect:(BOOL)flag { _disableRedirect = flag; }

- (BOOL)enablePFS { return _enablePFS; }
- (void)setEnablePFS:(BOOL)flag { _enablePFS = flag; }

- (BOOL)allowPostQuantumKeyExchangeFallback { return _allowPostQuantumKeyExchangeFallback; }
- (void)setAllowPostQuantumKeyExchangeFallback:(BOOL)flag { _allowPostQuantumKeyExchangeFallback = flag; }

- (BOOL)enableRevocationCheck { return _enableRevocationCheck; }
- (void)setEnableRevocationCheck:(BOOL)flag { _enableRevocationCheck = flag; }

- (BOOL)strictRevocationCheck { return _strictRevocationCheck; }
- (void)setStrictRevocationCheck:(BOOL)flag { _strictRevocationCheck = flag; }

- (NEVPNIKEv2TLSVersion)minimumTLSVersion { return _minimumTLSVersion; }
- (void)setMinimumTLSVersion:(NEVPNIKEv2TLSVersion)version { _minimumTLSVersion = version; }

- (NEVPNIKEv2TLSVersion)maximumTLSVersion { return _maximumTLSVersion; }
- (void)setMaximumTLSVersion:(NEVPNIKEv2TLSVersion)version { _maximumTLSVersion = version; }

#if TARGET_OS_IPHONE
- (BOOL)enableFallback { return _enableFallback; }
- (void)setEnableFallback:(BOOL)flag { _enableFallback = flag; }
#endif

- (NSUInteger)mtu { return _mtu; }
- (void)setMtu:(NSUInteger)mtu { _mtu = mtu; }

- (NEVPNIKEv2PPKConfiguration *)ppkConfiguration { return _ppkConfiguration; }
- (void)setPpkConfiguration:(NEVPNIKEv2PPKConfiguration *)configuration { _ppkConfiguration = [configuration copy]; }

- (id)copyWithZone:(NSZone *)zone
{
    NEVPNProtocolIKEv2 *copy = [super copyWithZone:zone];
    copy->_deadPeerDetectionRate = _deadPeerDetectionRate;
    copy->_serverCertificateIssuerCommonName = [_serverCertificateIssuerCommonName copy];
    copy->_serverCertificateCommonName = [_serverCertificateCommonName copy];
    copy->_certificateType = _certificateType;
    copy->_useConfigurationAttributeInternalIPSubnet = _useConfigurationAttributeInternalIPSubnet;
    copy->_IKESecurityAssociationParameters = [_IKESecurityAssociationParameters copy];
    copy->_childSecurityAssociationParameters = [_childSecurityAssociationParameters copy];
    copy->_disableMOBIKE = _disableMOBIKE;
    copy->_disableRedirect = _disableRedirect;
    copy->_enablePFS = _enablePFS;
    copy->_allowPostQuantumKeyExchangeFallback = _allowPostQuantumKeyExchangeFallback;
    copy->_enableRevocationCheck = _enableRevocationCheck;
    copy->_strictRevocationCheck = _strictRevocationCheck;
    copy->_minimumTLSVersion = _minimumTLSVersion;
    copy->_maximumTLSVersion = _maximumTLSVersion;
    copy->_mtu = _mtu;
    copy->_ppkConfiguration = [_ppkConfiguration copy];
#if TARGET_OS_IPHONE
    copy->_enableFallback = _enableFallback;
#endif
    return copy;
}

- (instancetype)initWithCoder:(NSCoder *)coder
{
    if ((self = [super initWithCoder:coder])) {
        _deadPeerDetectionRate = [coder decodeIntegerForKey:@"deadPeerDetectionRate"];
        _serverCertificateIssuerCommonName = [[coder decodeObjectOfClass:[NSString class] forKey:@"serverCertificateIssuerCommonName"] copy];
        _serverCertificateCommonName = [[coder decodeObjectOfClass:[NSString class] forKey:@"serverCertificateCommonName"] copy];
        _certificateType = [coder decodeIntegerForKey:@"certificateType"];
        _useConfigurationAttributeInternalIPSubnet = [coder decodeBoolForKey:@"useConfigurationAttributeInternalIPSubnet"];
        _IKESecurityAssociationParameters = [[coder decodeObjectOfClass:[NEVPNIKEv2SecurityAssociationParameters class] forKey:@"IKESecurityAssociationParameters"] copy];
        _childSecurityAssociationParameters = [[coder decodeObjectOfClass:[NEVPNIKEv2SecurityAssociationParameters class] forKey:@"childSecurityAssociationParameters"] copy];
        _disableMOBIKE = [coder decodeBoolForKey:@"disableMOBIKE"];
        _disableRedirect = [coder decodeBoolForKey:@"disableRedirect"];
        _enablePFS = [coder decodeBoolForKey:@"enablePFS"];
        _allowPostQuantumKeyExchangeFallback = [coder decodeBoolForKey:@"allowPostQuantumKeyExchangeFallback"];
        _enableRevocationCheck = [coder decodeBoolForKey:@"enableRevocationCheck"];
        _strictRevocationCheck = [coder decodeBoolForKey:@"strictRevocationCheck"];
        _minimumTLSVersion = [coder decodeIntegerForKey:@"minimumTLSVersion"];
        _maximumTLSVersion = [coder decodeIntegerForKey:@"maximumTLSVersion"];
        _mtu = (NSUInteger)[coder decodeInt64ForKey:@"mtu"];
#if TARGET_OS_IPHONE
        _enableFallback = [coder decodeBoolForKey:@"enableFallback"];
#endif
    }
    return self;
}

- (void)encodeWithCoder:(NSCoder *)coder
{
    [super encodeWithCoder:coder];
    [coder encodeInteger:_deadPeerDetectionRate forKey:@"deadPeerDetectionRate"];
    [coder encodeObject:_serverCertificateIssuerCommonName forKey:@"serverCertificateIssuerCommonName"];
    [coder encodeObject:_serverCertificateCommonName forKey:@"serverCertificateCommonName"];
    [coder encodeInteger:_certificateType forKey:@"certificateType"];
    [coder encodeBool:_useConfigurationAttributeInternalIPSubnet forKey:@"useConfigurationAttributeInternalIPSubnet"];
    [coder encodeObject:_IKESecurityAssociationParameters forKey:@"IKESecurityAssociationParameters"];
    [coder encodeObject:_childSecurityAssociationParameters forKey:@"childSecurityAssociationParameters"];
    [coder encodeBool:_disableMOBIKE forKey:@"disableMOBIKE"];
    [coder encodeBool:_disableRedirect forKey:@"disableRedirect"];
    [coder encodeBool:_enablePFS forKey:@"enablePFS"];
    [coder encodeBool:_allowPostQuantumKeyExchangeFallback forKey:@"allowPostQuantumKeyExchangeFallback"];
    [coder encodeBool:_enableRevocationCheck forKey:@"enableRevocationCheck"];
    [coder encodeBool:_strictRevocationCheck forKey:@"strictRevocationCheck"];
    [coder encodeInteger:_minimumTLSVersion forKey:@"minimumTLSVersion"];
    [coder encodeInteger:_maximumTLSVersion forKey:@"maximumTLSVersion"];
    [coder encodeInt64:(int64_t)_mtu forKey:@"mtu"];
#if TARGET_OS_IPHONE
    [coder encodeBool:_enableFallback forKey:@"enableFallback"];
#endif
}

+ (BOOL)supportsSecureCoding { return YES; }

@end
