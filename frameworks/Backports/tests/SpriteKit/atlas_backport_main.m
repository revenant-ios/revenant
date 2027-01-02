#import <Foundation/Foundation.h>
#import "RevenantSKDraw.h"

int main(int argc, const char **argv)
{
    @autoreleasepool {
        NSString *plist = [NSString stringWithUTF8String:argv[1]];
        NSArray *frames = RevenantSKAtlasSubimages(plist);
        if (argc > 2 && strcmp(argv[2], "select") == 0) {
            CGFloat scale = atof(argv[3]);
            NSString *device = strcmp(argv[4], "-") == 0 ? @"" : [NSString stringWithUTF8String:argv[4]];
            NSMutableDictionary *byName = [NSMutableDictionary dictionary];
            for (NSDictionary *frame in frames) {
                if (byName[frame[@"name"]] == nil) {
                    byName[frame[@"name"]] = frame;
                }
            }
            for (int i = 5; i < argc; i++) {
                NSString *name = [NSString stringWithUTF8String:argv[i]];
                NSDictionary *chosen = nil;
                for (NSString *candidate in RevenantSKAtlasCandidates(name, scale, device)) {
                    if (byName[candidate] != nil) {
                        chosen = byName[candidate];
                        break;
                    }
                }
                CGRect rect = chosen != nil ? [chosen[@"textureRect"] rectValue] : CGRectMake(0, 0, 1, 1);
                CGSize size = chosen != nil ? [chosen[@"spriteSourceSize"] sizeValue] : CGSizeMake(128, 128);
                printf("select %s size %g %g rect %.4f %.4f %.4f %.4f\n", argv[i], size.width, size.height, rect.origin.x, rect.origin.y, rect.size.width, rect.size.height);
            }
            return 0;
        }
        for (NSDictionary *frame in frames) {
            CGRect rect = [frame[@"textureRect"] rectValue];
            CGSize size = [frame[@"spriteSourceSize"] sizeValue];
            printf("%s size %g %g rect %.4f %.4f %.4f %.4f\n", [frame[@"name"] UTF8String], size.width, size.height, rect.origin.x, rect.origin.y, rect.size.width, rect.size.height);
        }
    }
    return 0;
}
