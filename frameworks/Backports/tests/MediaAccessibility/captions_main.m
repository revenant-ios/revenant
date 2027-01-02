#import <Foundation/Foundation.h>
#include <string.h>
#import <CoreGraphics/CoreGraphics.h>
#import <CoreText/CoreText.h>
#import <MediaAccessibility/MediaAccessibility.h>

static void print_color(const char *label, CGColorRef color)
{
    if (!color) {
        printf("%s NULL\n", label);
        return;
    }
    const CGFloat *components = CGColorGetComponents(color);
    size_t count = CGColorGetNumberOfComponents(color);
    printf("%s", label);
    for (size_t i = 0; i < count; i++) {
        printf(" %.4f", (double)components[i]);
    }
    printf(" alpha %.4f\n", (double)CGColorGetAlpha(color));
    CGColorRelease(color);
}

static void print_domain(MACaptionAppearanceDomain domain)
{
    MACaptionAppearanceBehavior behavior;
    printf("domain %d\n", (int)domain);
    printf("display %d\n", (int)MACaptionAppearanceGetDisplayType(domain));
    CFArrayRef preferred = MACaptionAppearanceCopyPreferredCaptioningMediaCharacteristics(domain);
    printf("preferred %ld\n", (long)CFArrayGetCount(preferred));
    CFRelease(preferred);
    behavior = -1;
    print_color("foreground", MACaptionAppearanceCopyForegroundColor(domain, &behavior));
    printf("foreground behavior %d\n", (int)behavior);
    behavior = -1;
    print_color("background", MACaptionAppearanceCopyBackgroundColor(domain, &behavior));
    printf("background behavior %d\n", (int)behavior);
    behavior = -1;
    print_color("window", MACaptionAppearanceCopyWindowColor(domain, &behavior));
    printf("window behavior %d\n", (int)behavior);
    behavior = -1;
    printf("foreground opacity %.4f behavior %d\n", (double)MACaptionAppearanceGetForegroundOpacity(domain, &behavior), (int)behavior);
    behavior = -1;
    printf("background opacity %.4f behavior %d\n", (double)MACaptionAppearanceGetBackgroundOpacity(domain, &behavior), (int)behavior);
    behavior = -1;
    printf("window opacity %.4f behavior %d\n", (double)MACaptionAppearanceGetWindowOpacity(domain, &behavior), (int)behavior);
    behavior = -1;
    printf("corner radius %.4f behavior %d\n", (double)MACaptionAppearanceGetWindowRoundedCornerRadius(domain, &behavior), (int)behavior);
    behavior = -1;
    printf("relative size %.4f behavior %d\n", (double)MACaptionAppearanceGetRelativeCharacterSize(domain, &behavior), (int)behavior);
    behavior = -1;
    printf("edge style %d behavior %d\n", (int)MACaptionAppearanceGetTextEdgeStyle(domain, &behavior), (int)behavior);
    for (int style = 0; style <= 7; style++) {
        behavior = -1;
        CTFontDescriptorRef font = MACaptionAppearanceCopyFontDescriptorForStyle(domain, &behavior, (MACaptionAppearanceFontStyle)style);
        CFStringRef name = font ? CTFontDescriptorCopyAttribute(font, kCTFontNameAttribute) : NULL;
        printf("font %d %s behavior %d\n", style, name ? [(__bridge NSString *)name UTF8String] : "NULL", (int)behavior);
        if (name) {
            CFRelease(name);
        }
        if (font) {
            CFRelease(font);
        }
    }
}

static char observer_token;
static int local_changes;
static int darwin_changes;

static void count_local(CFNotificationCenterRef center, void *observer, CFNotificationName name, const void *object, CFDictionaryRef info)
{
    local_changes++;
}

static void count_darwin(CFNotificationCenterRef center, void *observer, CFNotificationName name, const void *object, CFDictionaryRef info)
{
    darwin_changes++;
}

static void pump(void)
{
    CFRunLoopRunInMode(kCFRunLoopDefaultMode, 0.2, false);
}

