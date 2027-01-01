#import "../app/revenant_check.h"
#import "imagecapture_constants.h"
#import <Foundation/Foundation.h>
#include <dlfcn.h>

REVENANT_CASE(imagecapture_constants)
{
    NSUInteger found = 0;
    for (unsigned int index = 0; index < revenant_imagecapture_constant_count; index++) {
        const char *name = revenant_imagecapture_constants[index][0];
        const char *expected = revenant_imagecapture_constants[index][1];
        void *symbol = dlsym(RTLD_DEFAULT, name);
        NSString *value = symbol ? (__bridge NSString *)*(void **)symbol : nil;
        if (value)
            found++;
        NSString *want = [NSString stringWithUTF8String:expected];
        if (negative)
            want = [want stringByAppendingString:@"-"];
        revenant_expect_true([NSString stringWithFormat:@"%s is the ImageCaptureCore value", name], [value isEqualToString:want],
                             [NSString stringWithFormat:@"found %@, expected %@", value ?: @"nothing", want]);
    }
    revenant_expect_integer(@"every ImageCaptureCore constant of the list is exported", found, revenant_imagecapture_constant_count);
}
