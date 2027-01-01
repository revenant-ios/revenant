#import "RevenantContactsUI.h"

@implementation RevenantContactsUIBridge

+ (CNContact *)contactForRecord:(ABRecordRef)record
{
    return [RevenantContactsBook contactWithRecord:record keys:[NSSet setWithArray:[RevenantContacts contactKeys]] unify:YES mutable:NO];
}

+ (ABMultiValueIdentifier)addressBookIdentifierOfContact:(CNContact *)contact key:(NSString *)key identifier:(NSString *)identifier
{
    id values = [contact valueForKey:key];
    if (![values isKindOfClass:[NSArray class]] || !identifier)
        return kABMultiValueInvalidIdentifier;
    for (CNLabeledValue *labeled in values) {
        if ([labeled.identifier isEqualToString:identifier])
            return [labeled revenant_addressBookIdentifier];
    }
    return kABMultiValueInvalidIdentifier;
}

+ (CNContactProperty *)propertyOfContact:(CNContact *)contact property:(ABPropertyID)property identifier:(ABMultiValueIdentifier)identifier
{
    NSString *key = [RevenantContacts keyForProperty:property];
    if (!key)
        return nil;
    id values = [contact valueForKey:key];
    if (![values isKindOfClass:[NSArray class]])
        return values ? [CNContactProperty revenant_propertyWithContact:contact key:key value:values identifier:nil label:nil] : nil;
    for (CNLabeledValue *labeled in values) {
        if ([labeled revenant_addressBookIdentifier] == identifier)
            return [CNContactProperty revenant_propertyWithContact:contact key:key value:labeled.value identifier:labeled.identifier label:labeled.label];
    }
    return nil;
}

@end
