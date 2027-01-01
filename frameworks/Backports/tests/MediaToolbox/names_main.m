#import <Foundation/Foundation.h>
#import <CoreMedia/CoreMedia.h>
#import <MediaToolbox/MediaToolbox.h>
#include "names_inputs.h"

static FourCharCode revenant_mt_code(const char *text)
{
    return ((FourCharCode)(unsigned char)text[0] << 24) | ((FourCharCode)(unsigned char)text[1] << 16)
        | ((FourCharCode)(unsigned char)text[2] << 8) | (FourCharCode)(unsigned char)text[3];
}

static void revenant_mt_print(const char *label, CFStringRef name)
{
    if (!name) {
        printf("%s -> NULL\n", label);
        return;
    }
    NSData *data = [(__bridge NSString *)name dataUsingEncoding:NSUTF8StringEncoding];
    const unsigned char *bytes = data.bytes;
    printf("%s -> ", label);
    for (NSUInteger i = 0; i < data.length; i++) {
        printf("%02x", bytes[i]);
    }
    printf("\n");
    CFRelease(name);
}

int main(void)
{
    @autoreleasepool {
        for (size_t i = 0; i < sizeof(revenant_mt_type_names) / sizeof(revenant_mt_type_names[0]); i++) {
            char label[64];
            snprintf(label, sizeof(label), "type %s", revenant_mt_type_names[i]);
            revenant_mt_print(label, MTCopyLocalizedNameForMediaType(revenant_mt_code(revenant_mt_type_names[i])));
        }
        for (size_t i = 0; i < sizeof(revenant_mt_numeric_codes) / sizeof(revenant_mt_numeric_codes[0]); i++) {
            char label[64];
            snprintf(label, sizeof(label), "type 0x%08x", revenant_mt_numeric_codes[i]);
            revenant_mt_print(label, MTCopyLocalizedNameForMediaType(revenant_mt_numeric_codes[i]));
        }
        for (size_t i = 0; i < sizeof(revenant_mt_sub_pairs) / sizeof(revenant_mt_sub_pairs[0]); i++) {
            char label[64];
            snprintf(label, sizeof(label), "sub %s|%s", revenant_mt_sub_pairs[i][0], revenant_mt_sub_pairs[i][1]);
            revenant_mt_print(label, MTCopyLocalizedNameForMediaSubType(revenant_mt_code(revenant_mt_sub_pairs[i][0]),
                revenant_mt_code(revenant_mt_sub_pairs[i][1])));
        }
        for (size_t i = 0; i < sizeof(revenant_mt_numeric_codes) / sizeof(revenant_mt_numeric_codes[0]); i++) {
            char label[64];
            snprintf(label, sizeof(label), "sub vide|0x%08x", revenant_mt_numeric_codes[i]);
            revenant_mt_print(label, MTCopyLocalizedNameForMediaSubType(revenant_mt_code("vide"), revenant_mt_numeric_codes[i]));
            snprintf(label, sizeof(label), "sub 0x%08x|avc1", revenant_mt_numeric_codes[i]);
            revenant_mt_print(label, MTCopyLocalizedNameForMediaSubType(revenant_mt_numeric_codes[i], revenant_mt_code("avc1")));
        }
    }
    return 0;
}
