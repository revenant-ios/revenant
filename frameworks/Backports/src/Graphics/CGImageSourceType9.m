#include "../revenant_image_type.h"
#import <ImageIO/ImageIO.h>
#include <dispatch/dispatch.h>
#include <dlfcn.h>

CGImageRef CGImageSourceCreateImageAtIndex(CGImageSourceRef source, size_t index, CFDictionaryRef options)
{
    static __typeof__(&CGImageSourceCreateImageAtIndex) system;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        system = (__typeof__(&CGImageSourceCreateImageAtIndex))dlsym(dlopen("/System/Library/Frameworks/ImageIO.framework/ImageIO", RTLD_NOW),
                                                                     "CGImageSourceCreateImageAtIndex");
    });
    return revenant_image_of_type(system(source, index, options), CGImageSourceGetType(source));
}
