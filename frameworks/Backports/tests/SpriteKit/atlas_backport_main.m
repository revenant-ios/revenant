#import <Foundation/Foundation.h>
#import "RevenantSKDraw.h"

int main(int argc, const char **argv)
{
    @autoreleasepool {
        NSString *plist = [NSString stringWithUTF8String:argv[1]];
        NSArray *frames = RevenantSKAtlasSubimages(plist);
        printf("atlas names %lu\n", (unsigned long)frames.count);
        for (NSDictionary *frame in frames) {
            CGRect rect = [frame[@"textureRect"] rectValue];
            CGSize size = [frame[@"spriteSourceSize"] sizeValue];
            printf("%s size %g %g rect %.4f %.4f %.4f %.4f\n", [frame[@"name"] UTF8String], size.width, size.height, rect.origin.x, rect.origin.y, rect.size.width, rect.size.height);
        }
    }
    return 0;
}
