#if defined(REVENANT_HOST_BUILD)
#define NEOnDemandRule RevenantNEOnDemandRule
#define NEOnDemandRuleConnect RevenantNEOnDemandRuleConnect
#define NEOnDemandRuleDisconnect RevenantNEOnDemandRuleDisconnect
#define NEOnDemandRuleIgnore RevenantNEOnDemandRuleIgnore
#define NEOnDemandRuleEvaluateConnection RevenantNEOnDemandRuleEvaluateConnection
#define NEEvaluateConnectionRule RevenantNEEvaluateConnectionRule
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

static const char *describe_array(NSArray *array)
{
    return array ? [[array componentsJoinedByString:@","] UTF8String] : "nil";
}

static const char *describe_url(NSURL *url)
{
    return url ? url.absoluteString.UTF8String : "nil";
}

static NEOnDemandRule *round_trip(NEOnDemandRule *rule)
{
    NSData *data = [NSKeyedArchiver archivedDataWithRootObject:rule];
    return [NSKeyedUnarchiver unarchivedObjectOfClasses:[NSSet setWithObjects:[NEOnDemandRule class], [NEOnDemandRuleConnect class], [NEOnDemandRuleDisconnect class], [NEOnDemandRuleIgnore class], [NEOnDemandRuleEvaluateConnection class], [NEEvaluateConnectionRule class], [NSArray class], [NSString class], [NSURL class], nil] fromData:data error:NULL];
}

static void print_rule_state(NSString *label, NEOnDemandRule *rule)
{
    printf("%s class: %s\n", label.UTF8String, class_name([rule class]).UTF8String);
    printf("%s action: %ld\n", label.UTF8String, (long)rule.action);
    printf("%s DNSSearchDomainMatch: %s\n", label.UTF8String, describe_array(rule.DNSSearchDomainMatch));
    printf("%s DNSServerAddressMatch: %s\n", label.UTF8String, describe_array(rule.DNSServerAddressMatch));
    printf("%s interfaceTypeMatch: %ld\n", label.UTF8String, (long)rule.interfaceTypeMatch);
    printf("%s SSIDMatch: %s\n", label.UTF8String, describe_array(rule.SSIDMatch));
    printf("%s probeURL: %s\n", label.UTF8String, describe_url(rule.probeURL));
}

