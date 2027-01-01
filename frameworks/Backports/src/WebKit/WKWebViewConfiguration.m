#include "../revenant_impl.h"
#import "RevenantWebKit.h"

NSString *const BACKPORT_IMPL(WKErrorDomain) = @"WKErrorDomain";

@implementation WKProcessPool

+ (BOOL)supportsSecureCoding
{
    return YES;
}

- (instancetype)initWithCoder:(NSCoder *)coder
{
    return [super init];
}

- (void)encodeWithCoder:(NSCoder *)coder
{
}

@end

@implementation WKPreferences {
    CGFloat _minimumFontSize;
    BOOL _javaScriptCanOpenWindowsAutomatically;
    BOOL _javaScriptEnabled;
}

+ (BOOL)supportsSecureCoding
{
    return YES;
}

- (instancetype)init
{
    self = [super init];
    if (self)
        _javaScriptEnabled = YES;
    return self;
}

- (instancetype)initWithCoder:(NSCoder *)coder
{
    self = [self init];
    if (self) {
        _minimumFontSize = [coder decodeDoubleForKey:@"minimumFontSize"];
        _javaScriptCanOpenWindowsAutomatically = [coder decodeBoolForKey:@"javaScriptCanOpenWindowsAutomatically"];
        _javaScriptEnabled = [coder decodeBoolForKey:@"javaScriptEnabled"];
    }
    return self;
}

- (void)encodeWithCoder:(NSCoder *)coder
{
    [coder encodeDouble:_minimumFontSize forKey:@"minimumFontSize"];
    [coder encodeBool:_javaScriptCanOpenWindowsAutomatically forKey:@"javaScriptCanOpenWindowsAutomatically"];
    [coder encodeBool:_javaScriptEnabled forKey:@"javaScriptEnabled"];
}

- (CGFloat)minimumFontSize
{
    return _minimumFontSize;
}

- (void)setMinimumFontSize:(CGFloat)size
{
    _minimumFontSize = size;
}

- (BOOL)javaScriptCanOpenWindowsAutomatically
{
    return _javaScriptCanOpenWindowsAutomatically;
}

- (void)setJavaScriptCanOpenWindowsAutomatically:(BOOL)allowed
{
    _javaScriptCanOpenWindowsAutomatically = allowed;
}

- (BOOL)javaScriptEnabled
{
    return _javaScriptEnabled;
}

- (void)setJavaScriptEnabled:(BOOL)enabled
{
    _javaScriptEnabled = enabled;
}

@end

@implementation WKWebViewConfiguration {
    WKProcessPool *_processPool;
    WKPreferences *_preferences;
    WKUserContentController *_userContentController;
    WKWebsiteDataStore *_websiteDataStore;
    BOOL _suppressesIncrementalRendering;
    NSString *_applicationNameForUserAgent;
    BOOL _allowsAirPlayForMediaPlayback;
    BOOL _allowsInlineMediaPlayback;
    WKAudiovisualMediaTypes _mediaTypesRequiringUserActionForPlayback;
    WKDataDetectorTypes _dataDetectorTypes;
    BOOL _allowsPictureInPictureMediaPlayback;
    WKSelectionGranularity _selectionGranularity;
    BOOL _ignoresViewportScaleLimits;
}

+ (BOOL)supportsSecureCoding
{
    return YES;
}

- (instancetype)init
{
    self = [super init];
    if (self) {
        _processPool = [WKProcessPool alloc];
        _preferences = [[WKPreferences alloc] init];
        _userContentController = [[WKUserContentController alloc] init];
        _websiteDataStore = [WKWebsiteDataStore defaultDataStore];
        _allowsAirPlayForMediaPlayback = YES;
        _allowsInlineMediaPlayback = [UIDevice currentDevice].userInterfaceIdiom == UIUserInterfaceIdiomPad;
        _mediaTypesRequiringUserActionForPlayback = WKAudiovisualMediaTypeAll;
        _allowsPictureInPictureMediaPlayback = YES;
    }
    return self;
}

