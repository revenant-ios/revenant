#import <Foundation/Foundation.h>
#import <CoreGraphics/CoreGraphics.h>
#import <CoreText/CoreText.h>
#import <MediaAccessibility/MediaAccessibility.h>

static NSString *const revenant_ma_domain = @"com.revenant.mediaaccessibility";

static CFPropertyListRef revenant_ma_stored(NSString *key)
{
    return CFPreferencesCopyAppValue((__bridge CFStringRef)key, (__bridge CFStringRef)revenant_ma_domain);
}

static void revenant_ma_store(NSString *key, CFPropertyListRef value)
{
    CFPreferencesSetAppValue((__bridge CFStringRef)key, value, (__bridge CFStringRef)revenant_ma_domain);
    CFPreferencesAppSynchronize((__bridge CFStringRef)revenant_ma_domain);
}

static NSString *revenant_ma_scope(MACaptionAppearanceDomain domain)
{
    return domain == kMACaptionAppearanceDomainUser ? @"User" : @"Default";
}

static MACaptionAppearanceBehavior revenant_ma_behavior(MACaptionAppearanceDomain domain, NSInteger userBehavior)
{
    return domain == kMACaptionAppearanceDomainUser ? (MACaptionAppearanceBehavior)userBehavior : kMACaptionAppearanceBehaviorUseValue;
}

static void revenant_ma_set_behavior(MACaptionAppearanceBehavior *behavior, MACaptionAppearanceBehavior value)
{
    if (behavior) {
        *behavior = value;
    }
}

static CGColorRef revenant_ma_color(CGFloat red, CGFloat green, CGFloat blue, CGFloat alpha)
{
    CGColorSpaceRef space = CGColorSpaceCreateDeviceRGB();
    CGFloat components[4] = {red, green, blue, alpha};
    CGColorRef color = CGColorCreate(space, components);
    CGColorSpaceRelease(space);
    return color;
}

static void revenant_ma_post_settings_changed(void)
{
    CFNotificationCenterPostNotification(CFNotificationCenterGetLocalCenter(), kMACaptionAppearanceSettingsChangedNotification, NULL, NULL, true);
    CFNotificationCenterPostNotification(CFNotificationCenterGetDarwinNotifyCenter(), kMACaptionAppearanceSettingsChangedNotification, NULL, NULL, true);
}

static NSArray<NSString *> *revenant_ma_selection(NSString *identifier)
{
    NSString *base = [[identifier componentsSeparatedByString:@"-"] firstObject];
    return [base isEqualToString:identifier] ? @[identifier] : @[identifier, base];
}

static NSArray *revenant_ma_languages(NSString *name)
{
    CFArrayRef stored = (CFArrayRef)revenant_ma_stored(name);
    if (stored) {
        return CFBridgingRelease(stored);
    }
    NSString *preferred = [NSLocale preferredLanguages].firstObject;
    return preferred ? revenant_ma_selection(preferred) : @[];
}

static NSString *revenant_ma_language_key(MACaptionAppearanceDomain domain)
{
    return [@"SelectedLanguages." stringByAppendingString:revenant_ma_scope(domain)];
}

static NSString *const revenant_ma_display_key = @"DisplayType";
static NSString *const revenant_ma_videos_domain = @"com.apple.videos";
static NSString *const revenant_ma_closed_captioning_key = @"MovieClosedCaptioningEnabledSetting";

static NSString *const revenant_ma_font_names[] = {
    @".AppleSystemUIFontMedium",
    @".AppleSystemUIFontMonospaced-Regular",
    @"IowanOldStyle-Bold",
    @"Menlo-Bold",
    @"TrebuchetMS-Bold",
    @"AvenirNext-Medium",
    @".SavoyeLetPlainCC",
    @"Copperplate-Bold",
};

bool MACaptionAppearanceAddSelectedLanguage(MACaptionAppearanceDomain domain, CFStringRef language)
{
    NSString *identifier = (__bridge NSString *)language;
    if (identifier.length == 0) {
        return false;
    }
    NSArray<NSString *> *previous = revenant_ma_languages(revenant_ma_language_key(domain));
    NSArray<NSString *> *languages = revenant_ma_selection(identifier);
    revenant_ma_store(revenant_ma_language_key(domain), (__bridge CFArrayRef)languages);
    if (domain == kMACaptionAppearanceDomainUser && ![languages isEqualToArray:previous]) {
        revenant_ma_post_settings_changed();
    }
    return true;
}

CFArrayRef MACaptionAppearanceCopySelectedLanguages(MACaptionAppearanceDomain domain)
{
    return (CFArrayRef)CFBridgingRetain(revenant_ma_languages(revenant_ma_language_key(domain)));
}

