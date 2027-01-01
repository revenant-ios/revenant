#import <AuthenticationServices/AuthenticationServices.h>
#import <UIKit/UIKit.h>
#import <WebKit/WebKit.h>

static NSData *archive(id object, NSString *name, NSString *folder)
{
    NSError *error = nil;
    NSData *data = [NSKeyedArchiver archivedDataWithRootObject:object requiringSecureCoding:YES error:&error];
    if (!data) {
        printf("%s: not archived\n", name.UTF8String);
        return nil;
    }
    [data writeToFile:[folder stringByAppendingPathComponent:name] atomically:YES];
    return data;
}

static id unarchive(Class cls, NSString *name, NSString *folder)
{
    NSData *data = [NSData dataWithContentsOfFile:[folder stringByAppendingPathComponent:name]];
    if (!data) {
        return nil;
    }
    NSKeyedUnarchiver *unarchiver = [[NSKeyedUnarchiver alloc] initForReadingFromData:data error:NULL];
    for (Class known in @[[WKProcessPool class], [WKPreferences class], [WKUserContentController class], [WKWebsiteDataStore class],
                          [WKWebViewConfiguration class], [ASPasswordCredential class]]) {
        [unarchiver setClass:known forClassName:NSStringFromClass(known)];
    }
    id object = [unarchiver decodeObjectOfClass:cls forKey:NSKeyedArchiveRootObjectKey];
    if (unarchiver.error) {
        printf("%s: %s %ld\n", name.UTF8String, unarchiver.error.domain.UTF8String, (long)unarchiver.error.code);
    }
    return object;
}

static void print_configuration(const char *name, WKWebViewConfiguration *configuration)
{
    printf("%s: agent=%s incremental=%d airplay=%d detectors=%lu inline=%d media=%lu granularity=%ld pip=%d zoom=%d persistent=%d\n", name,
           configuration.applicationNameForUserAgent.UTF8String ?: "none", configuration.suppressesIncrementalRendering,
           configuration.allowsAirPlayForMediaPlayback, (unsigned long)configuration.dataDetectorTypes, configuration.allowsInlineMediaPlayback,
           (unsigned long)configuration.mediaTypesRequiringUserActionForPlayback, (long)configuration.selectionGranularity,
           configuration.allowsPictureInPictureMediaPlayback, configuration.ignoresViewportScaleLimits, configuration.websiteDataStore.isPersistent);
    WKPreferences *preferences = configuration.preferences;
    printf("%s preferences: size=%.2f windows=%d scripts=%d\n", name, preferences.minimumFontSize,
           preferences.javaScriptCanOpenWindowsAutomatically, preferences.javaScriptEnabled);
}

static WKWebViewConfiguration *changed_configuration(void)
{
    WKWebViewConfiguration *configuration = [[WKWebViewConfiguration alloc] init];
    configuration.applicationNameForUserAgent = @"Example/2";
    configuration.suppressesIncrementalRendering = YES;
    configuration.allowsAirPlayForMediaPlayback = NO;
    configuration.dataDetectorTypes = WKDataDetectorTypeLink | WKDataDetectorTypePhoneNumber;
    configuration.allowsInlineMediaPlayback = NO;
    configuration.mediaTypesRequiringUserActionForPlayback = WKAudiovisualMediaTypeNone;
    configuration.selectionGranularity = WKSelectionGranularityCharacter;
    configuration.allowsPictureInPictureMediaPlayback = NO;
#ifdef ARCHIVED_SETTINGS_NEGATIVE_CONTROL
    configuration.ignoresViewportScaleLimits = NO;
#else
    configuration.ignoresViewportScaleLimits = YES;
#endif
    configuration.websiteDataStore = [WKWebsiteDataStore nonPersistentDataStore];
    configuration.preferences.minimumFontSize = 13.5;
    configuration.preferences.javaScriptCanOpenWindowsAutomatically = YES;
    configuration.preferences.javaScriptEnabled = NO;
    return configuration;
}

int main(int argc, char **argv)
{
    @autoreleasepool {
        NSString *folder = @(argv[2]);
        if (strcmp(argv[1], "write") == 0) {
            WKWebViewConfiguration *all = [[WKWebViewConfiguration alloc] init];
            all.mediaTypesRequiringUserActionForPlayback = WKAudiovisualMediaTypeAll;
            all.applicationNameForUserAgent = @"Example/1";
            archive(all, @"default", folder);
            archive(changed_configuration(), @"changed", folder);
            archive([ASPasswordCredential credentialWithUser:@"someone" password:@"secret"], @"credential", folder);
            return 0;
        }
        print_configuration("default", unarchive([WKWebViewConfiguration class], @"default", folder));
        print_configuration("changed", unarchive([WKWebViewConfiguration class], @"changed", folder));
        ASPasswordCredential *credential = unarchive([ASPasswordCredential class], @"credential", folder);
        printf("credential: user=%s password=%s secure=%d\n", credential.user.UTF8String, credential.password.UTF8String,
               [ASPasswordCredential supportsSecureCoding]);
    }
    return 0;
}
