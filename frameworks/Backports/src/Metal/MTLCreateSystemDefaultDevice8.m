#include "../revenant_impl.h"
#import "RevenantMetal.h"

BACKPORT_RETAINED id<MTLDevice> BACKPORT_IMPL(MTLCreateSystemDefaultDevice)(void)
{
    return [RevenantMetalDevice shared];
}
