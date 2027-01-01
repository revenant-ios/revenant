#include "../revenant_impl.h"
#import <Foundation/Foundation.h>
#include "../setup.h"

__attribute__((visibility("default"))) void *BACKPORT_IMPL(__NSArray0__);
__attribute__((visibility("default"))) void *BACKPORT_IMPL(__NSDictionary0__);

REVENANT_SETUP(start, revenant_empty_collections)
{
    BACKPORT_IMPL(__NSArray0__) = (void *)CFRetain((__bridge CFTypeRef)[NSArray array]);
    BACKPORT_IMPL(__NSDictionary0__) = (void *)CFRetain((__bridge CFTypeRef)[NSDictionary dictionary]);
}