MACaptionAppearanceDisplayType MACaptionAppearanceGetDisplayType(__unused MACaptionAppearanceDomain domain)
{
    NSNumber *stored = (__bridge_transfer NSNumber *)revenant_ma_stored(revenant_ma_display_key);
    if (stored) {
        return (MACaptionAppearanceDisplayType)stored.integerValue;
    }
    NSNumber *captioning = (__bridge_transfer NSNumber *)CFPreferencesCopyAppValue((__bridge CFStringRef)revenant_ma_closed_captioning_key,
        (__bridge CFStringRef)revenant_ma_videos_domain);
    return captioning.boolValue ? kMACaptionAppearanceDisplayTypeAlwaysOn : kMACaptionAppearanceDisplayTypeForcedOnly;
}

void MACaptionAppearanceSetDisplayType(MACaptionAppearanceDomain domain, MACaptionAppearanceDisplayType displayType)
{
    MACaptionAppearanceDisplayType previous = MACaptionAppearanceGetDisplayType(domain);
    revenant_ma_store(revenant_ma_display_key, (__bridge CFNumberRef)@(displayType));
    if (domain == kMACaptionAppearanceDomainUser && previous != displayType) {
        revenant_ma_post_settings_changed();
    }
}

CFArrayRef MACaptionAppearanceCopyPreferredCaptioningMediaCharacteristics(MACaptionAppearanceDomain domain)
{
    return (CFArrayRef)CFBridgingRetain(@[]);
}

CGColorRef MACaptionAppearanceCopyForegroundColor(MACaptionAppearanceDomain domain, MACaptionAppearanceBehavior *behavior)
{
    revenant_ma_set_behavior(behavior, revenant_ma_behavior(domain, 1));
    return revenant_ma_color(1, 1, 1, 1);
}

CGColorRef MACaptionAppearanceCopyBackgroundColor(MACaptionAppearanceDomain domain, MACaptionAppearanceBehavior *behavior)
{
    revenant_ma_set_behavior(behavior, revenant_ma_behavior(domain, 0));
    return revenant_ma_color(0, 0, 0, 1);
}

CGColorRef MACaptionAppearanceCopyWindowColor(MACaptionAppearanceDomain domain, MACaptionAppearanceBehavior *behavior)
{
    revenant_ma_set_behavior(behavior, revenant_ma_behavior(domain, 1));
    return revenant_ma_color(0, 0, 0, 1);
}

CGFloat MACaptionAppearanceGetForegroundOpacity(MACaptionAppearanceDomain domain, MACaptionAppearanceBehavior *behavior)
{
    revenant_ma_set_behavior(behavior, revenant_ma_behavior(domain, 1));
    return 1;
}

CGFloat MACaptionAppearanceGetBackgroundOpacity(MACaptionAppearanceDomain domain, MACaptionAppearanceBehavior *behavior)
{
    revenant_ma_set_behavior(behavior, revenant_ma_behavior(domain, 0));
    return 0;
}

CGFloat MACaptionAppearanceGetWindowOpacity(MACaptionAppearanceDomain domain, MACaptionAppearanceBehavior *behavior)
{
    revenant_ma_set_behavior(behavior, revenant_ma_behavior(domain, 0));
    return 0.5;
}

CGFloat MACaptionAppearanceGetWindowRoundedCornerRadius(MACaptionAppearanceDomain domain, MACaptionAppearanceBehavior *behavior)
{
    revenant_ma_set_behavior(behavior, revenant_ma_behavior(domain, 0));
    return 8;
}

CTFontDescriptorRef MACaptionAppearanceCopyFontDescriptorForStyle(MACaptionAppearanceDomain domain, MACaptionAppearanceBehavior *behavior,
    MACaptionAppearanceFontStyle fontStyle)
{
    NSUInteger index = (NSUInteger)fontStyle;
    if (index >= sizeof(revenant_ma_font_names) / sizeof(revenant_ma_font_names[0])) {
        index = kMACaptionAppearanceFontStyleDefault;
    }
    revenant_ma_set_behavior(behavior, revenant_ma_behavior(domain, 1));
    NSDictionary *attributes = @{(__bridge NSString *)kCTFontNameAttribute: revenant_ma_font_names[index]};
    return CTFontDescriptorCreateWithAttributes((__bridge CFDictionaryRef)attributes);
}

CGFloat MACaptionAppearanceGetRelativeCharacterSize(MACaptionAppearanceDomain domain, MACaptionAppearanceBehavior *behavior)
{
    revenant_ma_set_behavior(behavior, revenant_ma_behavior(domain, 1));
    return 1;
}

MACaptionAppearanceTextEdgeStyle MACaptionAppearanceGetTextEdgeStyle(MACaptionAppearanceDomain domain, MACaptionAppearanceBehavior *behavior)
{
    revenant_ma_set_behavior(behavior, revenant_ma_behavior(domain, 1));
    return kMACaptionAppearanceTextEdgeStyleNone;
}

CFArrayRef MAAudibleMediaCopyPreferredCharacteristics(void)
{
    return (CFArrayRef)CFBridgingRetain(@[]);
}
