#import <Foundation/Foundation.h>
#import <CoreGraphics/CoreGraphics.h>
#include <stdio.h>
#import "RevenantSKDraw.h"

static CGPoint RevenantSKAtlasPoint(NSString *text)
{
    double x = 0, y = 0;
    if ([text isKindOfClass:[NSString class]]) {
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
    if ([text isKindOfClass:[NSString class]]) {
        sscanf([text UTF8String], "{{%lf, %lf}, {%lf, %lf}}", &x, &y, &w, &h);
    }
    return CGRectMake(x, y, w, h);
}

CGRect RevenantSKAtlasNormalisedRect(CGRect pixels, CGSize sheet)
{
    if (sheet.width <= 0 || sheet.height <= 0) {
        return CGRectMake(0, 0, 1, 1);
    }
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
    NSArray *images = [root[@"images"] isKindOfClass:[NSArray class]] ? root[@"images"] : @[];
    for (NSDictionary *image in images) {
        if (![image isKindOfClass:[NSDictionary class]] || ![image[@"path"] isKindOfClass:[NSString class]]) {
            continue;
        }
        NSString *sheetPath = [folder stringByAppendingPathComponent:image[@"path"]];
        CGSize sheet = RevenantSKAtlasSize(image[@"size"]);
        if (sheet.width <= 0 || sheet.height <= 0) {
            continue;
        }
        NSArray *subimages = [image[@"subimages"] isKindOfClass:[NSArray class]] ? image[@"subimages"] : @[];
        for (NSDictionary *sub in subimages) {
            if (![sub isKindOfClass:[NSDictionary class]] || ![sub[@"name"] isKindOfClass:[NSString class]]) {
                continue;
            }
            CGRect pixels = RevenantSKAtlasRect(sub[@"textureRect"]);
            CGSize source = RevenantSKAtlasSize(sub[@"spriteSourceSize"]);
            if (pixels.size.width <= 0 || pixels.size.height <= 0 || source.width <= 0 || source.height <= 0) {
                continue;
            }
            NSMutableArray *names = [NSMutableArray arrayWithObject:sub[@"name"]];
            for (id alias in [sub[@"aliases"] isKindOfClass:[NSArray class]] ? sub[@"aliases"] : @[]) {
                if ([alias isKindOfClass:[NSString class]]) {
                    [names addObject:alias];
                }
            }
            for (NSString *name in names) {
                [result addObject:@{
                    @"name": name,
                    @"sheet": sheetPath,
                    @"sheetSize": RevenantSKValueOfSize(sheet),
                    @"textureRect": RevenantSKValueOfRect(RevenantSKAtlasNormalisedRect(pixels, sheet)),
                    @"pixelRect": RevenantSKValueOfRect(pixels),
                    @"spriteOffset": RevenantSKValueOfPoint(RevenantSKAtlasPoint(sub[@"spriteOffset"])),
                    @"spriteSourceSize": RevenantSKValueOfSize(source),
                    @"rotated": @([sub[@"textureRotated"] boolValue]),
                }];
            }
        }
    }
    return result;
}
