#import "../app/revenant_check.h"
#import <UIKit/UIKit.h>
#import <PhotosUI/PhotosUI.h>

#pragma clang diagnostic ignored "-Wdeprecated-declarations"

REVENANT_CASE(photos_live_photo_view)
{
    revenant_text_host();
    Class viewClass = NSClassFromString(@"PHLivePhotoView");
    revenant_expect_true(@"PHLivePhotoView resolves to the backport", viewClass != nil && [viewClass isSubclassOfClass:[UIView class]] != (BOOL)negative,
                         NSStringFromClass(viewClass) ?: @"no class");
    if (!viewClass)
        return;
    PHLivePhotoView *view = [[PHLivePhotoView alloc] initWithFrame:CGRectMake(0, 0, 320, 480)];
    revenant_expect_true(@"a view without a live photo has none", (view.livePhoto == nil) != (BOOL)negative, @"a live photo is set");
    view.muted = YES;
    revenant_expect_true(@"muted is read back", view.muted != (BOOL)negative, @"muted did not stick");
    revenant_expect_true(@"the contents rect is the whole view by default",
                         CGRectEqualToRect(view.contentsRect, CGRectMake(0, 0, 1, 1)) != (BOOL)negative, NSStringFromCGRect(view.contentsRect));
    UIGestureRecognizer *recognizer = view.playbackGestureRecognizer;
    revenant_expect_true(@"the playback gesture is a recognizer of the view",
                         recognizer != nil && [view.gestureRecognizers containsObject:recognizer] != (BOOL)negative, @"no recognizer");
    [view startPlaybackWithStyle:PHLivePhotoViewPlaybackStyleFull];
    [view stopPlayback];
    revenant_expect_true(@"playback without a live photo does nothing and returns", (view.livePhoto == nil) != (BOOL)negative, @"playback changed the view");

    UIImage *over = [PHLivePhotoView livePhotoBadgeImageWithOptions:PHLivePhotoBadgeOptionsOverContent];
    UIImage *plain = [PHLivePhotoView livePhotoBadgeImageWithOptions:0];
    UIImage *off = [PHLivePhotoView livePhotoBadgeImageWithOptions:PHLivePhotoBadgeOptionsLiveOff];
    revenant_expect_true(@"each badge option gives an image of the badge size",
                         (over.size.width == 36 && plain.size.height == 18 && off.size.width == 36 && over != nil && plain != nil && off != nil) != (BOOL)negative,
                         [NSString stringWithFormat:@"%@ %@ %@", NSStringFromCGSize(over.size), NSStringFromCGSize(plain.size), NSStringFromCGSize(off.size)]);
}
