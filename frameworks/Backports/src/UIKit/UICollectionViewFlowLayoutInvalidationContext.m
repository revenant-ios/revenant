#import <UIKit/UIKit.h>

@implementation UICollectionViewFlowLayoutInvalidationContext {
    BOOL _invalidateFlowLayoutDelegateMetrics;
    BOOL _invalidateFlowLayoutAttributes;
}

- (instancetype)init
{
    if ((self = [super init])) {
        _invalidateFlowLayoutDelegateMetrics = YES;
        _invalidateFlowLayoutAttributes = YES;
    }
    return self;
}

- (BOOL)invalidateFlowLayoutDelegateMetrics
{
    return _invalidateFlowLayoutDelegateMetrics;
}

- (void)setInvalidateFlowLayoutDelegateMetrics:(BOOL)flag
{
    _invalidateFlowLayoutDelegateMetrics = flag;
}

- (BOOL)invalidateFlowLayoutAttributes
{
    return _invalidateFlowLayoutAttributes;
}

- (void)setInvalidateFlowLayoutAttributes:(BOOL)flag
{
    _invalidateFlowLayoutAttributes = flag;
}

@end
