#import "RevenantMCPrivate.h"
#import <MultipeerConnectivity/MCPeerID.h>

@implementation MCPeerID {
    NSString *_displayName;
    NSString *_identifier;
}

- (instancetype)init
{
    [NSException raise:NSInvalidArgumentException format:@"MCPeerID needs a display name: use initWithDisplayName:"];
    return nil;
}

- (instancetype)initWithDisplayName:(NSString *)myDisplayName
{
    if (myDisplayName == nil) {
        [NSException raise:NSInvalidArgumentException format:@"The display name of an MCPeerID cannot be nil"];
    }
    NSUInteger length = [myDisplayName lengthOfBytesUsingEncoding:NSUTF8StringEncoding];
    if (length < 1 || length > 63) {
        [NSException raise:NSInvalidArgumentException format:@"The display name of an MCPeerID must be from 1 to 63 UTF-8 bytes, not %lu", (unsigned long)length];
    }
    if ((self = [super init])) {
        _displayName = [myDisplayName copy];
        _identifier = [[[NSUUID UUID] UUIDString] copy];
    }
    return self;
}

- (instancetype)initWithRevenantDisplayName:(NSString *)displayName identifier:(NSString *)identifier
{
    if ((self = [self initWithDisplayName:displayName])) {
        _identifier = [identifier copy];
    }
    return self;
}

- (NSString *)revenantIdentifier
{
    return _identifier;
}

- (NSString *)displayName
{
    return _displayName;
}

- (BOOL)isEqual:(id)object
{
    if (object == self) {
        return YES;
    }
    if (![object isKindOfClass:[MCPeerID class]]) {
        return NO;
    }
    return [_identifier isEqualToString:((MCPeerID *)object)->_identifier];
}

- (NSUInteger)hash
{
    return _identifier.hash;
}

- (id)copyWithZone:(NSZone *)zone
{
    return self;
}

- (instancetype)initWithCoder:(NSCoder *)coder
{
    if ((self = [super init])) {
        _displayName = [[coder decodeObjectOfClass:[NSString class] forKey:@"displayName"] copy];
        _identifier = [[coder decodeObjectOfClass:[NSString class] forKey:@"identifier"] copy];
    }
    return self;
}

- (void)encodeWithCoder:(NSCoder *)coder
{
    [coder encodeObject:_displayName forKey:@"displayName"];
    [coder encodeObject:_identifier forKey:@"identifier"];
}

+ (BOOL)supportsSecureCoding { return YES; }

@end
