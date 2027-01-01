#include "../revenant_impl.h"
#import <Foundation/Foundation.h>
#import <ImageIO/ImageIO.h>
#import "RevenantImageIOMetadata.h"

void BACKPORT_IMPL(CGImageDestinationAddImageAndMetadata)(CGImageDestinationRef idst, CGImageRef image, CGImageMetadataRef metadata, CFDictionaryRef options)
{
    NSMutableDictionary *properties = [NSMutableDictionary dictionary];
    if (metadata)
        [properties addEntriesFromDictionary:RevenantMetadataImageProperties(metadata)];
    if (options)
        [properties addEntriesFromDictionary:(__bridge NSDictionary *)options];
    CGImageDestinationAddImage(idst, image, (__bridge CFDictionaryRef)properties);
}

bool BACKPORT_IMPL(CGImageDestinationCopyImageSource)(CGImageDestinationRef idst, CGImageSourceRef isrc, CFDictionaryRef options, CFErrorRef *err)
{
    NSMutableDictionary *properties = [NSMutableDictionary dictionary];
    CGImageMetadataRef metadata = options ? (CGImageMetadataRef)CFDictionaryGetValue(options, kCGImageDestinationMetadata) : NULL;
    if (metadata)
        [properties addEntriesFromDictionary:RevenantMetadataImageProperties(metadata)];
    if (options) {
        NSDictionary *others = (__bridge NSDictionary *)options;
        for (id key in others) {
            if ([key isEqual:(__bridge NSString *)kCGImageDestinationMetadata] || [key isEqual:(__bridge NSString *)kCGImageDestinationMergeMetadata]
                || [key isEqual:(__bridge NSString *)kCGImageMetadataShouldExcludeXMP])
                continue;
            properties[key] = others[key];
        }
    }
    CGImageDestinationAddImageFromSource(idst, isrc, 0, (__bridge CFDictionaryRef)properties);
    return CGImageDestinationFinalize(idst);
}
