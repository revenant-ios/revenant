#import <Social/Social.h>

#pragma clang diagnostic ignored "-Wdeprecated-declarations"

@implementation SLComposeSheetConfigurationItem {
    NSString *_title;
    NSString *_value;
    BOOL _valuePending;
    SLComposeSheetConfigurationItemTapHandler _tapHandler;
}

- (instancetype)init
{
    return [super init];
}

- (NSString *)title
{
    return _title;
}

- (void)setTitle:(NSString *)title
{
    _title = [title copy];
}

- (NSString *)value
{
    return _value;
}

- (void)setValue:(NSString *)value
{
    _value = [value copy];
}

- (BOOL)valuePending
{
    return _valuePending;
}

- (void)setValuePending:(BOOL)valuePending
{
    _valuePending = valuePending;
}

- (SLComposeSheetConfigurationItemTapHandler)tapHandler
{
    return _tapHandler;
}

- (void)setTapHandler:(SLComposeSheetConfigurationItemTapHandler)tapHandler
{
    _tapHandler = [tapHandler copy];
}

@end
