#if defined(REVENANT_HOST_BUILD)
#define PHContentEditingOutput RevenantPHContentEditingOutput
#define PHAdjustmentData RevenantPHAdjustmentData
#endif

#import <Foundation/Foundation.h>
#import <Photos/Photos.h>

static void print_flag(const char *label, BOOL value)
{
    printf("%s: %d\n", label, value);
}

int main(void)
{
    @autoreleasepool {
        PHContentEditingInput *input = [[PHContentEditingInput alloc] init];
        PHContentEditingOutput *output = [[PHContentEditingOutput alloc] initWithContentEditingInput:input];
        print_flag("output is created", output != nil);
        NSURL *url = output.renderedContentURL;
        print_flag("rendered content URL is a file URL", url.isFileURL);
        NSString *name = url.lastPathComponent;
        print_flag("rendered content file name starts with render.", [name hasPrefix:@"render."]);
        NSString *identifier = [name substringFromIndex:[@"render." length]];
        print_flag("rendered content file name ends with a UUID", [[NSUUID alloc] initWithUUIDString:identifier] != nil);
        print_flag("rendered content folder exists", [[NSFileManager defaultManager] fileExistsAtPath:url.URLByDeletingLastPathComponent.path]);
        print_flag("rendered content file is not yet written", ![[NSFileManager defaultManager] fileExistsAtPath:url.path]);
        print_flag("adjustment data is nil at first", output.adjustmentData == nil);

        PHAdjustmentData *adjustment = [[PHAdjustmentData alloc] initWithFormatIdentifier:@"com.example" formatVersion:@"1" data:[NSData dataWithBytes:"x" length:1]];
        output.adjustmentData = adjustment;
        print_flag("adjustment data is kept", output.adjustmentData == adjustment);
        output.adjustmentData = nil;
        print_flag("adjustment data can be cleared", output.adjustmentData == nil);

        PHContentEditingOutput *second = [[PHContentEditingOutput alloc] initWithContentEditingInput:input];
        print_flag("a second output has its own file", ![second.renderedContentURL isEqual:url]);
        print_flag("a second output shares the folder", [second.renderedContentURL.URLByDeletingLastPathComponent isEqual:url.URLByDeletingLastPathComponent]);

        @try {
            [[PHContentEditingOutput alloc] initWithContentEditingInput:nil];
            printf("nil input: no exception\n");
        } @catch (NSException *exception) {
            printf("nil input raises %s\n", exception.name.UTF8String);
        }
    }
    return 0;
}
