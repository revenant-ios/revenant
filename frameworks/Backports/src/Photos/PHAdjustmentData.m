#if defined(REVENANT_HOST_BUILD)
#define PHAdjustmentData RevenantPHAdjustmentData
#endif

#import <Photos/PHAdjustmentData.h>

@implementation PHAdjustmentData {
    NSString *_formatIdentifier;
    NSString *_formatVersion;
    NSData *_data;
}

- (instancetype)initWithFormatIdentifier:(NSString *)formatIdentifier formatVersion:(NSString *)formatVersion data:(NSData *)data
{
    if ((self = [super init])) {
        _formatIdentifier = [formatIdentifier copy];
        _formatVersion = [formatVersion copy];
        _data = data;
    }
    return self;
}

- (NSString *)formatIdentifier
{
    return _formatIdentifier;
}

- (NSString *)formatVersion
{
    return _formatVersion;
}

- (NSData *)data
{
    return _data;
}

@end
