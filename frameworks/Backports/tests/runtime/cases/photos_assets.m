#import "../app/revenant_check.h"
#import <Photos/Photos.h>
#import <UIKit/UIKit.h>
#include <dlfcn.h>
#include <unistd.h>

@interface RevenantPhotosTestObserver : NSObject <PHPhotoLibraryChangeObserver>
@property (nonatomic, copy) void (^handler)(PHChange *change);
@end

@implementation RevenantPhotosTestObserver

- (void)photoLibraryDidChange:(PHChange *)change
{
    if (self.handler)
        self.handler(change);
}

@end

static BOOL revenant_wait_for_springboard(void)
{
    void *services = dlopen("/System/Library/PrivateFrameworks/SpringBoardServices.framework/SpringBoardServices", RTLD_NOW);
    CFStringRef (*nameOf)(CFStringRef) = (CFStringRef (*)(CFStringRef))dlsym(services, "SBSCopyLocalizedApplicationNameForDisplayIdentifier");
    NSDate *deadline = [NSDate dateWithTimeIntervalSinceNow:60];
    while (nameOf && [deadline timeIntervalSinceNow] > 0) {
        CFStringRef name = nameOf((__bridge CFStringRef)NSBundle.mainBundle.bundleIdentifier);
        if (name) {
            CFRelease(name);
            return YES;
        }
        usleep(200000);
    }
    return NO;
}

static BOOL revenant_wait_for_photo_authorization(void)
{
    __block PHAuthorizationStatus status = [PHPhotoLibrary authorizationStatus];
    if (status == PHAuthorizationStatusNotDetermined) {
        __block BOOL finished = NO;
        [PHPhotoLibrary requestAuthorization:^(PHAuthorizationStatus result) {
            status = result;
            finished = YES;
        }];
        NSDate *deadline = [NSDate dateWithTimeIntervalSinceNow:10];
        while (!finished && [deadline timeIntervalSinceNow] > 0)
            [[NSRunLoop currentRunLoop] runMode:NSDefaultRunLoopMode beforeDate:[NSDate dateWithTimeIntervalSinceNow:0.05]];
    }
    return status == PHAuthorizationStatusAuthorized;
}

REVENANT_CASE(photos_assets)
{
    BOOL known = revenant_wait_for_springboard();
    revenant_expect_true(@"SpringBoard lists the application, which the photo privacy service asks it for", known, nil);
    if (!known)
        return;
    BOOL authorized = revenant_wait_for_photo_authorization();
    revenant_expect_true(@"the photo library grants access", authorized,
                         [NSString stringWithFormat:@"the authorization status is %ld", (long)[PHPhotoLibrary authorizationStatus]]);
    if (!authorized)
        return;
    UIGraphicsBeginImageContextWithOptions(CGSizeMake(256, 256), YES, 1);
    [[UIColor colorWithRed:0.2 green:0.4 blue:0.7 alpha:1] setFill];
    UIRectFill(CGRectMake(0, 0, 256, 256));
    UIImage *sample = UIGraphicsGetImageFromCurrentImageContext();
    UIGraphicsEndImageContext();
    PHFetchOptions *options = [[PHFetchOptions alloc] init];
    options.predicate = [NSPredicate predicateWithFormat:@"mediaType = %d", PHAssetMediaTypeImage];
    options.sortDescriptors = @[[NSSortDescriptor sortDescriptorWithKey:@"creationDate" ascending:NO]];
    PHFetchResult<PHAsset *> *before = [PHAsset fetchAssetsWithOptions:options];
    RevenantPhotosTestObserver *observer = [[RevenantPhotosTestObserver alloc] init];
    __block PHChange *change = nil;
    NSLock *changeLock = [[NSLock alloc] init];
    observer.handler = ^(PHChange *updated) {
        [changeLock lock];
        change = updated;
        [changeLock unlock];
    };
    [PHPhotoLibrary.sharedPhotoLibrary registerChangeObserver:observer];
    NSError *writeError = nil;
    BOOL wrote = [PHPhotoLibrary.sharedPhotoLibrary performChangesAndWait:^{
        [PHAssetChangeRequest creationRequestForAssetFromImage:sample];
    } error:&writeError];
    revenant_expect_true(@"a test photo can be saved to the AssetsLibrary-backed library", wrote, writeError.localizedDescription ?: @"no error was returned");
    if (!wrote) {
        [PHPhotoLibrary.sharedPhotoLibrary unregisterChangeObserver:observer];
        return;
    }
    NSDate *changeDeadline = [NSDate dateWithTimeIntervalSinceNow:10];
    BOOL receivedChange = NO;
    while ([changeDeadline timeIntervalSinceNow] > 0) {
        [changeLock lock];
        receivedChange = change != nil;
        [changeLock unlock];
        if (receivedChange)
            break;
        [[NSRunLoop currentRunLoop] runMode:NSDefaultRunLoopMode beforeDate:[NSDate dateWithTimeIntervalSinceNow:0.05]];
    }
    [PHPhotoLibrary.sharedPhotoLibrary unregisterChangeObserver:observer];
    PHChange *deliveredChange;
    [changeLock lock];
    deliveredChange = change;
    [changeLock unlock];
    PHFetchResultChangeDetails *details = deliveredChange ? [deliveredChange changeDetailsForFetchResult:before] : nil;
    revenant_expect_true(@"a library change refetches the registered asset results", details.fetchResultAfterChanges.count > before.count,
                         @"the observer delivered no inserted photo");
    PHFetchResult<PHAsset *> *assets = [PHAsset fetchAssetsWithOptions:options];
    PHAsset *asset = assets.firstObject;
    revenant_expect_true(@"a sorted image fetch returns an asset", assets.count > 0 && asset != nil, @"the photo fetch was empty");
    if (!asset)
        return;
    NSArray *resources = [PHAssetResource assetResourcesForAsset:asset];
    BOOL locallyAvailable = resources.firstObject && [[resources.firstObject valueForKey:@"locallyAvailable"] boolValue];
    revenant_expect_true(@"a local asset resource reports local availability", locallyAvailable, @"the resource did not report a local representation");
    PHImageRequestOptions *requestOptions = [[PHImageRequestOptions alloc] init];
    requestOptions.synchronous = YES;
    __block UIImage *thumbnail = nil;
    __block NSDictionary *info = nil;
    [[PHImageManager defaultManager] requestImageForAsset:asset targetSize:CGSizeMake(64, 64)
                                             contentMode:PHImageContentModeAspectFit options:requestOptions
                                            resultHandler:^(UIImage *image, NSDictionary *resultInfo) {
        thumbnail = image;
        info = resultInfo;
    }];
    revenant_expect_true(@"a thumbnail request returns an image", negative ? thumbnail == nil : thumbnail != nil,
                         [info[PHImageErrorKey] localizedDescription] ?: @"the thumbnail result did not match the expected control");
    if (thumbnail)
        revenant_expect_true(@"the thumbnail is bounded by its requested size", thumbnail.size.width <= 64 && thumbnail.size.height <= 64,
                             [NSString stringWithFormat:@"%gx%g", thumbnail.size.width, thumbnail.size.height]);
}
