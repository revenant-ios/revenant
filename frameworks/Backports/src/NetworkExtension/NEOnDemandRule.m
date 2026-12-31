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

static BOOL revenant_same_value(id first, id second)
{
    return first == second || [first isEqual:second];
}

@interface NEOnDemandRule (RevenantInitialization)
- (instancetype)initWithAction:(NEOnDemandRuleAction)action;
@end

@implementation NEOnDemandRule {
    NEOnDemandRuleAction _action;
    NSArray<NSString *> *_DNSSearchDomainMatch;
    NSArray<NSString *> *_DNSServerAddressMatch;
    NEOnDemandRuleInterfaceType _interfaceTypeMatch;
    NSArray<NSString *> *_SSIDMatch;
    NSURL *_probeURL;
}

- (instancetype)init
{
    return [self initWithAction:0];
}

- (instancetype)initWithAction:(NEOnDemandRuleAction)action
{
    if ((self = [super init])) {
        _action = action;
    }
    return self;
}

- (NEOnDemandRuleAction)action { return _action; }

- (NSArray<NSString *> *)DNSSearchDomainMatch { return _DNSSearchDomainMatch; }
- (void)setDNSSearchDomainMatch:(NSArray<NSString *> *)domains { _DNSSearchDomainMatch = [domains copy]; }

- (NSArray<NSString *> *)DNSServerAddressMatch { return _DNSServerAddressMatch; }
- (void)setDNSServerAddressMatch:(NSArray<NSString *> *)addresses { _DNSServerAddressMatch = [addresses copy]; }

- (NEOnDemandRuleInterfaceType)interfaceTypeMatch { return _interfaceTypeMatch; }
- (void)setInterfaceTypeMatch:(NEOnDemandRuleInterfaceType)type { _interfaceTypeMatch = type; }

- (NSArray<NSString *> *)SSIDMatch { return _SSIDMatch; }
- (void)setSSIDMatch:(NSArray<NSString *> *)SSIDs { _SSIDMatch = [SSIDs copy]; }

- (NSURL *)probeURL { return _probeURL; }
- (void)setProbeURL:(NSURL *)URL { _probeURL = [URL copy]; }

- (id)copyWithZone:(NSZone *)zone
{
    NEOnDemandRule *copy = [[[self class] allocWithZone:zone] init];
    copy->_DNSSearchDomainMatch = [_DNSSearchDomainMatch copy];
    copy->_DNSServerAddressMatch = [_DNSServerAddressMatch copy];
    copy->_interfaceTypeMatch = _interfaceTypeMatch;
    copy->_SSIDMatch = [_SSIDMatch copy];
    copy->_probeURL = [_probeURL copy];
    return copy;
}

- (BOOL)isEqual:(id)object
{
    if (object == self) {
        return YES;
    }
    if (![object isMemberOfClass:[self class]]) {
        return NO;
    }
    NEOnDemandRule *other = object;
    return _action == other->_action
        && revenant_same_value(_DNSSearchDomainMatch, other->_DNSSearchDomainMatch)
        && revenant_same_value(_DNSServerAddressMatch, other->_DNSServerAddressMatch)
        && _interfaceTypeMatch == other->_interfaceTypeMatch
        && revenant_same_value(_SSIDMatch, other->_SSIDMatch)
        && revenant_same_value(_probeURL, other->_probeURL);
}

- (instancetype)initWithCoder:(NSCoder *)coder
{
    if ((self = [self init])) {
        NSSet *strings = [NSSet setWithObjects:[NSArray class], [NSString class], nil];
        _DNSSearchDomainMatch = [[coder decodeObjectOfClasses:strings forKey:@"DNSSearchDomainMatch"] copy];
        _DNSServerAddressMatch = [[coder decodeObjectOfClasses:strings forKey:@"DNSServerAddressMatch"] copy];
        _interfaceTypeMatch = [coder decodeIntegerForKey:@"interfaceTypeMatch"];
        _SSIDMatch = [[coder decodeObjectOfClasses:strings forKey:@"SSIDMatch"] copy];
        _probeURL = [[coder decodeObjectOfClass:[NSURL class] forKey:@"probeURL"] copy];
    }
    return self;
}

- (void)encodeWithCoder:(NSCoder *)coder
{
    [coder encodeObject:_DNSSearchDomainMatch forKey:@"DNSSearchDomainMatch"];
    [coder encodeObject:_DNSServerAddressMatch forKey:@"DNSServerAddressMatch"];
    [coder encodeInteger:_interfaceTypeMatch forKey:@"interfaceTypeMatch"];
    [coder encodeObject:_SSIDMatch forKey:@"SSIDMatch"];
    [coder encodeObject:_probeURL forKey:@"probeURL"];
}

+ (BOOL)supportsSecureCoding { return YES; }

@end

