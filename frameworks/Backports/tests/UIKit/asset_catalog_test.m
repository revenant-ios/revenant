#import <Foundation/Foundation.h>
#import <dlfcn.h>
#import "RevenantAssetCatalog.h"
#import "check.h"
#import "asset_catalog_support.h"

static NSString *work;
static NSString *source;

static RevenantAssetVariant device(void)
{
    return (RevenantAssetVariant){.idiom = 1, .scale = 2, .appearance = 0, .gamut = 0, .horizontalSizeClass = 0, .verticalSizeClass = 0};
}

static NSString *write_file(NSString *folder, NSString *name, NSData *bytes)
{
    NSString *path = [folder stringByAppendingPathComponent:name];
    [bytes writeToFile:path atomically:NO];
    return path;
}

int main(int argc, char **argv)
{
    @autoreleasepool {
        if (argc != 3) {
            fprintf(stderr, "usage: asset_catalog_test WORK FIXTURE\n");
            return 2;
        }
        work = @(argv[1]);
        source = @(argv[2]);
        NSString *output = [work stringByAppendingPathComponent:@"compiled"];
        NSString *car = [output stringByAppendingPathComponent:@"Assets.car"];
        NSString *partial = [output stringByAppendingPathComponent:@"partial.plist"];
        NSData *expected = [NSData dataWithContentsOfFile:[source stringByAppendingPathComponent:@"Fixture.xcassets/Greeting.dataset/greeting.txt"]];

        BOOL compiled = asset_catalog_compile(source, output, @"12.0");
        revenant_check(compiled, "the fixture catalog compiles with actool", @"actool failed or wrote no Assets.car; DEVELOPER_DIR must name an Xcode");
        if (!compiled)
            return revenant_finish();

        NSData *bytes = [NSData dataWithContentsOfFile:car];
        RevenantAssetCatalog *catalog = [RevenantAssetCatalog catalogAtPath:car];
        revenant_check(catalog != nil, "a compiled catalog opens", @"the reader refuses Assets.car");
        revenant_check([RevenantAssetCatalog catalogAtPath:partial] == nil, "a property list is not a catalog", @"the reader accepts a property list");
        NSString *empty = write_file(work, @"empty.car", [NSData data]);
        revenant_check([RevenantAssetCatalog catalogAtPath:empty] == nil, "an empty file is not a catalog", @"the reader accepts an empty file");

        RevenantAssetRendition *greeting = [catalog renditionNamed:@"Greeting" variant:device() layout:RevenantAssetLayoutRawData];
        revenant_check(greeting != nil, "a data set is found by its name", @"the name Greeting is not found");
        revenant_check([[greeting dataPayload] isEqualToData:expected], "a data set reads the bytes of its file", @"the bytes differ from greeting.txt");
        CUICatalog *coreui = asset_catalog_coreui(car);
        BOOL oracle = NO;
        for (id lookup in asset_catalog_lookups(coreui, @"Greeting"))
            if ([lookup isKindOfClass:NSClassFromString(@"CUINamedData")] && [[(CUINamedData *)lookup data] isEqualToData:expected])
                oracle = YES;
        revenant_check(oracle, "CoreUI reads the same bytes as the file", @"the CoreUI oracle differs from greeting.txt");
        revenant_check([catalog renditionNamed:@"Missing" variant:device() layout:RevenantAssetLayoutRawData] == nil, "an unknown name is not found", @"Missing is found");
        revenant_check([catalog renditionNamed:@"" variant:device() layout:RevenantAssetLayoutRawData] == nil, "an empty name is not found", @"the empty name is found");

        NSString *folder = [work stringByAppendingPathComponent:@"damaged"];
        [[NSFileManager defaultManager] createDirectoryAtPath:folder withIntermediateDirectories:YES attributes:nil error:NULL];
        NSUInteger index = 0, cut = 0;
        BOOL sound = YES;
        for (NSUInteger length = 0; length < bytes.length; length += length < 1024 ? 1 : 61) {
            NSString *path = write_file(folder, [NSString stringWithFormat:@"cut-%lu.car", (unsigned long)index++], [bytes subdataWithRange:NSMakeRange(0, length)]);
            RevenantAssetRendition *rendition = [[RevenantAssetCatalog catalogAtPath:path] renditionNamed:@"Greeting" variant:device() layout:RevenantAssetLayoutRawData];
            NSData *data = [rendition dataPayload];
            if (length < 200 && data)
                sound = NO;
            if (data && ![data isEqualToData:expected])
                sound = NO;
            cut++;
        }
        revenant_check(sound, "truncated catalogs yield the data or nothing", @"a truncated catalog yields bytes that are not the data set");
        revenant_check(cut > 1000, "truncated catalogs are tried", @"too few truncations");

        NSUInteger flips = 0;
        BOOL bounded = YES;
        NSMutableData *mutated = [bytes mutableCopy];
        for (NSUInteger offset = 0; offset < bytes.length; offset += 7) {
            uint8_t original = ((uint8_t *)mutated.mutableBytes)[offset];
            ((uint8_t *)mutated.mutableBytes)[offset] = original ^ 0xFF;
            NSString *path = write_file(folder, [NSString stringWithFormat:@"flip-%lu.car", (unsigned long)offset], mutated);
            NSData *data = [[[RevenantAssetCatalog catalogAtPath:path] renditionNamed:@"Greeting" variant:device() layout:RevenantAssetLayoutRawData] dataPayload];
            if (data && data.length > bytes.length)
                bounded = NO;
            ((uint8_t *)mutated.mutableBytes)[offset] = original;
            flips++;
        }
        revenant_check(bounded, "a damaged catalog never yields more bytes than the file holds", @"a damaged catalog yields bytes past the end of the file");
        revenant_check(flips > 1000, "damaged catalogs are tried", @"too few damaged catalogs");

        [[NSFileManager defaultManager] removeItemAtPath:folder error:NULL];
    }
    return revenant_finish();
}
