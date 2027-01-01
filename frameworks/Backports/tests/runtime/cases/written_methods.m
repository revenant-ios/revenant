#import "../app/revenant_check.h"
#import <objc/message.h>

REVENANT_CASE(written_methods)
{
    Class passes = revenant_backport_class("PassKit", "PKAddPassesViewController");
    Class morphology = revenant_backport_class("Foundation", "NSMorphology");
    Class exportSession = revenant_backport_class("AVFoundation", "AVAssetExportSession");
    SEL canAddPasses = sel_registerName("canAddPasses");
    SEL initWithPasses = sel_registerName("initWithPasses:");
    SEL definiteness = sel_registerName("definiteness");
    SEL customVideoCompositor = sel_registerName("customVideoCompositor");

    revenant_expect_true(@"a class method the library writes in a category on a system class answers respondsToSelector:",
                         class_respondsToSelector(object_getClass(passes), canAddPasses) != (BOOL)negative,
                         @"+[PKAddPassesViewController canAddPasses]");
    BOOL written = ((BOOL (*)(id, SEL))objc_msgSend)(passes, canAddPasses);
    revenant_expect_true(@"the written class method returns the value the library gives",
                         (written == NO) != (BOOL)negative,
                         written ? @"YES" : @"NO");

    revenant_expect_true(@"an instance method the library writes in a category on a system class answers respondsToSelector:",
                         class_respondsToSelector(passes, initWithPasses) != (BOOL)negative,
                         @"-[PKAddPassesViewController initWithPasses:]");

    revenant_expect_true(@"an instance method the library writes on a class that iOS 6 lacks answers respondsToSelector:",
                         class_respondsToSelector(morphology, definiteness) != (BOOL)negative,
                         @"-[NSMorphology definiteness]");
    id morph = [[morphology alloc] init];
    NSInteger value = ((NSInteger (*)(id, SEL))objc_msgSend)(morph, definiteness);
    revenant_expect_true(@"calling that written method returns the unspecified definiteness",
                         (value == 0) != (BOOL)negative,
                         [NSString stringWithFormat:@"%ld", (long)value]);

    revenant_expect_true(@"a method of a system class that iOS 6 lacks and the library does not write answers NO to respondsToSelector:",
                         class_respondsToSelector(exportSession, customVideoCompositor) == (BOOL)negative,
                         @"-[AVAssetExportSession customVideoCompositor]");

    NSString *reason = nil;
    BOOL raised = NO;
    @try {
        id instance = [exportSession alloc];
        ((id (*)(id, SEL))objc_msgSend)(instance, customVideoCompositor);
    } @catch (NSException *exception) {
        raised = [exception.name isEqualToString:NSInvalidArgumentException];
        reason = exception.reason;
    }
    revenant_expect_true(@"calling a method the library does not write raises NSInvalidArgumentException naming it",
                         (raised && [reason rangeOfString:@"customVideoCompositor"].location != NSNotFound) != (BOOL)negative,
                         reason ?: @"no exception");
}
