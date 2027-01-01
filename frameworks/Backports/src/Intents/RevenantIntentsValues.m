#import <Intents/Intents.h>
#import "coding/RevenantCoding.h"

static NSString *revenant_ride_driver_name(NSPersonNameComponents *components)
{
    NSMutableArray *parts = [NSMutableArray array];
    if (components.givenName.length) {
        [parts addObject:components.givenName];
    }
    if (components.familyName.length) {
        [parts addObject:components.familyName];
    }
    return parts.count ? [parts componentsJoinedByString:@" "] : nil;
}

@implementation INDateComponentsRange {
    NSDateComponents *_startDateComponents;
    NSDateComponents *_endDateComponents;
    INRecurrenceRule *_recurrenceRule;
}

@synthesize startDateComponents = _startDateComponents;
@synthesize endDateComponents = _endDateComponents;
@synthesize recurrenceRule = _recurrenceRule;

+ (BOOL)supportsSecureCoding
{
    return YES;
}

- (instancetype)initWithStartDateComponents:(NSDateComponents *)startDateComponents endDateComponents:(NSDateComponents *)endDateComponents
{
    return [self initWithStartDateComponents:startDateComponents endDateComponents:endDateComponents recurrenceRule:nil];
}

- (instancetype)initWithStartDateComponents:(NSDateComponents *)startDateComponents endDateComponents:(NSDateComponents *)endDateComponents
                             recurrenceRule:(INRecurrenceRule *)recurrenceRule
{
    if ((self = [super init])) {
        _startDateComponents = [startDateComponents copy];
        _endDateComponents = [endDateComponents copy];
        _recurrenceRule = [recurrenceRule copy];
    }
    return self;
}

- (id)copyWithZone:(NSZone *)zone
{
    INDateComponentsRange *copy = [[[self class] allocWithZone:zone] initWithStartDateComponents:nil endDateComponents:nil recurrenceRule:nil];
    revenant_intents_copy(copy, self);
    return copy;
}

- (void)encodeWithCoder:(NSCoder *)coder
{
    revenant_intents_encode(self, coder);
}

- (instancetype)initWithCoder:(NSCoder *)coder
{
    if ((self = [super init])) {
        revenant_intents_decode(self, coder);
    }
    return self;
}

- (BOOL)isEqual:(id)object
{
    if (object == self) {
        return YES;
    }
    if (![object isKindOfClass:[INDateComponentsRange class]]) {
        return NO;
    }
    return revenant_intents_equal(self, object, [INDateComponentsRange class]);
}

- (NSUInteger)hash
{
    return revenant_intents_hash(self, [INDateComponentsRange class]);
}

@end

@implementation INRideDriver {
    NSString *_rating;
    NSString *_phoneNumber;
}

@synthesize rating = _rating;
@synthesize phoneNumber = _phoneNumber;

+ (BOOL)supportsSecureCoding
{
    return YES;
}

- (instancetype)initWithPhoneNumber:(NSString *)phoneNumber nameComponents:(NSPersonNameComponents *)nameComponents
                        displayName:(NSString *)displayName image:(INImage *)image rating:(NSString *)rating
{
    INPersonHandle *handle = [[INPersonHandle alloc] initWithValue:phoneNumber type:INPersonHandleTypePhoneNumber];
    NSString *name = displayName ?: phoneNumber;
    if ((self = [self initWithPersonHandle:handle nameComponents:nameComponents displayName:name image:image
                         contactIdentifier:nil customIdentifier:nil])) {
        _rating = [rating copy];
        _phoneNumber = [phoneNumber copy];
    }
    return self;
}

- (instancetype)initWithHandle:(NSString *)handle displayName:(NSString *)displayName image:(INImage *)image rating:(NSString *)rating
                   phoneNumber:(NSString *)phoneNumber
{
    INPersonHandle *personHandle = [[INPersonHandle alloc] initWithValue:handle type:INPersonHandleTypeUnknown];
    NSString *name = displayName ?: (handle ?: @"");
    if ((self = [self initWithPersonHandle:personHandle nameComponents:nil displayName:name image:image contactIdentifier:nil
                          customIdentifier:nil])) {
        _rating = [rating copy];
        _phoneNumber = [phoneNumber copy];
    }
    return self;
}

- (instancetype)initWithHandle:(NSString *)handle nameComponents:(NSPersonNameComponents *)nameComponents image:(INImage *)image
                        rating:(NSString *)rating phoneNumber:(NSString *)phoneNumber
{
    INPersonHandle *personHandle = [[INPersonHandle alloc] initWithValue:handle type:INPersonHandleTypeUnknown];
    NSString *name = revenant_ride_driver_name(nameComponents) ?: (handle ?: @"");
    if ((self = [self initWithPersonHandle:personHandle nameComponents:nameComponents displayName:name image:image contactIdentifier:nil
                          customIdentifier:nil])) {
        _rating = [rating copy];
        _phoneNumber = [phoneNumber copy];
    }
    return self;
}

- (id)copyWithZone:(NSZone *)zone
{
    INRideDriver *copy = [[[self class] allocWithZone:zone] initWithPhoneNumber:_phoneNumber nameComponents:nil displayName:nil image:nil rating:_rating];
    revenant_intents_copy(copy, self);
    return copy;
}

- (void)encodeWithCoder:(NSCoder *)coder
{
    [super encodeWithCoder:coder];
    [coder encodeObject:_rating forKey:@"INRideDriver.rating"];
    [coder encodeObject:_phoneNumber forKey:@"INRideDriver.phoneNumber"];
}

- (instancetype)initWithCoder:(NSCoder *)coder
{
    if ((self = [super initWithCoder:coder])) {
        _rating = [coder decodeObjectOfClass:[NSString class] forKey:@"INRideDriver.rating"];
        _phoneNumber = [coder decodeObjectOfClass:[NSString class] forKey:@"INRideDriver.phoneNumber"];
    }
    return self;
}

- (BOOL)isEqual:(id)object
{
    if (object == self) {
        return YES;
    }
    if (![object isKindOfClass:[INRideDriver class]]) {
        return NO;
    }
    INRideDriver *other = object;
    return [super isEqual:object] && (_rating == other->_rating || [_rating isEqualToString:other->_rating])
        && (_phoneNumber == other->_phoneNumber || [_phoneNumber isEqualToString:other->_phoneNumber]);
}

- (NSUInteger)hash
{
    return [super hash] ^ _rating.hash ^ _phoneNumber.hash;
}

@end
