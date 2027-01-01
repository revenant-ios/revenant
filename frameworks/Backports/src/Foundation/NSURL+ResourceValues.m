#import "RevenantResourceValues.h"
#import <objc/runtime.h>
#include "../setup.h"

static BOOL (*revenant_get_one)(id, SEL, id *, id, NSError **);
static NSDictionary *(*revenant_get_many)(id, SEL, NSArray *, NSError **);
static BOOL (*revenant_set_one)(id, SEL, id, id, NSError **);
static BOOL (*revenant_set_many)(id, SEL, NSDictionary *, NSError **);

static BOOL revenant_get_one_hook(NSURL *URL, SEL selector, id *value, NSString *key, NSError **error)
{
    if (!revenant_resource_is_local(key) || !URL.isFileURL)
        return revenant_get_one(URL, selector, value, key, error);
    return revenant_resource_value(URL, key, value, error);
}

static NSDictionary *revenant_get_many_hook(NSURL *URL, SEL selector, NSArray *keys, NSError **error)
{
    BOOL local = NO;
    for (NSString *key in keys) {
        if (revenant_resource_is_local(key)) {
            local = YES;
            break;
        }
    }
    if (!local || !URL.isFileURL)
        return revenant_get_many(URL, selector, keys, error);
    NSMutableArray *others = [NSMutableArray array];
    NSMutableArray *ours = [NSMutableArray array];
    for (NSString *key in keys)
        [revenant_resource_is_local(key) ? ours : others addObject:key];
    NSMutableDictionary *values = [NSMutableDictionary dictionaryWithCapacity:keys.count];
    if (others.count) {
        NSDictionary *base = revenant_get_many(URL, selector, others, error);
        if (!base)
            return nil;
        [values addEntriesFromDictionary:base];
    }
    for (NSString *key in ours) {
        id value = nil;
        if (!revenant_resource_value(URL, key, &value, error))
            return nil;
        if (value)
            values[key] = value;
    }
    return values;
}

static BOOL revenant_set_one_hook(NSURL *URL, SEL selector, id value, NSString *key, NSError **error)
{
    if (!revenant_resource_is_settable(key) || !URL.isFileURL)
        return revenant_set_one(URL, selector, value, key, error);
    return revenant_resource_set_value(URL, key, value, error);
}

static BOOL revenant_set_many_hook(NSURL *URL, SEL selector, NSDictionary *keyedValues, NSError **error)
{
    if (!URL.isFileURL)
        return revenant_set_many(URL, selector, keyedValues, error);
    NSMutableDictionary *others = [NSMutableDictionary dictionary];
    for (NSString *key in keyedValues) {
        if (!revenant_resource_is_settable(key)) {
            others[key] = keyedValues[key];
            continue;
        }
        if (!revenant_resource_set_value(URL, key, keyedValues[key], error))
            return NO;
    }
    return others.count ? revenant_set_many(URL, selector, others, error) : YES;
}

static void revenant_replace(Class cls, SEL selector, IMP replacement, IMP *original)
{
    Method method = class_getInstanceMethod(cls, selector);
    if (!method)
        return;
    *original = method_getImplementation(method);
    class_replaceMethod(cls, selector, replacement, method_getTypeEncoding(method));
}

REVENANT_SETUP(load, revenant_install_resource_values)
{
    Class cls = [NSURL class];
    IMP original = NULL;
    revenant_replace(cls, @selector(getResourceValue:forKey:error:), (IMP)revenant_get_one_hook, &original);
    revenant_get_one = (BOOL (*)(id, SEL, id *, id, NSError **))original;
    revenant_replace(cls, @selector(resourceValuesForKeys:error:), (IMP)revenant_get_many_hook, &original);
    revenant_get_many = (NSDictionary *(*)(id, SEL, NSArray *, NSError **))original;
    revenant_replace(cls, @selector(setResourceValue:forKey:error:), (IMP)revenant_set_one_hook, &original);
    revenant_set_one = (BOOL (*)(id, SEL, id, id, NSError **))original;
    revenant_replace(cls, @selector(setResourceValues:error:), (IMP)revenant_set_many_hook, &original);
    revenant_set_many = (BOOL (*)(id, SEL, NSDictionary *, NSError **))original;
}
