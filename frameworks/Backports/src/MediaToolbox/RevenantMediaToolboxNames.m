#import <Foundation/Foundation.h>
#import <CoreMedia/CoreMedia.h>
#import <MediaToolbox/MediaToolbox.h>

static NSString *const revenant_mt_framework = @"/System/Library/Frameworks/MediaToolbox.framework";
static NSString *const revenant_mt_table = @"MediaAndSubtypes";

static NSBundle *revenant_mt_bundle(void)
{
    static NSBundle *bundle;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        bundle = [NSBundle bundleWithPath:revenant_mt_framework];
    });
    return bundle;
}

static NSString *revenant_mt_lookup(NSString *key)
{
    NSString *name = [revenant_mt_bundle() localizedStringForKey:key value:nil table:revenant_mt_table];
    return [name isEqualToString:key] ? nil : name;
}

static BOOL revenant_mt_has_nul(FourCharCode code)
{
    return (code & 0xFF000000) == 0 || (code & 0x00FF0000) == 0 || (code & 0x0000FF00) == 0 || (code & 0x000000FF) == 0;
}

static NSString *revenant_mt_code_text(FourCharCode code)
{
    unsigned char bytes[4] = {(unsigned char)(code >> 24), (unsigned char)(code >> 16), (unsigned char)(code >> 8), (unsigned char)code};
    return [[NSString alloc] initWithBytes:bytes length:4 encoding:NSMacOSRomanStringEncoding];
}

static NSString *revenant_mt_name(NSString *prefix, FourCharCode code, NSString *fallback)
{
    if (code == 0) {
        return nil;
    }
    if (!revenant_mt_has_nul(code)) {
        NSString *text = revenant_mt_code_text(code);
        return revenant_mt_lookup([prefix stringByAppendingString:text]) ?: text;
    }
    return revenant_mt_lookup([prefix stringByAppendingFormat:@"%u", (unsigned int)code]) ?: fallback;
}

CFStringRef MTCopyLocalizedNameForMediaType(CMMediaType mediaType)
{
    NSString *name = revenant_mt_name(@"", mediaType, @"");
    return name ? (CFStringRef)CFBridgingRetain(name) : NULL;
}

CFStringRef MTCopyLocalizedNameForMediaSubType(CMMediaType mediaType, FourCharCode mediaSubType)
{
    if (mediaType == 0) {
        return NULL;
    }
    NSString *type = revenant_mt_code_text(mediaType);
    NSString *name = revenant_mt_name(type, mediaSubType, revenant_mt_name(@"", mediaType, @""));
    return name ? (CFStringRef)CFBridgingRetain(name) : NULL;
}
