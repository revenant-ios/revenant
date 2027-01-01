#import <AVFoundation/AVFoundation.h>
#import <CoreMedia/CoreMedia.h>
#import <CoreVideo/CoreVideo.h>

@interface AVVideoCompositionRenderContext (RevenantInit)
- (instancetype)initWithRevenantComposition:(AVVideoComposition *)composition size:(CGSize)size renderScale:(float)renderScale pool:(CVPixelBufferPoolRef)pool;
@end

@interface AVAsynchronousVideoCompositionRequest (RevenantInit)
- (instancetype)initWithRevenantRenderContext:(AVVideoCompositionRenderContext *)renderContext
                                          time:(CMTime)time
                                   instruction:(id)instruction
                                       sources:(NSDictionary *)sources
                                       samples:(NSDictionary *)samples;
- (CVPixelBufferRef)revenant_composedFrame;
- (NSError *)revenant_error;
- (BOOL)revenant_isCancelled;
- (BOOL)revenant_isFinished;
- (void)revenant_waitUntilFinished;
- (void)revenant_setCompletion:(void (^)(void))completion;
- (void)finishCancelledRequest;
@end

extern NSString *const RevenantCompositionErrorDomain;
NSError *RevenantCompositionError(NSString *reason);
Class RevenantCompositorClassOf(AVVideoComposition *composition);
BOOL RevenantSupportedPixelFormat(id format);
CVPixelBufferRef RevenantConvertPixelBuffer(CVPixelBufferRef source, OSType format);
CMPersistentTrackID RevenantTrackIDOf(id value);
NSSet *RevenantRequiredTrackIDs(AVVideoComposition *composition, AVAsset *asset);
