#ifndef REVENANT_IMAGE_TYPE_H
#define REVENANT_IMAGE_TYPE_H

#import <CoreGraphics/CoreGraphics.h>
#import <Foundation/Foundation.h>
#include <objc/runtime.h>

static inline CFStringRef revenant_image_type(CGImageRef image)
{
    return image ? (__bridge CFStringRef)objc_getAssociatedObject((__bridge id)image, sel_registerName("revenant_imageType")) : NULL;
}

static inline CGImageRef revenant_image_of_type(CGImageRef image, CFStringRef type)
{
    if (image && type)
        objc_setAssociatedObject((__bridge id)image, sel_registerName("revenant_imageType"), (__bridge id)type, OBJC_ASSOCIATION_COPY);
    return image;
}

#endif
