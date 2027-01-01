#if defined(REVENANT_HOST_BUILD)
#define NEOnDemandRule RevenantNEOnDemandRule
#define NEOnDemandRuleConnect RevenantNEOnDemandRuleConnect
#define NEOnDemandRuleEvaluateConnection RevenantNEOnDemandRuleEvaluateConnection
#define NEEvaluateConnectionRule RevenantNEEvaluateConnectionRule
#define NEVPNProtocolIKEv2 RevenantNEVPNProtocolIKEv2
#define NEVPNIKEv2SecurityAssociationParameters RevenantNEVPNIKEv2SecurityAssociationParameters
#define SKRegion RevenantSKRegion
#endif

#import <Foundation/Foundation.h>
#import <NetworkExtension/NetworkExtension.h>
#import <SpriteKit/SpriteKit.h>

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

static NSSet *allowed(NSArray *classes)
{
    return [NSSet setWithArray:classes];
}

static id secure_round_trip(id object, NSSet *classes, NSString *label)
{
    NSError *error = nil;
    NSData *data = [NSKeyedArchiver archivedDataWithRootObject:object requiringSecureCoding:YES error:&error];
    if (!data) {
        printf("%s archive: failed\n", label.UTF8String);
        return nil;
    }
    id decoded = [NSKeyedUnarchiver unarchivedObjectOfClasses:classes fromData:data error:&error];
    if (!decoded) {
        printf("%s decode: failed %s %ld\n", label.UTF8String, error.domain.UTF8String, (long)error.code);
    }
    return decoded;
}

static NSString *describe_strings(NSArray *array)
{
    if (!array) {
        return @"nil";
    }
    return [NSString stringWithFormat:@"%lu:%@", (unsigned long)array.count, [array componentsJoinedByString:@","]];
}

static NSString *describe_numbers(NSArray *array)
{
    NSMutableArray *parts = [NSMutableArray array];
    for (NSNumber *number in array) {
        [parts addObject:[NSString stringWithFormat:@"%ld", (long)number.integerValue]];
    }
    return array ? [NSString stringWithFormat:@"%lu:%@", (unsigned long)array.count, [parts componentsJoinedByString:@","]] : @"nil";
}

