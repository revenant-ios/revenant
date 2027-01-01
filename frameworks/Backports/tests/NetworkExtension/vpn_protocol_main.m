#if defined(REVENANT_HOST_BUILD)
#define NEVPNProtocol RevenantNEVPNProtocol
#define NEVPNProtocolIPSec RevenantNEVPNProtocolIPSec
#define NEVPNProtocolIKEv2 RevenantNEVPNProtocolIKEv2
#define NEVPNIKEv2SecurityAssociationParameters RevenantNEVPNIKEv2SecurityAssociationParameters
#endif

#import <Foundation/Foundation.h>
#import <NetworkExtension/NetworkExtension.h>

static NSString *class_name(Class cls)
{
    NSString *name = NSStringFromClass(cls);
#if defined(REVENANT_HOST_BUILD)
    if ([name hasPrefix:@"Revenant"]) {
        name = [name substringFromIndex:strlen("Revenant")];
    }
#endif
    return name;
}

static void report_raise(NSString *label, void (^body)(void))
{
    @try {
        body();
        printf("%s: no exception\n", label.UTF8String);
    } @catch (NSException *exception) {
        printf("%s: raised %s\n", label.UTF8String, exception.name.UTF8String);
    }
}

static const char *describe_string(NSString *string)
{
    return string ? string.UTF8String : "nil";
}

static const char *describe_data(NSData *data)
{
    if (!data) {
        return "nil";
    }
    NSMutableString *text = [NSMutableString stringWithFormat:@"%lu:", (unsigned long)data.length];
    const unsigned char *bytes = data.bytes;
    for (NSUInteger index = 0; index < data.length; index++) {
        [text appendFormat:@"%02x", bytes[index]];
    }
    return [text UTF8String];
}

static const char *describe_url(NSURL *url)
{
    return url ? url.absoluteString.UTF8String : "nil";
}

static const char *describe_numbers(NSArray<NSNumber *> *numbers)
{
    return numbers ? [[numbers componentsJoinedByString:@","] UTF8String] : "nil";
}

static void print_base(NSString *label, NEVPNProtocol *protocol)
{
    printf("%s class: %s\n", label.UTF8String, class_name([protocol class]).UTF8String);
    printf("%s serverAddress: %s\n", label.UTF8String, describe_string(protocol.serverAddress));
    printf("%s username: %s\n", label.UTF8String, describe_string(protocol.username));
    printf("%s passwordReference: %s\n", label.UTF8String, describe_data(protocol.passwordReference));
    printf("%s identityReference: %s\n", label.UTF8String, describe_data(protocol.identityReference));
    printf("%s identityData: %s\n", label.UTF8String, describe_data(protocol.identityData));
    printf("%s identityDataPassword: %s\n", label.UTF8String, describe_string(protocol.identityDataPassword));
    printf("%s disconnectOnSleep: %d\n", label.UTF8String, protocol.disconnectOnSleep);
    printf("%s proxySettings: %s\n", label.UTF8String, protocol.proxySettings ? "set" : "nil");
    printf("%s includeAllNetworks: %d\n", label.UTF8String, protocol.includeAllNetworks);
    printf("%s excludeLocalNetworks: %d\n", label.UTF8String, protocol.excludeLocalNetworks);
    printf("%s excludeCellularServices: %d\n", label.UTF8String, protocol.excludeCellularServices);
    printf("%s excludeAPNs: %d\n", label.UTF8String, protocol.excludeAPNs);
    printf("%s excludeDeviceCommunication: %d\n", label.UTF8String, protocol.excludeDeviceCommunication);
    printf("%s enforceRoutes: %d\n", label.UTF8String, protocol.enforceRoutes);
}

static void print_ipsec(NSString *label, NEVPNProtocolIPSec *protocol)
{
    printf("%s authenticationMethod: %ld\n", label.UTF8String, (long)protocol.authenticationMethod);
    printf("%s useExtendedAuthentication: %d\n", label.UTF8String, protocol.useExtendedAuthentication);
    printf("%s sharedSecretReference: %s\n", label.UTF8String, describe_data(protocol.sharedSecretReference));
    printf("%s localIdentifier: %s\n", label.UTF8String, describe_string(protocol.localIdentifier));
    printf("%s remoteIdentifier: %s\n", label.UTF8String, describe_string(protocol.remoteIdentifier));
}