static void clear_keys(void)
{
    CFStringRef domain = CFSTR("com.revenant.mediaaccessibility");
    CFStringRef keys[] = {CFSTR("DisplayType"), CFSTR("SelectedLanguages.User"), CFSTR("SelectedLanguages.Default")};
    for (size_t i = 0; i < sizeof(keys) / sizeof(keys[0]); i++) {
        CFPreferencesSetAppValue(keys[i], NULL, domain);
    }
    CFPreferencesAppSynchronize(domain);
}

int main(int argc, char **argv)
{
    @autoreleasepool {
        if (argc > 1 && strcmp(argv[1], "clear") == 0) {
            clear_keys();
            return 0;
        }
        clear_keys();
        local_changes = 0;
        darwin_changes = 0;
        CFNotificationCenterAddObserver(CFNotificationCenterGetLocalCenter(), &observer_token, count_local, kMACaptionAppearanceSettingsChangedNotification, NULL, CFNotificationSuspensionBehaviorDeliverImmediately);
        CFNotificationCenterAddObserver(CFNotificationCenterGetDarwinNotifyCenter(), &observer_token, count_darwin, kMACaptionAppearanceSettingsChangedNotification, NULL, CFNotificationSuspensionBehaviorDeliverImmediately);
        printf("constant %s\n", [(__bridge NSString *)MAMediaCharacteristicDescribesMusicAndSoundForAccessibility UTF8String]);
        printf("constant %s\n", [(__bridge NSString *)MAMediaCharacteristicTranscribesSpokenDialogForAccessibility UTF8String]);
        printf("constant %s\n", [(__bridge NSString *)MAMediaCharacteristicDescribesVideoForAccessibility UTF8String]);
        print_domain(kMACaptionAppearanceDomainDefault);
        print_domain(kMACaptionAppearanceDomainUser);
        CFArrayRef audible = MAAudibleMediaCopyPreferredCharacteristics();
        printf("audible %ld\n", (long)CFArrayGetCount(audible));
        CFRelease(audible);
        CFArrayRef defaults = MACaptionAppearanceCopySelectedLanguages(kMACaptionAppearanceDomainUser);
        printf("default languages %ld first is preferred %d\n", (long)CFArrayGetCount(defaults), [[(__bridge NSArray *)defaults firstObject] isEqualToString:[[NSLocale preferredLanguages] firstObject]]);
        CFRelease(defaults);
        printf("add language %d\n", (int)MACaptionAppearanceAddSelectedLanguage(kMACaptionAppearanceDomainUser, CFSTR("fr-CA")));
        pump();
        printf("changes after language add local %d darwin %d\n", local_changes, darwin_changes);
        printf("add language again %d\n", (int)MACaptionAppearanceAddSelectedLanguage(kMACaptionAppearanceDomainUser, CFSTR("fr-CA")));
        pump();
        printf("changes after same language local %d darwin %d\n", local_changes, darwin_changes);
        CFArrayRef languages = MACaptionAppearanceCopySelectedLanguages(kMACaptionAppearanceDomainUser);
        printf("languages %s\n", [[(__bridge NSArray *)languages description] stringByReplacingOccurrencesOfString:@"\n" withString:@""].UTF8String);
        CFRelease(languages);
        MACaptionAppearanceSetDisplayType(kMACaptionAppearanceDomainUser, kMACaptionAppearanceDisplayTypeAlwaysOn);
        pump();
        printf("user display after set %d\n", (int)MACaptionAppearanceGetDisplayType(kMACaptionAppearanceDomainUser));
        printf("default display after user set %d\n", (int)MACaptionAppearanceGetDisplayType(kMACaptionAppearanceDomainDefault));
        printf("changes after display set local %d darwin %d\n", local_changes, darwin_changes);
        MACaptionAppearanceSetDisplayType(kMACaptionAppearanceDomainUser, kMACaptionAppearanceDisplayTypeAlwaysOn);
        pump();
        printf("changes after same display local %d darwin %d\n", local_changes, darwin_changes);
        clear_keys();
        pump();
        CFNotificationCenterRemoveObserver(CFNotificationCenterGetLocalCenter(), &observer_token, kMACaptionAppearanceSettingsChangedNotification, NULL);
        CFNotificationCenterRemoveObserver(CFNotificationCenterGetDarwinNotifyCenter(), &observer_token, kMACaptionAppearanceSettingsChangedNotification, NULL);
    }
    return 0;
}
