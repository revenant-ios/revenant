#import "../Foundation/check.h"
#import "RevenantContactPickerLogic.h"

int main(int argc, char **argv)
{
    CNMutableContact *contact = [[CNMutableContact alloc] init];
    contact.givenName = @"Ada";
    contact.emailAddresses = @[[CNLabeledValue labeledValueWithLabel:CNLabelHome value:@"ada@example.com"],
                               [CNLabeledValue labeledValueWithLabel:CNLabelWork value:@"ada@work.example"]];
    contact.phoneNumbers = @[[CNLabeledValue labeledValueWithLabel:CNLabelPhoneNumberMobile value:[CNPhoneNumber phoneNumberWithStringValue:@"+1 555 0100"]]];
    NSArray *keys = @[CNContactGivenNameKey, CNContactEmailAddressesKey, CNContactPhoneNumbersKey, CNContactNoteKey];
    NSArray *properties = [RevenantContactPickerLogic propertiesOfContact:contact forKeys:keys];

    revenant_check(properties.count == 4, "a contact yields one property per labeled value and per filled single value",
                   [NSString stringWithFormat:@"%lu properties", (unsigned long)properties.count]);
    NSDictionary *first = properties.firstObject;
    revenant_check([first[@"key"] isEqualToString:CNContactGivenNameKey] && [first[@"value"] isEqualToString:@"Ada"] && first[@"identifier"] == nil,
                   "a single-value property has its key and value and no identifier", @"the given name differs");
    NSDictionary *home = properties[1];
    revenant_check([home[@"key"] isEqualToString:CNContactEmailAddressesKey] && [home[@"value"] isEqualToString:@"ada@example.com"]
                   && [home[@"identifier"] isEqualToString:contact.emailAddresses[0].identifier] && [home[@"label"] isEqualToString:CNLabelHome],
                   "a labeled value keeps the value, identifier and label that macOS reports", @"the home email differs");
    NSDictionary *work = properties[2];
    revenant_check([work[@"identifier"] isEqualToString:contact.emailAddresses[1].identifier] && [work[@"label"] isEqualToString:CNLabelWork],
                   "each labeled value of a multi-value key keeps its own identifier", @"the work email differs");
    revenant_check([properties[3][@"key"] isEqualToString:CNContactPhoneNumbersKey] && [[properties[3][@"value"] stringValue] isEqualToString:@"+1 555 0100"],
                   "a phone number is returned as the value macOS stores", @"the phone number differs");

    NSArray *none = [RevenantContactPickerLogic propertiesOfContact:contact forKeys:@[CNContactNoteKey]];
    revenant_check(none.count == 0, "an empty single value yields no property", [NSString stringWithFormat:@"%lu properties", (unsigned long)none.count]);

    NSPredicate *hasEmail = [NSPredicate predicateWithFormat:@"emailAddresses.@count > 0"];
    NSPredicate *oneEmail = [NSPredicate predicateWithFormat:@"emailAddresses.@count == 1"];
    revenant_check([RevenantContactPickerLogic contactIsEnabled:contact predicate:nil], "a missing enabling predicate enables every contact", @"a contact was disabled");
    revenant_check([RevenantContactPickerLogic contactIsEnabled:contact predicate:hasEmail], "an enabling predicate that matches enables the contact", @"a matching contact was disabled");
    revenant_check(![RevenantContactPickerLogic contactIsEnabled:contact predicate:[NSPredicate predicateWithFormat:@"phoneNumbers.@count == 0"]],
                   "an enabling predicate that does not match disables the contact", @"a non-matching contact was enabled");

    revenant_check(![RevenantContactPickerLogic contactSelectionReturnsContact:contact predicate:nil],
                   "without a selection predicate the card is shown, not the contact", @"the contact was returned at once");
    revenant_check(![RevenantContactPickerLogic contactSelectionReturnsContact:contact predicate:oneEmail],
                   "a selection predicate that does not match shows the card", @"the contact was returned for two emails");
    CNMutableContact *single = [contact mutableCopy];
    single.emailAddresses = @[[CNLabeledValue labeledValueWithLabel:CNLabelHome value:@"ada@example.com"]];
    revenant_check([RevenantContactPickerLogic contactSelectionReturnsContact:single predicate:oneEmail],
                   "a selection predicate that matches returns the contact", @"a matching contact was not returned");

    NSPredicate *emailKey = [NSPredicate predicateWithFormat:@"key == %@", CNContactEmailAddressesKey];
    NSDictionary *workEmail = properties[2];
    revenant_check([RevenantContactPickerLogic propertySelectionReturnsProperty:workEmail predicate:nil],
                   "without a property predicate the first selected property is returned", @"the property was not returned");
    revenant_check([RevenantContactPickerLogic propertySelectionReturnsProperty:workEmail predicate:emailKey],
                   "a property predicate that matches returns the property", @"a matching property was not returned");
    revenant_check(![RevenantContactPickerLogic propertySelectionReturnsProperty:properties[0] predicate:emailKey],
                   "a property predicate that does not match performs the default action", @"a non-matching property was returned");

    return revenant_finish();
}