- (instancetype)initWithCoder:(NSCoder *)coder
{
    self = [self init];
    if (self) {
        _processPool = [coder decodeObjectOfClass:[WKProcessPool class] forKey:@"processPool"] ?: _processPool;
        _preferences = [coder decodeObjectOfClass:[WKPreferences class] forKey:@"preferences"] ?: _preferences;
        _userContentController = [coder decodeObjectOfClass:[WKUserContentController class] forKey:@"userContentController"] ?: _userContentController;
        _websiteDataStore = [coder decodeObjectOfClass:[WKWebsiteDataStore class] forKey:@"websiteDataStore"] ?: _websiteDataStore;
        _suppressesIncrementalRendering = [coder decodeBoolForKey:@"suppressesIncrementalRendering"];
        if ([coder containsValueForKey:@"applicationNameForUserAgent"])
            _applicationNameForUserAgent = [[coder decodeObjectOfClass:[NSString class] forKey:@"applicationNameForUserAgent"] copy];
        _allowsAirPlayForMediaPlayback = [coder decodeBoolForKey:@"allowsAirPlayForMediaPlayback"];
        _dataDetectorTypes = (WKDataDetectorTypes)[coder decodeIntegerForKey:@"dataDetectorTypes"];
        _allowsInlineMediaPlayback = [coder decodeBoolForKey:@"allowsInlineMediaPlayback"];
        _mediaTypesRequiringUserActionForPlayback = [coder decodeBoolForKey:@"mediaTypesRequiringUserActionForPlayback"];
        NSInteger granularity = [coder decodeIntegerForKey:@"selectionGranularity"];
        if (granularity == WKSelectionGranularityDynamic || granularity == WKSelectionGranularityCharacter)
            _selectionGranularity = granularity;
        _allowsPictureInPictureMediaPlayback = [coder decodeBoolForKey:@"allowsPictureInPictureMediaPlayback"];
        _ignoresViewportScaleLimits = [coder decodeBoolForKey:@"ignoresViewportScaleLimits"];
    }
    return self;
}

- (void)encodeWithCoder:(NSCoder *)coder
{
    [coder encodeObject:_processPool forKey:@"processPool"];
    [coder encodeObject:_preferences forKey:@"preferences"];
    [coder encodeObject:_userContentController forKey:@"userContentController"];
    [coder encodeObject:_websiteDataStore forKey:@"websiteDataStore"];
    [coder encodeBool:_suppressesIncrementalRendering forKey:@"suppressesIncrementalRendering"];
    if (_applicationNameForUserAgent)
        [coder encodeObject:_applicationNameForUserAgent forKey:@"applicationNameForUserAgent"];
    [coder encodeBool:_allowsAirPlayForMediaPlayback forKey:@"allowsAirPlayForMediaPlayback"];
    [coder encodeInteger:_dataDetectorTypes forKey:@"dataDetectorTypes"];
    [coder encodeBool:_allowsInlineMediaPlayback forKey:@"allowsInlineMediaPlayback"];
    [coder encodeBool:_mediaTypesRequiringUserActionForPlayback != WKAudiovisualMediaTypeNone forKey:@"mediaTypesRequiringUserActionForPlayback"];
    [coder encodeInteger:_selectionGranularity forKey:@"selectionGranularity"];
    [coder encodeBool:_allowsPictureInPictureMediaPlayback forKey:@"allowsPictureInPictureMediaPlayback"];
    [coder encodeBool:_ignoresViewportScaleLimits forKey:@"ignoresViewportScaleLimits"];
}

- (id)copyWithZone:(NSZone *)zone
{
    WKWebViewConfiguration *copy = [[[self class] alloc] init];
    copy->_processPool = _processPool;
    copy->_preferences = _preferences;
    copy->_userContentController = _userContentController;
    copy->_websiteDataStore = _websiteDataStore;
    copy->_suppressesIncrementalRendering = _suppressesIncrementalRendering;
    copy->_applicationNameForUserAgent = [_applicationNameForUserAgent copy];
    copy->_allowsAirPlayForMediaPlayback = _allowsAirPlayForMediaPlayback;
    copy->_allowsInlineMediaPlayback = _allowsInlineMediaPlayback;
    copy->_mediaTypesRequiringUserActionForPlayback = _mediaTypesRequiringUserActionForPlayback;
    copy->_dataDetectorTypes = _dataDetectorTypes;
    copy->_allowsPictureInPictureMediaPlayback = _allowsPictureInPictureMediaPlayback;
    copy->_selectionGranularity = _selectionGranularity;
    copy->_ignoresViewportScaleLimits = _ignoresViewportScaleLimits;
    return copy;
}

