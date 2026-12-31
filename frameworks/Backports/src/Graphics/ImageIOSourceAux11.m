#include "../revenant_impl.h"
#import <Foundation/Foundation.h>
#import <ImageIO/ImageIO.h>

static volatile int32_t RevenantAllowableTypesSet;

size_t BACKPORT_IMPL(CGImageSourceGetPrimaryImageIndex)(CGImageSourceRef source)
{
    return 0;
}

CFDictionaryRef BACKPORT_IMPL(CGImageSourceCopyAuxiliaryDataInfoAtIndex)(CGImageSourceRef source, size_t index, CFStringRef auxiliaryImageDataType)
{
    return NULL;
}

OSStatus BACKPORT_IMPL(CGImageSourceSetAllowableTypes)(CFArrayRef allowableTypes)
{
    if (!__sync_bool_compare_and_swap(&RevenantAllowableTypesSet, 0, 1))
        return -50;
    return noErr;
}
