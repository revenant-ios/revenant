#import <Foundation/Foundation.h>
#import <CoreGraphics/CoreGraphics.h>
#import <dlfcn.h>

@interface CUINamedLookup : NSObject
- (NSString *)name;
- (NSInteger)idiom;
- (NSString *)appearance;
- (NSInteger)displayGamut;
@end

@interface CUINamedData : CUINamedLookup
- (NSData *)data;
@end

@interface CUINamedColor : CUINamedLookup
- (CGColorRef)cgColor;
@end

typedef struct {
    CGFloat top;
    CGFloat left;
    CGFloat bottom;
    CGFloat right;
} OracleEdgeInsets;

@interface CUINamedImage : CUINamedLookup
- (CGImageRef)image;
- (CGImageRef)createImageFromPDFRenditionWithScale:(double)scale;
- (double)scale;
- (BOOL)isTemplate;
- (BOOL)isVectorBased;
- (BOOL)hasSliceInformation;
- (NSInteger)resizingMode;
- (OracleEdgeInsets)edgeInsets;
- (BOOL)hasAlignmentInformation;
- (OracleEdgeInsets)alignmentEdgeInsets;
@end

@interface CUICatalog : NSObject
- (instancetype)initWithURL:(NSURL *)URL error:(NSError **)error;
- (void)enumerateNamedLookupsUsingBlock:(void (^)(id lookup))block;
@end

static BOOL asset_catalog_compile(NSString *source, NSString *output, NSString *target)
{
    source = [NSURL fileURLWithPath:source].path;
    output = [NSURL fileURLWithPath:output].path;
    [[NSFileManager defaultManager] createDirectoryAtPath:output withIntermediateDirectories:YES attributes:nil error:NULL];
    NSTask *task = [[NSTask alloc] init];
    task.launchPath = @"/usr/bin/xcrun";
    task.arguments = @[@"actool", [source stringByAppendingPathComponent:@"Fixture.xcassets"], @"--compile", output,
                       @"--platform", @"iphoneos", @"--minimum-deployment-target", target, @"--target-device", @"iphone",
                       @"--target-device", @"ipad", @"--output-partial-info-plist", [output stringByAppendingPathComponent:@"partial.plist"]];
    NSPipe *pipe = [NSPipe pipe];
    task.standardOutput = pipe;
    task.standardError = pipe;
    [task launch];
    NSData *said = [pipe.fileHandleForReading readDataToEndOfFile];
    [task waitUntilExit];
    BOOL compiled = task.terminationStatus == 0 && [[NSFileManager defaultManager] fileExistsAtPath:[output stringByAppendingPathComponent:@"Assets.car"]];
    if (!compiled)
        printf("actool ended with %d and said:\n%.*s\n", task.terminationStatus, (int)said.length, (const char *)said.bytes);
    return compiled;
}

static CUICatalog *asset_catalog_coreui(NSString *car)
{
    if (!dlopen("/System/Library/PrivateFrameworks/CoreUI.framework/CoreUI", RTLD_NOW))
        return nil;
    NSError *error = nil;
    return [[NSClassFromString(@"CUICatalog") alloc] initWithURL:[NSURL fileURLWithPath:car] error:&error];
}

static NSMutableArray *asset_catalog_lookups(CUICatalog *catalog, NSString *name)
{
    NSMutableArray *found = [NSMutableArray array];
    [catalog enumerateNamedLookupsUsingBlock:^(id lookup) {
        if ([[lookup name] isEqualToString:name])
            [found addObject:lookup];
    }];
    return found;
}