static void print_sa(NSString *label, NEVPNIKEv2SecurityAssociationParameters *parameters)
{
    printf("%s SA class: %s\n", label.UTF8String, class_name([parameters class]).UTF8String);
    printf("%s encryptionAlgorithm: %ld\n", label.UTF8String, (long)parameters.encryptionAlgorithm);
    printf("%s integrityAlgorithm: %ld\n", label.UTF8String, (long)parameters.integrityAlgorithm);
    printf("%s diffieHellmanGroup: %ld\n", label.UTF8String, (long)parameters.diffieHellmanGroup);
    printf("%s postQuantumKeyExchangeMethods: %s\n", label.UTF8String, describe_numbers(parameters.postQuantumKeyExchangeMethods));
    printf("%s lifetimeMinutes: %d\n", label.UTF8String, parameters.lifetimeMinutes);
}

static void print_ikev2(NSString *label, NEVPNProtocolIKEv2 *protocol)
{
    printf("%s deadPeerDetectionRate: %ld\n", label.UTF8String, (long)protocol.deadPeerDetectionRate);
    printf("%s serverCertificateIssuerCommonName: %s\n", label.UTF8String, describe_string(protocol.serverCertificateIssuerCommonName));
    printf("%s serverCertificateCommonName: %s\n", label.UTF8String, describe_string(protocol.serverCertificateCommonName));
    printf("%s certificateType: %ld\n", label.UTF8String, (long)protocol.certificateType);
    printf("%s useConfigurationAttributeInternalIPSubnet: %d\n", label.UTF8String, protocol.useConfigurationAttributeInternalIPSubnet);
    printf("%s disableMOBIKE: %d\n", label.UTF8String, protocol.disableMOBIKE);
    printf("%s disableRedirect: %d\n", label.UTF8String, protocol.disableRedirect);
    printf("%s enablePFS: %d\n", label.UTF8String, protocol.enablePFS);
    printf("%s allowPostQuantumKeyExchangeFallback: %d\n", label.UTF8String, protocol.allowPostQuantumKeyExchangeFallback);
    printf("%s enableRevocationCheck: %d\n", label.UTF8String, protocol.enableRevocationCheck);
    printf("%s strictRevocationCheck: %d\n", label.UTF8String, protocol.strictRevocationCheck);
    printf("%s minimumTLSVersion: %ld\n", label.UTF8String, (long)protocol.minimumTLSVersion);
    printf("%s maximumTLSVersion: %ld\n", label.UTF8String, (long)protocol.maximumTLSVersion);
    printf("%s mtu: %lu\n", label.UTF8String, (unsigned long)protocol.mtu);
    printf("%s ppkConfiguration: %s\n", label.UTF8String, protocol.ppkConfiguration ? "set" : "nil");
    printf("%s IKE SA: %s\n", label.UTF8String, protocol.IKESecurityAssociationParameters ? "set" : "nil");
    printf("%s child SA: %s\n", label.UTF8String, protocol.childSecurityAssociationParameters ? "set" : "nil");
    if (protocol.IKESecurityAssociationParameters) {
        print_sa([label stringByAppendingString:@" IKE"], protocol.IKESecurityAssociationParameters);
    }
    if (protocol.childSecurityAssociationParameters) {
        print_sa([label stringByAppendingString:@" child"], protocol.childSecurityAssociationParameters);
    }
}

static id round_trip(id object)
{
    NSData *data = [NSKeyedArchiver archivedDataWithRootObject:object];
    NSSet *classes = [NSSet setWithObjects:[NEVPNProtocol class], [NEVPNProtocolIPSec class], [NEVPNProtocolIKEv2 class], [NEVPNIKEv2SecurityAssociationParameters class], [NEProxySettings class], [NEProxyServer class], [NSData class], [NSString class], [NSNumber class], [NSArray class], [NSURL class], nil];
    return [NSKeyedUnarchiver unarchivedObjectOfClasses:classes fromData:data error:NULL];
}

