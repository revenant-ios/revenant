#import <Foundation/Foundation.h>
#include <dlfcn.h>

int main(int argc, char **argv)
{
    @autoreleasepool {
        void *handle = dlopen("/System/Library/Frameworks/ImageCaptureCore.framework/ImageCaptureCore", RTLD_NOW);
        if (!handle)
            return 1;
        NSString *list = [NSString stringWithContentsOfFile:[NSString stringWithUTF8String:argv[1]] encoding:NSUTF8StringEncoding error:nil];
        for (NSString *name in [list componentsSeparatedByString:@"\n"]) {
            if (name.length == 0)
                continue;
            void *symbol = dlsym(handle, name.UTF8String);
            id value = symbol ? (__bridge id)*(void **)symbol : nil;
            if (![value isKindOfClass:[NSString class]]) {
                printf("%s\tabsent\n", name.UTF8String);
                continue;
            }
            NSData *bytes = [value dataUsingEncoding:NSUTF8StringEncoding];
            NSMutableString *hex = [NSMutableString string];
            const unsigned char *raw = bytes.bytes;
            for (NSUInteger index = 0; index < bytes.length; index++)
                [hex appendFormat:@"%02x", raw[index]];
            printf("%s\t%s\n", name.UTF8String, hex.UTF8String);
        }
    }
    return 0;
}