- (WKProcessPool *)processPool
{
    return _processPool;
}

- (void)setProcessPool:(WKProcessPool *)pool
{
    _processPool = pool;
}

- (WKPreferences *)preferences
{
    return _preferences;
}

- (void)setPreferences:(WKPreferences *)preferences
{
    _preferences = preferences;
}

- (WKUserContentController *)userContentController
{
    return _userContentController;
}

- (void)setUserContentController:(WKUserContentController *)controller
{
    _userContentController = controller;
}

- (WKWebsiteDataStore *)websiteDataStore
{
    return _websiteDataStore;
}

- (void)setWebsiteDataStore:(WKWebsiteDataStore *)store
{
    _websiteDataStore = store;
}

- (BOOL)suppressesIncrementalRendering
{
    return _suppressesIncrementalRendering;
}

- (void)setSuppressesIncrementalRendering:(BOOL)suppresses
{
    _suppressesIncrementalRendering = suppresses;
}

- (NSString *)applicationNameForUserAgent
{
    return _applicationNameForUserAgent;
}

- (void)setApplicationNameForUserAgent:(NSString *)name
{
    _applicationNameForUserAgent = [name copy];
}

- (BOOL)allowsAirPlayForMediaPlayback
{
    return _allowsAirPlayForMediaPlayback;
}

- (void)setAllowsAirPlayForMediaPlayback:(BOOL)allows
{
    _allowsAirPlayForMediaPlayback = allows;
}

- (BOOL)allowsInlineMediaPlayback
{
    return _allowsInlineMediaPlayback;
}

- (void)setAllowsInlineMediaPlayback:(BOOL)allows
{
    _allowsInlineMediaPlayback = allows;
}

- (WKAudiovisualMediaTypes)mediaTypesRequiringUserActionForPlayback
{
    return _mediaTypesRequiringUserActionForPlayback;
}

- (void)setMediaTypesRequiringUserActionForPlayback:(WKAudiovisualMediaTypes)types
{
    _mediaTypesRequiringUserActionForPlayback = types;
}

- (BOOL)mediaPlaybackRequiresUserAction
{
    return _mediaTypesRequiringUserActionForPlayback != WKAudiovisualMediaTypeNone;
}

- (void)setMediaPlaybackRequiresUserAction:(BOOL)requires
{
    _mediaTypesRequiringUserActionForPlayback = requires ? WKAudiovisualMediaTypeAll : WKAudiovisualMediaTypeNone;
}

- (BOOL)requiresUserActionForMediaPlayback
{
    return _mediaTypesRequiringUserActionForPlayback != WKAudiovisualMediaTypeNone;
}

- (void)setRequiresUserActionForMediaPlayback:(BOOL)requires
{
    _mediaTypesRequiringUserActionForPlayback = requires ? WKAudiovisualMediaTypeAll : WKAudiovisualMediaTypeNone;
}

- (BOOL)mediaPlaybackAllowsAirPlay
{
    return _allowsAirPlayForMediaPlayback;
}

- (void)setMediaPlaybackAllowsAirPlay:(BOOL)allows
{
    _allowsAirPlayForMediaPlayback = allows;
}

- (WKDataDetectorTypes)dataDetectorTypes
{
    return _dataDetectorTypes;
}

- (void)setDataDetectorTypes:(WKDataDetectorTypes)types
{
    _dataDetectorTypes = types;
}

- (BOOL)allowsPictureInPictureMediaPlayback
{
    return _allowsPictureInPictureMediaPlayback;
}

- (void)setAllowsPictureInPictureMediaPlayback:(BOOL)allows
{
    _allowsPictureInPictureMediaPlayback = allows;
}

- (WKSelectionGranularity)selectionGranularity
{
    return _selectionGranularity;
}

- (void)setSelectionGranularity:(WKSelectionGranularity)granularity
{
    _selectionGranularity = granularity;
}

- (BOOL)ignoresViewportScaleLimits
{
    return _ignoresViewportScaleLimits;
}

- (void)setIgnoresViewportScaleLimits:(BOOL)ignores
{
    _ignoresViewportScaleLimits = ignores;
}

@end
