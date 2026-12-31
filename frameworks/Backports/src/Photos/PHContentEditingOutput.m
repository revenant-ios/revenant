#if defined(REVENANT_HOST_BUILD)
#define PHContentEditingOutput RevenantPHContentEditingOutput
#define PHAdjustmentData RevenantPHAdjustmentData
#endif

#import <Photos/PHContentEditingOutput.h>
#import <Photos/PHAdjustmentData.h>

static NSString *const RevenantEditingFolderName = @"PhotosEditing";

@implementation PHContentEditingOutput {
    NSURL *_renderedContentURL;
    PHAdjustmentData *_adjustmentData;
}

- (instancetype)initWithContentEditingInput:(PHContentEditingInput *)contentEditingInput
{
    if (!contentEditingInput)
        [NSException raise:NSInternalInconsistencyException format:@"PHContentEditingOutput needs the content editing input it edits"];
    if ((self = [super init])) {
        NSString *folder = [NSTemporaryDirectory() stringByAppendingPathComponent:RevenantEditingFolderName];
        [[NSFileManager defaultManager] createDirectoryAtPath:folder withIntermediateDirectories:YES attributes:nil error:NULL];
        NSString *name = [NSString stringWithFormat:@"render.%@", [[NSUUID UUID] UUIDString]];
        _renderedContentURL = [NSURL fileURLWithPath:[folder stringByAppendingPathComponent:name]];
    }
    return self;
}

- (NSURL *)renderedContentURL
{
    return _renderedContentURL;
}

- (PHAdjustmentData *)adjustmentData
{
    return _adjustmentData;
}

- (void)setAdjustmentData:(PHAdjustmentData *)adjustmentData
{
    _adjustmentData = adjustmentData;
}

@end
