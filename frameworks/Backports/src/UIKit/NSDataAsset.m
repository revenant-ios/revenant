#import <UIKit/UIKit.h>
#import "RevenantAssetLookup.h"

@implementation NSDataAsset {
    NSString *_name;
    NSData *_data;
    NSString *_typeIdentifier;
}

- (instancetype)initWithName:(NSString *)name
{
    return [self initWithName:name bundle:[NSBundle mainBundle]];
}

- (instancetype)initWithName:(NSString *)name bundle:(NSBundle *)bundle
{
    if (!name)
        [NSException raise:NSInternalInconsistencyException format:@"You cannot create an instance of NSDataAsset with a nil name."];
    RevenantAssetCatalog *catalog = RevenantAssetCatalogInBundle(bundle);
    RevenantAssetRendition *rendition = [catalog renditionNamed:name variant:RevenantAssetVariantForTraits(nil) layout:RevenantAssetLayoutRawData];
    NSData *data = [rendition dataPayload];
    if (!data)
        return nil;
    self = [super init];
    if (self) {
        _name = [name copy];
        _data = data;
        _typeIdentifier = rendition.typeIdentifier ?: @"public.data";
    }
    return self;
}

- (NSString *)name
{
    return _name;
}

- (NSData *)data
{
    return _data;
}

- (NSString *)typeIdentifier
{
    return _typeIdentifier;
}

- (id)copyWithZone:(NSZone *)zone
{
    return self;
}

- (NSString *)description
{
    return [NSString stringWithFormat:@"<%@: %p> name:'%@' typeIdentifier='%@' data=%p (length=%lu)", [self class], self, _name, _typeIdentifier, _data, (unsigned long)_data.length];
}

@end
