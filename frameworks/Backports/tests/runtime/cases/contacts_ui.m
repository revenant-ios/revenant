#import "../app/revenant_check.h"
#import <UIKit/UIKit.h>
#import <Contacts/Contacts.h>
#import <ContactsUI/ContactsUI.h>
#import <AddressBook/AddressBook.h>
#import <AddressBookUI/AddressBookUI.h>

#pragma clang diagnostic ignored "-Wdeprecated-declarations"
#pragma clang diagnostic ignored "-Warc-performSelector-leaks"

@interface CNContactPickerViewController (RevenantCase) <ABPeoplePickerNavigationControllerDelegate, ABPersonViewControllerDelegate>
@end

@interface CNContactViewController (RevenantCase) <ABPersonViewControllerDelegate, ABUnknownPersonViewControllerDelegate>
@end

@interface RevenantPickerRowForCase : NSObject
@property (nonatomic, copy) NSString *title;
@property (nonatomic, copy) NSString *detail;
@property (nonatomic, assign) BOOL enabled;
@property (nonatomic, strong) id object;
@end

@interface RevenantPickerListForCase : UITableViewController
- (instancetype)initWithSections:(NSArray *)sections sectionTitles:(NSArray *)titles indexed:(BOOL)indexed multiple:(BOOL)multiple
                         chooser:(void (^)(id list, id row))chooser done:(void (^)(id list, NSArray *chosen))done cancel:(void (^)(id list))cancel;
@end

@interface RevenantContactsSingleDelegate : NSObject <CNContactPickerDelegate, CNContactViewControllerDelegate>
@property (nonatomic, strong) CNContact *contact;
@property (nonatomic, strong) CNContactProperty *property;
@property (nonatomic, strong) CNContact *completed;
@property (nonatomic, assign) BOOL cancelled;
@property (nonatomic, assign) BOOL allowDefault;
@property (nonatomic, assign) BOOL defaultAsked;
@end

@implementation RevenantContactsSingleDelegate
- (void)contactPicker:(CNContactPickerViewController *)picker didSelectContact:(CNContact *)contact { self.contact = contact; }
- (void)contactPicker:(CNContactPickerViewController *)picker didSelectContactProperty:(CNContactProperty *)property { self.property = property; }
- (void)contactPickerDidCancel:(CNContactPickerViewController *)picker { self.cancelled = YES; }
- (BOOL)contactViewController:(CNContactViewController *)viewController shouldPerformDefaultActionForContactProperty:(CNContactProperty *)property
{
    self.defaultAsked = YES;
    return self.allowDefault;
}
- (void)contactViewController:(CNContactViewController *)viewController didCompleteWithContact:(CNContact *)contact { self.completed = contact; }
@end

@interface RevenantContactsPluralDelegate : NSObject <CNContactPickerDelegate>
@property (nonatomic, copy) NSArray *contacts;
@end

@implementation RevenantContactsPluralDelegate
- (void)contactPicker:(CNContactPickerViewController *)picker didSelectContacts:(NSArray<CNContact *> *)contacts { self.contacts = contacts; }
@end

static void revenant_flag(NSString *check, BOOL ok, NSString *detail, int negative)
{
    revenant_expect_true(check, ok != (BOOL)negative, detail);
}

static ABRecordRef revenant_person(NSString *given, NSArray<NSString *> *emails)
{
    ABRecordRef person = ABPersonCreate();
    ABRecordSetValue(person, kABPersonFirstNameProperty, (__bridge CFTypeRef)given, NULL);
    ABMultiValueRef values = ABMultiValueCreateMutable(kABMultiStringPropertyType);
    for (NSString *email in emails)
        ABMultiValueAddValueAndLabel(values, (__bridge CFTypeRef)email, kABHomeLabel, NULL);
    ABRecordSetValue(person, kABPersonEmailProperty, values, NULL);
    CFRelease(values);
    return (ABRecordRef)CFAutorelease(person);
}

static ABMultiValueIdentifier revenant_identifier(ABRecordRef person, CFIndex index)
{
    ABMultiValueRef values = ABRecordCopyValue(person, kABPersonEmailProperty);
    ABMultiValueIdentifier identifier = index < ABMultiValueGetCount(values) ? ABMultiValueGetIdentifierAtIndex(values, index) : kABMultiValueInvalidIdentifier;
    if (values)
        CFRelease(values);
    return identifier;
}

static NSString *revenant_given(ABRecordRef person)
{
    return person ? (__bridge_transfer NSString *)ABRecordCopyValue(person, kABPersonFirstNameProperty) : nil;
}

static void revenant_pump(NSTimeInterval seconds)
{
    NSDate *deadline = [NSDate dateWithTimeIntervalSinceNow:seconds];
    while ([deadline timeIntervalSinceNow] > 0)
        [[NSRunLoop currentRunLoop] runMode:NSDefaultRunLoopMode beforeDate:[NSDate dateWithTimeIntervalSinceNow:0.05]];
}

