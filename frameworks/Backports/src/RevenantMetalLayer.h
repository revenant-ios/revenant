#import <QuartzCore/CAMetalLayer.h>

@protocol RevenantMetalLayerDevice <NSObject>
- (id<CAMetalDrawable>)revenantNextDrawableOfLayer:(CAMetalLayer *)layer;
@end

void RevenantIOSurfaceLayersRefresh(void);
