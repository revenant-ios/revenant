#import <Foundation/Foundation.h>
#import "RevenantResourceValues.h"

@implementation NSURL (RevenantResourceValueCache)

- (void)removeCachedResourceValueForKey:(NSString *)key
{
    revenant_resource_remove_temporary(self, key);
    CFURLClearResourcePropertyCacheForKey((__bridge CFURLRef)self, (__bridge CFStringRef)key);
}

- (void)removeAllCachedResourceValues
{
    revenant_resource_remove_temporary(self, nil);
    CFURLClearResourcePropertyCache((__bridge CFURLRef)self);
}

- (void)setTemporaryResourceValue:(id)value forKey:(NSString *)key
{
    revenant_resource_set_temporary(self, key, value);
    CFURLSetTemporaryResourcePropertyForKey((__bridge CFURLRef)self, (__bridge CFStringRef)key, value ? (__bridge CFTypeRef)value : kCFNull);
}

@end
