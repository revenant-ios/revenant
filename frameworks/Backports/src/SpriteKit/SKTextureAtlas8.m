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

CGFloat RevenantSKSheetScale(NSString *sheetName)
{
    NSString *stem = [sheetName stringByDeletingPathExtension];
    NSRange at = [stem rangeOfString:@"@" options:NSBackwardsSearch];
    if (at.location == NSNotFound) {
        return 1;
    }
    int scale = 0;
    char unit = 0;
    if (sscanf([[stem substringFromIndex:at.location + 1] UTF8String], "%d%c", &scale, &unit) == 2 && unit == 'x' && scale > 0) {
        return scale;
    }
    return 1;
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
        CGFloat scale = RevenantSKSheetScale(image[@"path"]);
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
            CGPoint offset = RevenantSKAtlasPoint(sub[@"spriteOffset"]);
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
                    @"scale": @(scale),
                    @"sheetSize": RevenantSKValueOfSize(sheet),
                    @"textureRect": RevenantSKValueOfRect(RevenantSKAtlasNormalisedRect(pixels, sheet)),
                    @"pixelRect": RevenantSKValueOfRect(pixels),
                    @"spriteOffset": RevenantSKValueOfPoint(CGPointMake(offset.x / scale, offset.y / scale)),
                    @"spriteSourceSize": RevenantSKValueOfSize(CGSizeMake(source.width / scale, source.height / scale)),
                    @"rotated": @([sub[@"textureRotated"] boolValue]),
                }];
            }
        }
    }
    return result;
}

NSArray *RevenantSKAtlasCandidates(NSString *name, CGFloat screenScale, NSString *device)
{
    if ([name.pathExtension isEqualToString:@"png"]) {
        return @[name];
    }
    NSMutableArray *candidates = [NSMutableArray arrayWithObject:name];
    NSString *png = [name stringByAppendingPathExtension:@"png"];
    if ([name rangeOfString:@"@"].location != NSNotFound) {
        [candidates addObject:png];
        return candidates;
    }
    NSInteger screen = screenScale >= 3 ? 3 : (screenScale >= 2 ? 2 : 1);
    NSArray *order = screen == 1 ? @[@1, @2, @3] : (screen == 2 ? @[@2, @1] : @[@3, @2, @1]);
    for (NSNumber *level in order) {
        NSInteger scale = level.integerValue;
        if (scale == 1) {
            [candidates addObject:png];
            continue;
        }
        NSString *suffix = [NSString stringWithFormat:@"@%ldx", (long)scale];
        if (device.length > 0) {
            [candidates addObject:[name stringByAppendingFormat:@"%@%@.png", suffix, device]];
        }
        [candidates addObject:[name stringByAppendingFormat:@"%@.png", suffix]];
    }
    return candidates;
}