int main(void)
{
    @autoreleasepool {
        NSSet *onDemandClasses = allowed(@[[NEOnDemandRule class], [NEOnDemandRuleConnect class], [NEOnDemandRuleEvaluateConnection class], [NEEvaluateConnectionRule class], [NSArray class], [NSString class], [NSURL class]]);

        NEOnDemandRuleConnect *connect = [[NEOnDemandRuleConnect alloc] init];
        connect.DNSSearchDomainMatch = @[@"corp.example", @"lab.example"];
        connect.DNSServerAddressMatch = @[@"10.0.0.1", @"10.0.0.2"];
        connect.SSIDMatch = @[@"Office", @"Lab"];
        connect.probeURL = [NSURL URLWithString:@"https://probe.example/check"];
        NEOnDemandRule *connectBack = secure_round_trip(connect, onDemandClasses, @"connect");
        printf("connect class: %s\n", connectBack ? class_name([connectBack class]).UTF8String : "nil");
        if (connectBack) {
            printf("connect DNSSearchDomainMatch: %s\n", describe_strings(connectBack.DNSSearchDomainMatch).UTF8String);
            printf("connect DNSServerAddressMatch: %s\n", describe_strings(connectBack.DNSServerAddressMatch).UTF8String);
            printf("connect SSIDMatch: %s\n", describe_strings(connectBack.SSIDMatch).UTF8String);
            printf("connect probeURL: %s\n", connectBack.probeURL.absoluteString.UTF8String);
        }

        NEEvaluateConnectionRule *ruleOne = [[NEEvaluateConnectionRule alloc] initWithMatchDomains:@[@"a.example", @"b.example"] andAction:NEEvaluateConnectionRuleActionConnectIfNeeded];
        ruleOne.useDNSServers = @[@"9.9.9.9", @"8.8.8.8"];
        NEEvaluateConnectionRule *ruleTwo = [[NEEvaluateConnectionRule alloc] initWithMatchDomains:@[@"c.example"] andAction:NEEvaluateConnectionRuleActionNeverConnect];
        NEOnDemandRuleEvaluateConnection *evaluate = [[NEOnDemandRuleEvaluateConnection alloc] init];
        evaluate.connectionRules = @[ruleOne, ruleTwo];
        evaluate.DNSSearchDomainMatch = @[@"corp.example"];
        NEOnDemandRule *evaluateBack = secure_round_trip(evaluate, onDemandClasses, @"evaluate");
        printf("evaluate class: %s\n", evaluateBack ? class_name([evaluateBack class]).UTF8String : "nil");
        if (evaluateBack) {
            NEOnDemandRuleEvaluateConnection *typed = (NEOnDemandRuleEvaluateConnection *)evaluateBack;
            printf("evaluate DNSSearchDomainMatch: %s\n", describe_strings(typed.DNSSearchDomainMatch).UTF8String);
            printf("evaluate rules: %lu\n", (unsigned long)typed.connectionRules.count);
            for (NEEvaluateConnectionRule *rule in typed.connectionRules) {
                printf("evaluate rule class: %s action %ld domains %s servers %s\n", class_name([rule class]).UTF8String, (long)rule.action, describe_strings(rule.matchDomains).UTF8String, describe_strings(rule.useDNSServers).UTF8String);
            }
        }

        NEEvaluateConnectionRule *ruleBack = secure_round_trip(ruleOne, onDemandClasses, @"rule");
        printf("rule class: %s\n", ruleBack ? class_name([ruleBack class]).UTF8String : "nil");
        if (ruleBack) {
            printf("rule matchDomains: %s\n", describe_strings(ruleBack.matchDomains).UTF8String);
            printf("rule useDNSServers: %s\n", describe_strings(ruleBack.useDNSServers).UTF8String);
        }

        NSSet *ikeClasses = allowed(@[[NEVPNProtocolIKEv2 class], [NEVPNIKEv2SecurityAssociationParameters class], [NSArray class], [NSNumber class], [NSString class], [NSData class]]);
        NEVPNIKEv2SecurityAssociationParameters *sa = [[NEVPNIKEv2SecurityAssociationParameters alloc] init];
        sa.postQuantumKeyExchangeMethods = @[@36, @37];
        NEVPNIKEv2SecurityAssociationParameters *saBack = secure_round_trip(sa, ikeClasses, @"sa");
        printf("sa class: %s\n", saBack ? class_name([saBack class]).UTF8String : "nil");
        if (saBack) {
            printf("sa postQuantumKeyExchangeMethods: %s\n", describe_numbers(saBack.postQuantumKeyExchangeMethods).UTF8String);
        }

        NEVPNProtocolIKEv2 *ikev2 = [[NEVPNProtocolIKEv2 alloc] init];
        ikev2.serverAddress = @"vpn.example";
        ikev2.IKESecurityAssociationParameters.postQuantumKeyExchangeMethods = @[@36];
        NEVPNProtocolIKEv2 *ikev2Back = secure_round_trip(ikev2, ikeClasses, @"ikev2");
        printf("ikev2 class: %s\n", ikev2Back ? class_name([ikev2Back class]).UTF8String : "nil");
        if (ikev2Back) {
            printf("ikev2 serverAddress: %s\n", ikev2Back.serverAddress.UTF8String);
            printf("ikev2 IKE postQuantumKeyExchangeMethods: %s\n", describe_numbers(ikev2Back.IKESecurityAssociationParameters.postQuantumKeyExchangeMethods).UTF8String);
        }

        NEProxyServer *server = [[NEProxyServer alloc] initWithAddress:@"proxy.example" port:8080];
        NEProxySettings *proxy = [[NEProxySettings alloc] init];
        proxy.exceptionList = @[@"localhost", @"*.local"];
        proxy.matchDomains = @[@"example.com"];
        proxy.HTTPServer = server;
        NSSet *proxyClasses = allowed(@[[NEProxySettings class], [NEProxyServer class], [NSArray class], [NSString class], [NSURL class]]);
        NEProxySettings *proxyBack = secure_round_trip(proxy, proxyClasses, @"proxy");
        printf("proxy class: %s\n", proxyBack ? class_name([proxyBack class]).UTF8String : "nil");
        if (proxyBack) {
            printf("proxy exceptionList: %s\n", describe_strings(proxyBack.exceptionList).UTF8String);
            printf("proxy matchDomains: %s\n", describe_strings(proxyBack.matchDomains).UTF8String);
            printf("proxy HTTPServer: %s\n", proxyBack.HTTPServer.address.UTF8String);
        }

        SKRegion *region = [[SKRegion alloc] initWithSize:CGSizeMake(20, 10)];
        NSSet *regionClasses = allowed(@[[SKRegion class], [NSArray class], [NSNumber class]]);
        SKRegion *regionBack = secure_round_trip(region, regionClasses, @"region");
        printf("region class: %s\n", regionBack ? class_name([regionBack class]).UTF8String : "nil");
        if (regionBack) {
            printf("region contains origin: %d\n", [regionBack containsPoint:CGPointZero]);
        }
        CGMutablePathRef path = CGPathCreateMutable();
        CGPathAddRect(path, NULL, CGRectMake(-4, -2, 8, 4));
        SKRegion *pathRegion = [[SKRegion alloc] initWithPath:path];
        CGPathRelease(path);
        SKRegion *pathBack = secure_round_trip(pathRegion, regionClasses, @"path region");
        printf("path region class: %s\n", pathBack ? class_name([pathBack class]).UTF8String : "nil");
        if (pathBack) {
            printf("path region contains (1,1): %d\n", [pathBack containsPoint:CGPointMake(1, 1)]);
        }

        NEOnDemandRuleConnect *foreign = [[NEOnDemandRuleConnect alloc] init];
        foreign.DNSSearchDomainMatch = @[@"corp.example", [NSDate dateWithTimeIntervalSince1970:0]];
        NSError *error = nil;
        NSData *foreignData = [NSKeyedArchiver archivedDataWithRootObject:foreign requiringSecureCoding:NO error:&error];
        NSSet *withoutDate = allowed(@[[NEOnDemandRule class], [NEOnDemandRuleConnect class], [NSArray class], [NSString class], [NSURL class]]);
        id refused = [NSKeyedUnarchiver unarchivedObjectOfClasses:withoutDate fromData:foreignData error:&error];
        printf("foreign element refused: %d\n", refused == nil);
        if (!refused) {
            printf("foreign element error: %s %ld\n", error.domain.UTF8String, (long)error.code);
        }

        NEEvaluateConnectionRule *foreignRule = [[NEEvaluateConnectionRule alloc] initWithMatchDomains:@[@"a.example"] andAction:NEEvaluateConnectionRuleActionConnectIfNeeded];
        foreignRule.useDNSServers = @[[NSDate dateWithTimeIntervalSince1970:0]];
        NSData *foreignRuleData = [NSKeyedArchiver archivedDataWithRootObject:foreignRule requiringSecureCoding:NO error:&error];
        id refusedRule = [NSKeyedUnarchiver unarchivedObjectOfClasses:allowed(@[[NEEvaluateConnectionRule class], [NSArray class], [NSString class]]) fromData:foreignRuleData error:&error];
        printf("foreign rule element refused: %d\n", refusedRule == nil);
    }
    return 0;
}
