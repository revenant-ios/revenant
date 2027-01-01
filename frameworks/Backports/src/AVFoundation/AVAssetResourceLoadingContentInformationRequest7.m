#import <AVFoundation/AVAssetResourceLoader.h>

@implementation AVAssetResourceLoadingContentInformationRequest {
    NSString *_contentType;
    long long _contentLength;
    BOOL _byteRangeAccessSupported;
    NSDate *_renewalDate;
    BOOL _entireLengthAvailableOnDemand;
}

- (instancetype)revenant_init
{
    return [super init];
}

- (NSString *)contentType
{
    return _contentType;
}

- (void)setContentType:(NSString *)contentType
{
    _contentType = [contentType copy];
}

- (long long)contentLength
{
    return _contentLength;
}

- (void)setContentLength:(long long)contentLength
{
    _contentLength = contentLength;
}

- (BOOL)isByteRangeAccessSupported
{
    return _byteRangeAccessSupported;
}

- (void)setByteRangeAccessSupported:(BOOL)byteRangeAccessSupported
{
    _byteRangeAccessSupported = byteRangeAccessSupported;
}

- (NSArray<NSString *> *)allowedContentTypes
{
    return nil;
}

- (NSDate *)renewalDate
{
    return _renewalDate;
}

- (void)setRenewalDate:(NSDate *)renewalDate
{
    _renewalDate = [renewalDate copy];
}

- (BOOL)isEntireLengthAvailableOnDemand
{
    return _entireLengthAvailableOnDemand;
}

- (void)setEntireLengthAvailableOnDemand:(BOOL)entireLengthAvailableOnDemand
{
    _entireLengthAvailableOnDemand = entireLengthAvailableOnDemand;
}

@end
