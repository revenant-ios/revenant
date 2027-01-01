#import <AVFoundation/AVFoundation.h>
#import <CoreVideo/CoreVideo.h>
#import "RevenantVideoCompositing.h"

NSString *const RevenantCompositionErrorDomain = @"RevenantCompositionErrorDomain";

NSError *RevenantCompositionError(NSString *reason)
{
    return [NSError errorWithDomain:RevenantCompositionErrorDomain code:1
                           userInfo:@{NSLocalizedDescriptionKey: @"The custom video compositor cannot process these frames on iOS 6", NSLocalizedFailureReasonErrorKey: reason}];
}

Class RevenantCompositorClassOf(AVVideoComposition *composition)
{
    if ([composition respondsToSelector:@selector(customVideoCompositorClass)])
        return [composition performSelector:@selector(customVideoCompositorClass)];
    return Nil;
}

BOOL RevenantSupportedPixelFormat(id format)
{
    OSType type = [format unsignedIntValue];
    return type == kCVPixelFormatType_32BGRA || type == kCVPixelFormatType_420YpCbCr8BiPlanarVideoRange
        || type == kCVPixelFormatType_420YpCbCr8BiPlanarFullRange;
}

CMPersistentTrackID RevenantTrackIDOf(id value)
{
    if ([value isKindOfClass:[NSNumber class]])
        return (CMPersistentTrackID)[value intValue];
    CMPersistentTrackID trackID = kCMPersistentTrackID_Invalid;
    [value getValue:&trackID];
    return trackID;
}

NSSet *RevenantRequiredTrackIDs(AVVideoComposition *composition, AVAsset *asset)
{
    NSMutableSet *required = [NSMutableSet set];
    for (id instruction in composition.instructions) {
        if ([instruction respondsToSelector:@selector(requiredSourceTrackIDs)]) {
            NSArray *ids = [instruction performSelector:@selector(requiredSourceTrackIDs)];
            for (id value in ids)
                [required addObject:@(RevenantTrackIDOf(value))];
        } else if ([instruction respondsToSelector:@selector(layerInstructions)]) {
            for (AVVideoCompositionLayerInstruction *layer in [instruction layerInstructions])
                [required addObject:@(layer.trackID)];
        }
    }
    if (required.count == 0)
        for (AVAssetTrack *track in [asset tracksWithMediaType:AVMediaTypeVideo])
            [required addObject:@(track.trackID)];
    return required;
}
