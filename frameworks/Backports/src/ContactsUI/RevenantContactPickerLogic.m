#import "RevenantContactPickerLogic.h"

@implementation RevenantContactPickerRow

@synthesize title = _title, detail = _detail, enabled = _enabled, object = _object;

@end

@implementation RevenantContactPickerLogic

+ (BOOL)object:(id)object satisfies:(NSPredicate *)predicate
{
    return predicate == nil || [predicate evaluateWithObject:object];
}

+ (BOOL)contactIsEnabled:(CNContact *)contact predicate:(NSPredicate *)predicate
{
    return [self object:contact satisfies:predicate];
}

+ (BOOL)contactSelectionReturnsContact:(CNContact *)contact predicate:(NSPredicate *)predicate
{
    return predicate != nil && [predicate evaluateWithObject:contact];
}

+ (BOOL)propertySelectionReturnsProperty:(id)property predicate:(NSPredicate *)predicate
{
    return [self object:property satisfies:predicate];
}

+ (NSArray<NSDictionary *> *)propertiesOfContact:(CNContact *)contact forKeys:(NSArray<NSString *> *)keys
{
    NSMutableArray *properties = [NSMutableArray array];
    for (NSString *key in keys) {
        id value = [contact valueForKey:key];
        if ([value isKindOfClass:[NSArray class]]) {
            for (CNLabeledValue *labeled in value) {
                if (!labeled.value)
                    continue;
                NSMutableDictionary *property = [NSMutableDictionary dictionaryWithObjectsAndKeys:key, @"key", labeled.value, @"value", nil];
                if (labeled.identifier)
                    property[@"identifier"] = labeled.identifier;
                if (labeled.label)
                    property[@"label"] = labeled.label;
                [properties addObject:property];
            }
        } else if (value && !([value isKindOfClass:[NSString class]] && [value length] == 0)) {
            [properties addObject:@{@"key": key, @"value": value}];
        }
    }
    return properties;
}

@end
