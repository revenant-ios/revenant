#import <Foundation/Foundation.h>
#import <CoreGraphics/CoreGraphics.h>
#include <stdio.h>
#import "RevenantSKDraw.h"

static CGPoint RevenantSKAtlasPoint(NSString *text)
{
    double x = 0, y = 0;
    if (text != nil) {
        sscanf([text UTF8String], "{%lf, %lf}", &x, &y);
    }
    return CGPointMake(x, y);
}

static CGSize RevenantSKAtlasSize(NSString *text)
{
    CGPoint p = RevenantSKAtlasPoint(text);
    return CGSizeMake(p.x, p.y);
}

static CGRect RevenantSKAtlasRect(NSString *text)
{
    double x = 0, y = 0, w = 0, h = 0;
    if (text != nil) {
        sscanf([text UTF8String], "{{%lf, %lf}, {%lf, %lf}}", &x, &y, &w, &h);
    }
    return CGRectMake(x, y, w, h);
}

CGRect RevenantSKAtlasNormalisedRect(CGRect pixels, CGSize sheet)
{
    return CGRectMake(pixels.origin.x / sheet.width,
                      (sheet.height - pixels.origin.y - pixels.size.height) / sheet.height,
                      pixels.size.width / sheet.width,
                      pixels.size.height / sheet.height);
}

NSArray *RevenantSKAtlasSubimages(NSString *plistPath)
{
    NSData *data = [NSData dataWithContentsOfFile:plistPath];
    if (data == nil) {
        return nil;
    }
    NSDictionary *root = [NSPropertyListSerialization propertyListWithData:data options:NSPropertyListImmutable format:NULL error:NULL];
    if (![root isKindOfClass:[NSDictionary class]]) {
        return nil;
    }
    NSString *folder = [plistPath stringByDeletingLastPathComponent];
    NSMutableArray *result = [NSMutableArray array];
    for (NSDictionary *image in root[@"images"]) {
        NSString *sheetPath = [folder stringByAppendingPathComponent:image[@"path"]];
        CGSize sheet = RevenantSKAtlasSize(image[@"size"]);
        for (NSDictionary *sub in image[@"subimages"]) {
            CGRect pixels = RevenantSKAtlasRect(sub[@"textureRect"]);
            [result addObject:@{
                @"name": sub[@"name"],
                @"sheet": sheetPath,
                @"sheetSize": RevenantSKValueOfSize(sheet),
                @"textureRect": RevenantSKValueOfRect(RevenantSKAtlasNormalisedRect(pixels, sheet)),
                @"pixelRect": RevenantSKValueOfRect(pixels),
                @"spriteOffset": RevenantSKValueOfPoint(RevenantSKAtlasPoint(sub[@"spriteOffset"])),
                @"spriteSourceSize": RevenantSKValueOfSize(RevenantSKAtlasSize(sub[@"spriteSourceSize"])),
                @"rotated": @([sub[@"textureRotated"] boolValue]),
            }];
        }
    }
    return result;
}