int main(void)
{
    @autoreleasepool {
        NEOnDemandRuleConnect *connect = [[NEOnDemandRuleConnect alloc] init];
        NEOnDemandRuleDisconnect *disconnect = [[NEOnDemandRuleDisconnect alloc] init];
        NEOnDemandRuleIgnore *ignore = [[NEOnDemandRuleIgnore alloc] init];
        NEOnDemandRuleEvaluateConnection *evaluate = [[NEOnDemandRuleEvaluateConnection alloc] init];

        print_rule_state(@"connect", connect);
        print_rule_state(@"disconnect", disconnect);
        print_rule_state(@"ignore", ignore);
        print_rule_state(@"evaluate", evaluate);
        printf("evaluate connectionRules: %s\n", evaluate.connectionRules ? "set" : "nil");
        printf("connect is a NEOnDemandRule: %d\n", [connect isKindOfClass:[NEOnDemandRule class]]);
        printf("evaluate is a NEOnDemandRule: %d\n", [evaluate isKindOfClass:[NEOnDemandRule class]]);
        printf("supportsSecureCoding: %d %d %d %d\n", [NEOnDemandRuleConnect supportsSecureCoding], [NEOnDemandRuleDisconnect supportsSecureCoding], [NEOnDemandRuleIgnore supportsSecureCoding], [NEOnDemandRuleEvaluateConnection supportsSecureCoding]);
        printf("responds to setAction: %d\n", [connect respondsToSelector:NSSelectorFromString(@"setAction:")]);
        printf("responds to setInterfaceTypeMatch: %d\n", [connect respondsToSelector:@selector(setInterfaceTypeMatch:)]);
        printf("responds to setSSIDMatch: %d\n", [connect respondsToSelector:@selector(setSSIDMatch:)]);

        report_raise(@"base init", ^{
            NEOnDemandRule *base = [[NEOnDemandRule alloc] init];
            printf("base init result: %s\n", base ? class_name([base class]).UTF8String : "nil");
        });

        NSMutableArray *domains = [NSMutableArray arrayWithObjects:@"example.com", @"example.org", nil];
        NSMutableArray *ssids = [NSMutableArray arrayWithObject:@"Office"];
        NSURL *probe = [NSURL URLWithString:@"https://probe.example.com/check"];

        NEOnDemandRuleConnect *tuned = [[NEOnDemandRuleConnect alloc] init];
        tuned.DNSSearchDomainMatch = domains;
        tuned.DNSServerAddressMatch = @[@"10.0.0.1"];
        tuned.interfaceTypeMatch = NEOnDemandRuleInterfaceTypeWiFi;
        tuned.SSIDMatch = ssids;
        tuned.probeURL = probe;
        [domains addObject:@"changed.example"];
        [ssids addObject:@"Home"];
        printf("tuned DNSSearchDomainMatch after source change: %s\n", describe_array(tuned.DNSSearchDomainMatch));
        printf("tuned SSIDMatch after source change: %s\n", describe_array(tuned.SSIDMatch));
        print_rule_state(@"tuned", tuned);
        printf("tuned probeURL is the object passed: %d\n", tuned.probeURL == probe);

        tuned.interfaceTypeMatch = NEOnDemandRuleInterfaceTypeAny;
        printf("any interfaceTypeMatch: %ld\n", (long)tuned.interfaceTypeMatch);
        tuned.DNSSearchDomainMatch = nil;
        printf("cleared DNSSearchDomainMatch: %s\n", describe_array(tuned.DNSSearchDomainMatch));

        NEOnDemandRule *copied = [tuned copy];
        printf("copy class: %s\n", class_name([copied class]).UTF8String);
        printf("copy is a new object: %d\n", copied != tuned);
        printf("copy isEqual original: %d\n", [copied isEqual:tuned]);
        printf("copy action: %ld\n", (long)copied.action);
        printf("copy interfaceTypeMatch: %ld\n", (long)[(NEOnDemandRule *)copied interfaceTypeMatch]);
        printf("copy SSIDMatch: %s\n", describe_array(copied.SSIDMatch));
        printf("copy probeURL: %s\n", describe_url(copied.probeURL));

        NEOnDemandRule *restored = round_trip(tuned);
        printf("decoded class: %s\n", restored ? class_name([restored class]).UTF8String : "nil");
        if (restored) {
            print_rule_state(@"decoded", restored);
        }

        NEOnDemandRuleEvaluateConnection *evaluating = [[NEOnDemandRuleEvaluateConnection alloc] init];
        NSArray *rules = @[];
        evaluating.connectionRules = rules;
        printf("connectionRules after empty set: %s\n", evaluating.connectionRules ? "set" : "nil");
        printf("connectionRules count: %lu\n", (unsigned long)evaluating.connectionRules.count);
        evaluating.connectionRules = nil;
        printf("connectionRules after nil: %s\n", evaluating.connectionRules ? "set" : "nil");

        NEOnDemandRule *baseRule = [[NEOnDemandRule alloc] init];
        printf("base action: %ld\n", (long)baseRule.action);
        printf("base interfaceTypeMatch: %ld\n", (long)baseRule.interfaceTypeMatch);

        NEOnDemandRuleConnect *a = [[NEOnDemandRuleConnect alloc] init];
        NEOnDemandRuleConnect *b = [[NEOnDemandRuleConnect alloc] init];
        NEOnDemandRuleDisconnect *d = [[NEOnDemandRuleDisconnect alloc] init];
        printf("empty connect equals empty connect: %d\n", [a isEqual:b]);
        printf("empty connect hash equal: %d\n", [a hash] == [b hash]);
        printf("empty connect equals empty disconnect: %d\n", [a isEqual:d]);
        printf("connect equals a string: %d\n", [a isEqual:@"x"]);
        printf("connect equals nil: %d\n", [a isEqual:nil]);
        a.SSIDMatch = @[@"One"];
        printf("connect with SSID equals empty: %d\n", [a isEqual:b]);
        b.SSIDMatch = @[@"One"];
        printf("connect with same SSID equals: %d\n", [a isEqual:b]);
        printf("connect with same SSID hash equal: %d\n", [a hash] == [b hash]);
        b.probeURL = [NSURL URLWithString:@"https://x.example/"];
        printf("differs by probeURL: %d\n", [a isEqual:b]);
        b.probeURL = nil;
        b.interfaceTypeMatch = NEOnDemandRuleInterfaceTypeWiFi;
        printf("differs by interfaceTypeMatch: %d\n", [a isEqual:b]);
        printf("interfaceTypeMatch zero vs WiFi, base copy: %ld\n", (long)[[b copy] interfaceTypeMatch]);
        NEOnDemandRuleConnect *disc = [[NEOnDemandRuleDisconnect alloc] init];
        disc.DNSSearchDomainMatch = @[@"corp"];
        NEOnDemandRule *discCopy = [disc copy];
        printf("disconnect copy class: %s\n", class_name([discCopy class]).UTF8String);
        printf("disconnect copy action: %ld\n", (long)discCopy.action);

        NEOnDemandRuleEvaluateConnection *withRules = [[NEOnDemandRuleEvaluateConnection alloc] init];
        NEEvaluateConnectionRule *ruleOne = [[NEEvaluateConnectionRule alloc] initWithMatchDomains:@[@"a.example"] andAction:NEEvaluateConnectionRuleActionConnectIfNeeded];
        NEEvaluateConnectionRule *ruleTwo = [[NEEvaluateConnectionRule alloc] initWithMatchDomains:@[@"b.example"] andAction:NEEvaluateConnectionRuleActionNeverConnect];
        NSMutableArray *rulesMutable = [NSMutableArray arrayWithObjects:ruleOne, ruleTwo, nil];
        withRules.connectionRules = rulesMutable;
        [rulesMutable removeAllObjects];
        printf("connectionRules after source emptied: %lu\n", (unsigned long)withRules.connectionRules.count);
        NEOnDemandRuleEvaluateConnection *withRulesCopy = [withRules copy];
        printf("evaluate copy keeps rules: %lu\n", (unsigned long)withRulesCopy.connectionRules.count);
        printf("evaluate copy rule class: %s\n", class_name([withRulesCopy.connectionRules.firstObject class]).UTF8String);
        printf("evaluate copy action: %ld\n", (long)withRulesCopy.action);

        NEEvaluateConnectionRule *defaults = [[NEEvaluateConnectionRule alloc] initWithMatchDomains:@[@"c.example", @"d.example"] andAction:NEEvaluateConnectionRuleActionNeverConnect];
        printf("rule class: %s\n", class_name([defaults class]).UTF8String);
        printf("rule action: %ld\n", (long)defaults.action);
        printf("rule matchDomains: %s\n", describe_array(defaults.matchDomains));
        printf("rule useDNSServers default: %s\n", describe_array(defaults.useDNSServers));
        printf("rule probeURL default: %s\n", describe_url(defaults.probeURL));
        printf("rule supportsSecureCoding: %d\n", [NEEvaluateConnectionRule supportsSecureCoding]);
        NSMutableArray *matchSource = [NSMutableArray arrayWithObject:@"e.example"];
        NEEvaluateConnectionRule *copyFrom = [[NEEvaluateConnectionRule alloc] initWithMatchDomains:matchSource andAction:NEEvaluateConnectionRuleActionConnectIfNeeded];
        [matchSource addObject:@"f.example"];
        printf("matchDomains after source change: %s\n", describe_array(copyFrom.matchDomains));
        defaults.useDNSServers = @[@"9.9.9.9"];
        defaults.probeURL = [NSURL URLWithString:@"https://probe.example/rule"];
        NEEvaluateConnectionRule *ruleCopy = [defaults copy];
        printf("rule copy class: %s\n", class_name([ruleCopy class]).UTF8String);
        printf("rule copy action: %ld\n", (long)ruleCopy.action);
        printf("rule copy matchDomains: %s\n", describe_array(ruleCopy.matchDomains));
        printf("rule copy useDNSServers: %s\n", describe_array(ruleCopy.useDNSServers));
        printf("rule copy probeURL: %s\n", describe_url(ruleCopy.probeURL));
        printf("rule copy isEqual: %d\n", [ruleCopy isEqual:defaults]);
        printf("rule differs by action: %d\n", [[[NEEvaluateConnectionRule alloc] initWithMatchDomains:@[@"c.example", @"d.example"] andAction:NEEvaluateConnectionRuleActionConnectIfNeeded] isEqual:defaults]);
        NSData *ruleData = [NSKeyedArchiver archivedDataWithRootObject:defaults];
        NEEvaluateConnectionRule *ruleRestored = [NSKeyedUnarchiver unarchivedObjectOfClass:[NEEvaluateConnectionRule class] fromData:ruleData error:NULL];
        printf("rule decoded class: %s\n", ruleRestored ? class_name([ruleRestored class]).UTF8String : "nil");
        printf("rule decoded action: %ld\n", ruleRestored ? (long)ruleRestored.action : -1L);
        printf("rule decoded matchDomains: %s\n", ruleRestored ? describe_array(ruleRestored.matchDomains) : "nil");
        printf("rule decoded useDNSServers: %s\n", ruleRestored ? describe_array(ruleRestored.useDNSServers) : "nil");
        printf("rule decoded probeURL: %s\n", ruleRestored ? describe_url(ruleRestored.probeURL) : "nil");
        printf("rule decoded isEqual original: %d\n", [ruleRestored isEqual:defaults]);
        report_raise(@"rule plain init", ^{
            NEEvaluateConnectionRule *plain = [[NEEvaluateConnectionRule alloc] init];
            printf("rule plain init result: %s\n", plain ? class_name([plain class]).UTF8String : "nil");
            printf("rule plain init action: %ld\n", (long)plain.action);
            printf("rule plain init matchDomains: %s\n", describe_array(plain.matchDomains));
            printf("rule plain init useDNSServers: %s\n", describe_array(plain.useDNSServers));
        });
        report_raise(@"rule nil domains", ^{
            NEEvaluateConnectionRule *nilDomains = [[NEEvaluateConnectionRule alloc] initWithMatchDomains:nil andAction:NEEvaluateConnectionRuleActionConnectIfNeeded];
            printf("rule nil domains result: %s\n", nilDomains ? "object" : "nil");
            printf("rule nil domains matchDomains: %s\n", describe_array(nilDomains.matchDomains));
        });
        report_raise(@"rule nil action arg", ^{
            NEEvaluateConnectionRule *zero = [[NEEvaluateConnectionRule alloc] initWithMatchDomains:@[@"g.example"] andAction:0];
            printf("rule zero action result: %ld\n", zero ? (long)zero.action : -1L);
        });
    }
    return 0;
}
