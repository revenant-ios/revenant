#import "../app/revenant_check.h"
#import <AVFoundation/AVFoundation.h>
#import <UIKit/UIKit.h>

static NSString *RevenantHookImage(Class cls, SEL selector, BOOL classMethod)
{
    IMP implementation = class_getMethodImplementation(classMethod ? object_getClass(cls) : cls, selector);
    Dl_info info;
    if (!implementation || !dladdr((void *)implementation, &info))
        return @"nothing";
    return [NSString stringWithUTF8String:info.dli_fname];
}

static void RevenantExpectHook(Class cls, SEL selector, BOOL classMethod, BOOL negative)
{
    NSString *image = RevenantHookImage(cls, selector, classMethod);
    BOOL backport = [image rangeOfString:@"Backports"].location != NSNotFound;
    NSString *check = [NSString stringWithFormat:@"%c[%s %s] is the library's method", classMethod ? '+' : '-',
                       class_getName(cls), sel_getName(selector)];
    revenant_expect_true(check, backport != negative, [NSString stringWithFormat:@"implemented in %@", image]);
}

REVENANT_CASE(hooks_installed)
{
    RevenantExpectHook([AVPlayerItem class], @selector(addOutput:), NO, negative);
    RevenantExpectHook([AVPlayerItem class], @selector(selectMediaOption:inMediaSelectionGroup:), NO, negative);
    RevenantExpectHook([AVVideoComposition class], @selector(copyWithZone:), NO, negative);
    RevenantExpectHook([AVAssetExportSession class], @selector(exportAsynchronouslyWithCompletionHandler:), NO, negative);
    RevenantExpectHook([UIRefreshControl class], @selector(beginRefreshing), NO, negative);
    RevenantExpectHook([UIScrollView class], @selector(setContentInset:), NO, negative);
    RevenantExpectHook([UIImage class], @selector(imageNamed:), YES, negative);
    RevenantExpectHook([UIView class], @selector(animateWithDuration:animations:), YES, negative);
    RevenantExpectHook([UICollectionView class], @selector(layoutSubviews), NO, negative);
    BOOL prefetching = [UITableView instancesRespondToSelector:@selector(isPrefetchingEnabled)];
    revenant_expect_true(@"-[UITableView isPrefetchingEnabled] is the library's, which the prefetch hook's question depends on",
                         prefetching != (BOOL)negative, [NSString stringWithFormat:@"responds %d", prefetching]);
}
