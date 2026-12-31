#import <PhotosUI/PhotosUI.h>
#import <PhotosUI/PHLivePhotoView.h>
#import <UIKit/UIKit.h>

#pragma clang diagnostic ignored "-Wdeprecated-declarations"
#pragma clang diagnostic ignored "-Wunguarded-availability-new"

@implementation PHLivePhotoView {
    __weak id<PHLivePhotoViewDelegate> _delegate;
    PHLivePhoto *_livePhoto;
    CGRect _contentsRect;
    BOOL _muted;
    UIGestureRecognizer *_playbackGestureRecognizer;
}

@synthesize delegate = _delegate, livePhoto = _livePhoto, contentsRect = _contentsRect, muted = _muted,
            playbackGestureRecognizer = _playbackGestureRecognizer;

+ (UIImage *)livePhotoBadgeImageWithOptions:(PHLivePhotoBadgeOptions)badgeOptions
{
    CGSize size = CGSizeMake(36, 18);
    UIGraphicsBeginImageContextWithOptions(size, NO, 0);
    CGRect pill = CGRectMake(0.5, 0.5, size.width - 1, size.height - 1);
    BOOL over = (badgeOptions & PHLivePhotoBadgeOptionsOverContent) != 0;
    BOOL off = (badgeOptions & PHLivePhotoBadgeOptionsLiveOff) != 0;
    [(over ? [UIColor colorWithWhite:0 alpha:0.5] : [UIColor colorWithWhite:0.92 alpha:1]) setFill];
    [[UIBezierPath bezierPathWithRoundedRect:pill cornerRadius:size.height / 2] fill];
    NSString *text = off ? @"LIVE OFF" : @"LIVE";
    UIFont *font = [UIFont boldSystemFontOfSize:off ? 7 : 9];
    CGSize textSize = [text sizeWithFont:font];
    [(over ? [UIColor whiteColor] : [UIColor blackColor]) set];
    [text drawAtPoint:CGPointMake((size.width - textSize.width) / 2, (size.height - textSize.height) / 2) withFont:font];
    UIImage *image = UIGraphicsGetImageFromCurrentImageContext();
    UIGraphicsEndImageContext();
    return image;
}

- (instancetype)initWithFrame:(CGRect)frame
{
    if ((self = [super initWithFrame:frame])) {
        _contentsRect = CGRectMake(0, 0, 1, 1);
        _playbackGestureRecognizer = [[UILongPressGestureRecognizer alloc] initWithTarget:self action:@selector(stopPlayback)];
        [self addGestureRecognizer:_playbackGestureRecognizer];
    }
    return self;
}

- (BOOL)isMuted
{
    return _muted;
}

- (void)startPlaybackWithStyle:(PHLivePhotoViewPlaybackStyle)playbackStyle
{
}

- (void)stopPlayback
{
}

@end
