#include "../revenant_impl.h"
#import <Foundation/Foundation.h>
#import "RevenantResourceValues.h"

Boolean CFURLCopyResourcePropertyForKey(CFURLRef url, CFStringRef key, void *value, CFErrorRef *error)
{
    NSURL *URL = (__bridge NSURL *)url;
    if (!URL.isFileURL || !revenant_resource_is_local((__bridge NSString *)key))
        return revenant_original_copy_property(url, key, value, error);
    id answer = nil;
    NSError *failure = nil;
    if (!revenant_resource_value(URL, (__bridge NSString *)key, &answer, &failure)) {
        if (error)
            *error = (__bridge_retained CFErrorRef)failure;
        return false;
    }
    if (value)
        *(CFTypeRef *)value = answer ? CFBridgingRetain(answer) : NULL;
    return true;
}

CFDictionaryRef CFURLCopyResourcePropertiesForKeys(CFURLRef url, CFArrayRef keys, CFErrorRef *error)
{
    NSURL *URL = (__bridge NSURL *)url;
    NSArray *list = (__bridge NSArray *)keys;
    BOOL local = NO;
    for (NSString *key in list) {
        if (revenant_resource_is_local(key)) {
            local = YES;
            break;
        }
    }
    if (!URL.isFileURL || !local)
        return revenant_original_copy_properties(url, keys, error);
    NSMutableArray *others = [NSMutableArray array];
    NSMutableArray *ours = [NSMutableArray array];
    for (NSString *key in list)
        [revenant_resource_is_local(key) ? ours : others addObject:key];
    NSMutableDictionary *values = [NSMutableDictionary dictionaryWithCapacity:list.count];
    if (others.count) {
        CFDictionaryRef base = revenant_original_copy_properties(url, (__bridge CFArrayRef)others, error);
        if (!base)
            return NULL;
        [values addEntriesFromDictionary:(__bridge NSDictionary *)base];
        CFRelease(base);
    }
    for (NSString *key in ours) {
        id value = nil;
        NSError *failure = nil;
        if (!revenant_resource_value(URL, key, &value, &failure)) {
            if (error)
                *error = (__bridge_retained CFErrorRef)failure;
            return NULL;
        }
        if (value)
            values[key] = value;
    }
    return (__bridge_retained CFDictionaryRef)values;
}