static id revenant_child(UIViewController *controller, Class kind)
{
    for (UIViewController *child in controller.childViewControllers) {
        if ([child isKindOfClass:kind])
            return child;
    }
    return nil;
}

REVENANT_CASE(contacts_ui)
{
    revenant_text_host();
    Class pickerClass = NSClassFromString(@"CNContactPickerViewController");
    Class cardClass = NSClassFromString(@"CNContactViewController");
    revenant_flag(@"the ContactsUI classes resolve to the backport", pickerClass != nil && cardClass != nil, @"a class is missing", negative);
    if (!pickerClass || !cardClass)
        return;

    UIViewController *root = [[UIViewController alloc] init];
    UIWindow *window = [[UIWindow alloc] initWithFrame:[[UIScreen mainScreen] bounds]];
    window.rootViewController = root;
    [window makeKeyAndVisible];

    RevenantContactsSingleDelegate *single = [[RevenantContactsSingleDelegate alloc] init];
    CNContactPickerViewController *picker = [[CNContactPickerViewController alloc] init];
    picker.delegate = single;
    picker.displayedPropertyKeys = @[CNContactGivenNameKey, CNContactEmailAddressesKey];
    [root presentViewController:picker animated:NO completion:nil];
    [picker.view layoutIfNeeded];
    ABPeoplePickerNavigationController *people = revenant_child(picker, [ABPeoplePickerNavigationController class]);
    revenant_flag(@"a picker without plural delegate methods presents the system people picker",
                  people != nil && picker.presentingViewController == root, @"no ABPeoplePickerNavigationController child", negative);
    NSArray *shown = people.displayedProperties;
    revenant_flag(@"displayedPropertyKeys become displayedProperties",
                  [shown isEqualToArray:@[@(kABPersonFirstNameProperty), @(kABPersonEmailProperty)]], [shown description] ?: @"nil", negative);

    ABRecordRef oneEmail = revenant_person(@"Grace", @[@"grace@example.com"]);
    ABRecordRef twoEmails = revenant_person(@"Linus", @[@"linus@example.com", @"linus@work.example"]);

    BOOL continuesWithoutPredicate = [picker peoplePickerNavigationController:people shouldContinueAfterSelectingPerson:oneEmail];
    revenant_flag(@"without a selection predicate the card is shown", continuesWithoutPredicate && single.contact == nil,
                  single.contact ? @"the contact was returned" : @"the card was not shown", negative);

    picker.predicateForSelectionOfContact = [NSPredicate predicateWithFormat:@"emailAddresses.@count == 1"];
    BOOL continuesForTwo = [picker peoplePickerNavigationController:people shouldContinueAfterSelectingPerson:twoEmails];
    revenant_flag(@"a selection predicate that does not match shows the card", continuesForTwo && single.contact == nil,
                  @"the card was not shown for two emails", negative);

    BOOL continuesForOne = [picker peoplePickerNavigationController:people shouldContinueAfterSelectingPerson:oneEmail];
    revenant_flag(@"a selection predicate that matches returns the contact", !continuesForOne && [single.contact.givenName isEqualToString:@"Grace"],
                  single.contact.givenName ?: @"no contact", negative);
    revenant_flag(@"the returned contact carries the translated email", [single.contact.emailAddresses.firstObject.value isEqualToString:@"grace@example.com"],
                  single.contact.emailAddresses.firstObject.value ?: @"no email", negative);
    revenant_pump(1.0);
    revenant_flag(@"the picker dismisses itself after a contact is picked", picker.presentingViewController == nil,
                  @"the picker stayed presented", negative);

    picker.predicateForSelectionOfProperty = [NSPredicate predicateWithFormat:@"key == %@", CNContactEmailAddressesKey];
    BOOL continuesForProperty = [picker personViewController:[[ABPersonViewController alloc] init] shouldPerformDefaultActionForPerson:twoEmails property:kABPersonEmailProperty
                                                  identifier:revenant_identifier(twoEmails, 1)];
    revenant_flag(@"a property predicate that matches returns the property, not its default action",
                  !continuesForProperty && [single.property.key isEqualToString:CNContactEmailAddressesKey] && [single.property.value isEqualToString:@"linus@work.example"],
                  single.property.value ?: @"no property", negative);
    revenant_flag(@"the returned property carries its identifier", single.property.identifier.length > 0, @"no identifier", negative);

    picker.predicateForSelectionOfProperty = [NSPredicate predicateWithFormat:@"key == %@", CNContactPhoneNumbersKey];
    single.property = nil;
    BOOL defaultForEmail = [picker personViewController:[[ABPersonViewController alloc] init] shouldPerformDefaultActionForPerson:oneEmail property:kABPersonEmailProperty
                                             identifier:revenant_identifier(oneEmail, 0)];
    revenant_flag(@"a property predicate that does not match performs the default action", defaultForEmail && single.property == nil,
                  @"the default action was not performed", negative);

    CNContactPickerViewController *cancelling = [[CNContactPickerViewController alloc] init];
    RevenantContactsSingleDelegate *cancelDelegate = [[RevenantContactsSingleDelegate alloc] init];
    cancelling.delegate = cancelDelegate;
    [root presentViewController:cancelling animated:NO completion:nil];
    [cancelling.view layoutIfNeeded];
    ABPeoplePickerNavigationController *cancelPeople = revenant_child(cancelling, [ABPeoplePickerNavigationController class]);
    [cancelling peoplePickerNavigationControllerDidCancel:cancelPeople];
    revenant_pump(1.0);
    revenant_flag(@"cancelling calls the delegate and the picker dismisses itself",
                  cancelDelegate.cancelled && cancelling.presentingViewController == nil, cancelDelegate.cancelled ? @"the picker stayed presented" : @"no cancel call", negative);

    CNContactPickerViewController *multi = [[CNContactPickerViewController alloc] init];
    RevenantContactsPluralDelegate *plural = [[RevenantContactsPluralDelegate alloc] init];
    multi.delegate = plural;
    [root presentViewController:multi animated:NO completion:nil];
    [multi.view layoutIfNeeded];
    UINavigationController *listNav = revenant_child(multi, [UINavigationController class]);
    UIViewController *list = listNav.topViewController;
    revenant_flag(@"a plural delegate method presents a contact list with its bar buttons",
                  [list isKindOfClass:NSClassFromString(@"RevenantContactPickerList")] && list.navigationItem.rightBarButtonItem != nil && list.navigationItem.leftBarButtonItem != nil,
                  NSStringFromClass([list class]) ?: @"no list", negative);
    [multi dismissViewControllerAnimated:NO completion:nil];
    revenant_pump(0.5);

    Class rowClass = NSClassFromString(@"RevenantContactPickerRow");
    NSMutableArray *rows = [NSMutableArray array];
    CNMutableContact *ada = [[CNMutableContact alloc] init];
    ada.givenName = @"Ada";
    CNMutableContact *grace = [[CNMutableContact alloc] init];
    grace.givenName = @"Grace";
    for (CNContact *contact in @[ada, grace]) {
        RevenantPickerRowForCase *row = [[(Class)rowClass alloc] init];
        row.title = [CNContactFormatter stringFromContact:contact style:CNContactFormatterStyleFullName];
        row.enabled = YES;
        row.object = contact;
        [rows addObject:row];
    }
    __block NSArray *chosen = nil;
    __block BOOL cancelledList = NO;
    RevenantPickerListForCase *picked = [[NSClassFromString(@"RevenantContactPickerList") alloc] initWithSections:@[rows] sectionTitles:@[@"A"] indexed:NO multiple:YES
        chooser:^(id l, id row) { }
        done:^(id l, NSArray *objects) { chosen = objects; }
        cancel:^(id l) { cancelledList = YES; }];
    UITableView *table = picked.tableView;
    [picked tableView:table didSelectRowAtIndexPath:[NSIndexPath indexPathForRow:0 inSection:0]];
    [picked tableView:table didSelectRowAtIndexPath:[NSIndexPath indexPathForRow:1 inSection:0]];
    [picked tableView:table didSelectRowAtIndexPath:[NSIndexPath indexPathForRow:1 inSection:0]];
    UIBarButtonItem *done = picked.navigationItem.rightBarButtonItem;
    [done.target performSelector:done.action withObject:done];
    revenant_flag(@"multiple selection toggles rows and Done returns the chosen contacts",
                  chosen.count == 1 && chosen.firstObject == ada, [NSString stringWithFormat:@"%lu chosen", (unsigned long)chosen.count], negative);

    CNContactViewController *newCard = [CNContactViewController viewControllerForNewContact:nil];
    [root presentViewController:newCard animated:NO completion:nil];
    [newCard.view layoutIfNeeded];
    ABNewPersonViewController *newPerson = revenant_child(newCard, [ABNewPersonViewController class]);
    revenant_flag(@"a new contact is the system's new-person screen", newPerson != nil && newCard.navigationItem == newPerson.navigationItem,
                  NSStringFromClass([newCard.childViewControllers.firstObject class]) ?: @"no child", negative);
    RevenantContactsSingleDelegate *cardDelegate = [[RevenantContactsSingleDelegate alloc] init];
    newCard.delegate = cardDelegate;
    CNMutableContact *prefilled = [[CNMutableContact alloc] init];
    prefilled.givenName = @"Grace";
    CNContactViewController *prefilledCard = [CNContactViewController viewControllerForNewContact:prefilled];
    [prefilledCard.view layoutIfNeeded];
    ABNewPersonViewController *prefilledPerson = revenant_child(prefilledCard, [ABNewPersonViewController class]);
    revenant_flag(@"a new contact shows the contact it was given", [revenant_given(prefilledPerson.displayedPerson) isEqualToString:@"Grace"],
                  revenant_given(prefilledPerson.displayedPerson) ?: @"no name", negative);
    prefilledCard.delegate = cardDelegate;
    [prefilledPerson.newPersonViewDelegate newPersonViewController:prefilledPerson didCompleteWithNewPerson:prefilledPerson.displayedPerson];
    revenant_flag(@"completing a new contact reports the contact", [cardDelegate.completed.givenName isEqualToString:@"Grace"],
                  cardDelegate.completed.givenName ?: @"no completion", negative);
    [root dismissViewControllerAnimated:NO completion:nil];
    revenant_pump(0.5);

    CNMutableContact *stranger = [[CNMutableContact alloc] init];
    stranger.givenName = @"Ada";
    stranger.emailAddresses = @[[CNLabeledValue labeledValueWithLabel:CNLabelHome value:@"ada@example.com"]];
    CNContactViewController *unknownCard = [CNContactViewController viewControllerForUnknownContact:stranger];
    [root presentViewController:unknownCard animated:NO completion:nil];
    [unknownCard.view layoutIfNeeded];
    ABUnknownPersonViewController *unknown = revenant_child(unknownCard, [ABUnknownPersonViewController class]);
    revenant_flag(@"an unknown contact is the system's unknown-person screen, which does not edit",
                  unknown != nil && !unknownCard.allowsEditing && unknownCard.allowsActions, NSStringFromClass([unknownCard.childViewControllers.firstObject class]) ?: @"no child", negative);
    unknownCard.alternateName = @"Ada L.";
    unknownCard.message = @"Met at a conference";
    revenant_flag(@"alternateName and message reach the unknown-person screen",
                  [unknown.alternateName isEqualToString:@"Ada L."] && [unknown.message isEqualToString:@"Met at a conference"], unknown.alternateName ?: @"nil", negative);
    unknownCard.delegate = cardDelegate;
    [unknown.unknownPersonViewDelegate unknownPersonViewController:unknown didResolveToPerson:unknown.displayedPerson];
    revenant_flag(@"an unknown contact that resolves reports the contact", [cardDelegate.completed.givenName isEqualToString:@"Ada"],
                  cardDelegate.completed.givenName ?: @"no completion", negative);
    [root dismissViewControllerAnimated:NO completion:nil];
    revenant_pump(0.5);

    CNContactViewController *known = [CNContactViewController viewControllerForContact:stranger];
    [root presentViewController:known animated:NO completion:nil];
    [known.view layoutIfNeeded];
    ABPersonViewController *card = revenant_child(known, [ABPersonViewController class]);
    revenant_flag(@"a known contact shows the system's person screen, which edits and acts",
                  card != nil && known.allowsEditing && known.allowsActions, NSStringFromClass([known.childViewControllers.firstObject class]) ?: @"no child", negative);
    revenant_flag(@"the person screen displays the contact", [revenant_given(card.displayedPerson) isEqualToString:@"Ada"],
                  revenant_given(card.displayedPerson) ?: @"no name", negative);
    known.displayedPropertyKeys = @[CNContactGivenNameKey];
    revenant_flag(@"displayedPropertyKeys reach the person screen", card.displayedProperties.count == 1,
                  [card.displayedProperties description] ?: @"nil", negative);
    known.delegate = cardDelegate;
    cardDelegate.allowDefault = NO;
    BOOL performed = [known personViewController:card shouldPerformDefaultActionForPerson:card.displayedPerson property:kABPersonEmailProperty
                                      identifier:revenant_identifier(card.displayedPerson, 0)];
    revenant_flag(@"the delegate decides the default action of a property", !performed && cardDelegate.defaultAsked,
                  cardDelegate.defaultAsked ? @"the delegate answered" : @"the delegate was not asked", negative);
    known.delegate = nil;
    BOOL defaultWithoutDelegate = [known personViewController:card shouldPerformDefaultActionForPerson:card.displayedPerson property:kABPersonEmailProperty
                                                   identifier:revenant_identifier(card.displayedPerson, 0)];
    revenant_flag(@"without a delegate the default action is performed", defaultWithoutDelegate, @"the default action was refused", negative);
    revenant_flag(@"the required keys include the given name", [[(id)[CNContactViewController descriptorForRequiredKeys] valueForKey:@"keys"] containsObject:CNContactGivenNameKey],
                  @"the given name is not a required key", negative);
    [root dismissViewControllerAnimated:NO completion:nil];
    revenant_pump(0.5);
    window.hidden = YES;
}