int main(void)
{
    @autoreleasepool {
        NEVPNProtocol *base = [[NEVPNProtocol alloc] init];
        print_base(@"base", base);
        printf("base supportsSecureCoding: %d\n", [NEVPNProtocol supportsSecureCoding]);

        NSMutableString *server = [NSMutableString stringWithString:@"vpn.example.com"];
        NSMutableData *password = [NSMutableData dataWithBytes:"pw" length:2];
        NSMutableData *identity = [NSMutableData dataWithBytes:"id" length:2];
        NEProxySettings *proxy = [[NEProxySettings alloc] init];
        proxy.HTTPEnabled = YES;
        base.serverAddress = server;
        base.username = @"alice";
        base.passwordReference = password;
        base.identityReference = identity;
        base.identityData = password;
        base.identityDataPassword = @"secret";
        base.disconnectOnSleep = YES;
        base.proxySettings = proxy;
        base.includeAllNetworks = YES;
        base.excludeLocalNetworks = YES;
        base.excludeCellularServices = YES;
        base.excludeAPNs = YES;
        base.excludeDeviceCommunication = YES;
        base.enforceRoutes = YES;
        [server appendString:@".changed"];
        [password appendBytes:"xx" length:2];
        proxy.HTTPEnabled = NO;
        print_base(@"set", base);
        printf("proxySettings HTTPEnabled after source change: %d\n", base.proxySettings.HTTPEnabled);
        printf("proxySettings is the object passed: %d\n", base.proxySettings == proxy);
        printf("serverAddress is copied: %d\n", base.serverAddress != server);

        NEVPNProtocol *baseCopy = [base copy];
        printf("base copy class: %s\n", class_name([baseCopy class]).UTF8String);
        printf("base copy is a new object: %d\n", baseCopy != base);
        printf("base copy isEqual: %d\n", [baseCopy isEqual:base]);
        print_base(@"base copy", baseCopy);
        NEVPNProtocol *baseRestored = round_trip(base);
        printf("base decoded class: %s\n", baseRestored ? class_name([baseRestored class]).UTF8String : "nil");
        if (baseRestored) {
            print_base(@"base decoded", baseRestored);
        }
        printf("base other isEqual: %d\n", [[[NEVPNProtocol alloc] init] isEqual:base]);

        NEVPNProtocolIPSec *ipsec = [[NEVPNProtocolIPSec alloc] init];
        printf("ipsec class: %s\n", class_name([ipsec class]).UTF8String);
        printf("ipsec is an NEVPNProtocol: %d\n", [ipsec isKindOfClass:[NEVPNProtocol class]]);
        print_base(@"ipsec", ipsec);
        print_ipsec(@"ipsec", ipsec);
        printf("ipsec supportsSecureCoding: %d\n", [NEVPNProtocolIPSec supportsSecureCoding]);
        NSMutableData *shared = [NSMutableData dataWithBytes:"psk" length:3];
        ipsec.authenticationMethod = NEVPNIKEAuthenticationMethodSharedSecret;
        ipsec.useExtendedAuthentication = YES;
        ipsec.sharedSecretReference = shared;
        ipsec.localIdentifier = @"local.example";
        ipsec.remoteIdentifier = @"remote.example";
        [shared appendBytes:"x" length:1];
        print_ipsec(@"ipsec set", ipsec);
        ipsec.authenticationMethod = NEVPNIKEAuthenticationMethodCertificate;
        printf("ipsec certificate method: %ld\n", (long)ipsec.authenticationMethod);
        NEVPNProtocolIPSec *ipsecCopy = [ipsec copy];
        printf("ipsec copy class: %s\n", class_name([ipsecCopy class]).UTF8String);
        printf("ipsec copy isEqual: %d\n", [ipsecCopy isEqual:ipsec]);
        print_ipsec(@"ipsec copy", ipsecCopy);
        ipsecCopy.localIdentifier = @"other";
        printf("ipsec copy differs by localIdentifier: %d\n", [ipsecCopy isEqual:ipsec]);
        NEVPNProtocolIPSec *ipsecRestored = round_trip(ipsec);
        printf("ipsec decoded class: %s\n", ipsecRestored ? class_name([ipsecRestored class]).UTF8String : "nil");
        if (ipsecRestored) {
            print_ipsec(@"ipsec decoded", ipsecRestored);
            printf("ipsec decoded isEqual original: %d\n", [ipsecRestored isEqual:ipsec]);
        }

        NEVPNIKEv2SecurityAssociationParameters *sa = [[NEVPNIKEv2SecurityAssociationParameters alloc] init];
        print_sa(@"sa default", sa);
        printf("sa supportsSecureCoding: %d\n", [NEVPNIKEv2SecurityAssociationParameters supportsSecureCoding]);
        NSMutableArray *methods = [NSMutableArray arrayWithObjects:@36, @37, nil];
        sa.encryptionAlgorithm = NEVPNIKEv2EncryptionAlgorithmAES256GCM;
        sa.integrityAlgorithm = NEVPNIKEv2IntegrityAlgorithmSHA384;
        sa.diffieHellmanGroup = NEVPNIKEv2DiffieHellmanGroup14;
        sa.postQuantumKeyExchangeMethods = methods;
        sa.lifetimeMinutes = 1440;
        [methods removeAllObjects];
        print_sa(@"sa set", sa);
        NEVPNIKEv2SecurityAssociationParameters *saCopy = [sa copy];
        printf("sa copy class: %s\n", class_name([saCopy class]).UTF8String);
        printf("sa copy is a new object: %d\n", saCopy != sa);
        printf("sa copy isEqual: %d\n", [saCopy isEqual:sa]);
        print_sa(@"sa copy", saCopy);
        saCopy.lifetimeMinutes = 60;
        printf("sa copy differs by lifetime: %d\n", [saCopy isEqual:sa]);
        NEVPNIKEv2SecurityAssociationParameters *saRestored = round_trip(sa);
        printf("sa decoded class: %s\n", saRestored ? class_name([saRestored class]).UTF8String : "nil");
        if (saRestored) {
            print_sa(@"sa decoded", saRestored);
        }

        NEVPNProtocolIKEv2 *ikev2 = [[NEVPNProtocolIKEv2 alloc] init];
        printf("ikev2 class: %s\n", class_name([ikev2 class]).UTF8String);
        printf("ikev2 is an IPSec protocol: %d\n", [ikev2 isKindOfClass:[NEVPNProtocolIPSec class]]);
        print_base(@"ikev2", ikev2);
        print_ipsec(@"ikev2", ikev2);
        print_ikev2(@"ikev2", ikev2);
        printf("ikev2 IKE SA identity stable: %d\n", ikev2.IKESecurityAssociationParameters == ikev2.IKESecurityAssociationParameters);
        printf("ikev2 supportsSecureCoding: %d\n", [NEVPNProtocolIKEv2 supportsSecureCoding]);

        ikev2.deadPeerDetectionRate = NEVPNIKEv2DeadPeerDetectionRateHigh;
        ikev2.serverCertificateIssuerCommonName = @"Issuer CA";
        ikev2.serverCertificateCommonName = @"vpn.example.com";
        ikev2.certificateType = NEVPNIKEv2CertificateTypeECDSA256;
        ikev2.useConfigurationAttributeInternalIPSubnet = YES;
        ikev2.disableMOBIKE = YES;
        ikev2.disableRedirect = YES;
        ikev2.enablePFS = YES;
        ikev2.allowPostQuantumKeyExchangeFallback = YES;
        ikev2.enableRevocationCheck = YES;
        ikev2.strictRevocationCheck = YES;
        ikev2.minimumTLSVersion = (NEVPNIKEv2TLSVersion)2;
        ikev2.maximumTLSVersion = (NEVPNIKEv2TLSVersion)3;
        ikev2.mtu = 1280;
        print_ikev2(@"ikev2 set", ikev2);
        ikev2.mtu = 0;
        printf("ikev2 mtu zero: %lu\n", (unsigned long)ikev2.mtu);

        NEVPNProtocolIKEv2 *ikev2Copy = [ikev2 copy];
        printf("ikev2 copy class: %s\n", class_name([ikev2Copy class]).UTF8String);
        printf("ikev2 copy isEqual: %d\n", [ikev2Copy isEqual:ikev2]);
        printf("ikev2 copy IKE SA is same object: %d\n", ikev2Copy.IKESecurityAssociationParameters == ikev2.IKESecurityAssociationParameters);
        print_ikev2(@"ikev2 copy", ikev2Copy);
        ikev2Copy.mtu = 1400;
        printf("ikev2 copy differs by mtu: %d\n", [ikev2Copy isEqual:ikev2]);
        NEVPNProtocolIKEv2 *ikev2Restored = round_trip(ikev2);
        printf("ikev2 decoded class: %s\n", ikev2Restored ? class_name([ikev2Restored class]).UTF8String : "nil");
        if (ikev2Restored) {
            print_ikev2(@"ikev2 decoded", ikev2Restored);
            print_ipsec(@"ikev2 decoded", ikev2Restored);
            printf("ikev2 decoded isEqual original: %d\n", [ikev2Restored isEqual:ikev2]);
        }

        report_raise(@"ikev2 plain init sa", ^{
            NEVPNProtocolIKEv2 *fresh = [[NEVPNProtocolIKEv2 alloc] init];
            printf("ikev2 fresh child SA class: %s\n", class_name([fresh.childSecurityAssociationParameters class]).UTF8String);
        });
    }
    return 0;
}