@implementation NEOnDemandRuleConnect

- (instancetype)init
{
    return [self initWithAction:NEOnDemandRuleActionConnect];
}

@end

@implementation NEOnDemandRuleDisconnect

- (instancetype)init
{
    return [self initWithAction:NEOnDemandRuleActionDisconnect];
}

@end

@implementation NEOnDemandRuleIgnore

- (instancetype)init
{
    return [self initWithAction:NEOnDemandRuleActionIgnore];
}

@end

@implementation NEOnDemandRuleEvaluateConnection {
    NSArray<NEEvaluateConnectionRule *> *_connectionRules;
}

- (instancetype)init
{
    return [self initWithAction:NEOnDemandRuleActionEvaluateConnection];
}

- (NSArray<NEEvaluateConnectionRule *> *)connectionRules { return _connectionRules; }
- (void)setConnectionRules:(NSArray<NEEvaluateConnectionRule *> *)rules { _connectionRules = [rules copy]; }

- (id)copyWithZone:(NSZone *)zone
{
    NEOnDemandRuleEvaluateConnection *copy = [super copyWithZone:zone];
    copy->_connectionRules = [_connectionRules copy];
    return copy;
}

- (BOOL)isEqual:(id)object
{
    return [super isEqual:object] && revenant_same_value(_connectionRules, ((NEOnDemandRuleEvaluateConnection *)object)->_connectionRules);
}

- (instancetype)initWithCoder:(NSCoder *)coder
{
    if ((self = [super initWithCoder:coder])) {
        _connectionRules = [[coder decodeObjectOfClasses:[NSSet setWithObjects:[NSArray class], [NEEvaluateConnectionRule class], nil] forKey:@"connectionRules"] copy];
    }
    return self;
}

- (void)encodeWithCoder:(NSCoder *)coder
{
    [super encodeWithCoder:coder];
    [coder encodeObject:_connectionRules forKey:@"connectionRules"];
}

+ (BOOL)supportsSecureCoding { return YES; }

@end

@implementation NEEvaluateConnectionRule {
    NSArray<NSString *> *_matchDomains;
    NEEvaluateConnectionRuleAction _action;
    NSArray<NSString *> *_useDNSServers;
    NSURL *_probeURL;
}

- (instancetype)initWithMatchDomains:(NSArray<NSString *> *)domains andAction:(NEEvaluateConnectionRuleAction)action
{
    if ((self = [super init])) {
        _matchDomains = [domains copy];
        _action = action;
    }
    return self;
}

- (NEEvaluateConnectionRuleAction)action { return _action; }
- (NSArray<NSString *> *)matchDomains { return _matchDomains; }

- (NSArray<NSString *> *)useDNSServers { return _useDNSServers; }
- (void)setUseDNSServers:(NSArray<NSString *> *)servers { _useDNSServers = [servers copy]; }

- (NSURL *)probeURL { return _probeURL; }
- (void)setProbeURL:(NSURL *)URL { _probeURL = [URL copy]; }

- (id)copyWithZone:(NSZone *)zone
{
    NEEvaluateConnectionRule *copy = [[[self class] allocWithZone:zone] initWithMatchDomains:_matchDomains andAction:_action];
    copy->_useDNSServers = [_useDNSServers copy];
    copy->_probeURL = [_probeURL copy];
    return copy;
}

- (BOOL)isEqual:(id)object
{
    if (object == self) {
        return YES;
    }
    if (![object isMemberOfClass:[self class]]) {
        return NO;
    }
    NEEvaluateConnectionRule *other = object;
    return _action == other->_action
        && revenant_same_value(_matchDomains, other->_matchDomains)
        && revenant_same_value(_useDNSServers, other->_useDNSServers)
        && revenant_same_value(_probeURL, other->_probeURL);
}

- (instancetype)initWithCoder:(NSCoder *)coder
{
    if ((self = [super init])) {
        NSSet *strings = [NSSet setWithObjects:[NSArray class], [NSString class], nil];
        _matchDomains = [[coder decodeObjectOfClasses:strings forKey:@"matchDomains"] copy];
        _action = [coder decodeIntegerForKey:@"action"];
        _useDNSServers = [[coder decodeObjectOfClasses:strings forKey:@"useDNSServers"] copy];
        _probeURL = [[coder decodeObjectOfClass:[NSURL class] forKey:@"probeURL"] copy];
    }
    return self;
}

- (void)encodeWithCoder:(NSCoder *)coder
{
    [coder encodeObject:_matchDomains forKey:@"matchDomains"];
    [coder encodeInteger:_action forKey:@"action"];
    [coder encodeObject:_useDNSServers forKey:@"useDNSServers"];
    [coder encodeObject:_probeURL forKey:@"probeURL"];
}

+ (BOOL)supportsSecureCoding { return YES; }

@end
