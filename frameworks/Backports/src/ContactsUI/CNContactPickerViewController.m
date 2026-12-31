#import "RevenantContactsUI.h"

#pragma clang diagnostic ignored "-Wdeprecated-declarations"
#pragma clang diagnostic ignored "-Wincomplete-implementation"

@interface CNContactPickerViewController () <ABPeoplePickerNavigationControllerDelegate, ABPersonViewControllerDelegate>
@end

@implementation CNContactPickerViewController {
    NSArray<NSString *> *_displayedPropertyKeys;
    __weak id<CNContactPickerDelegate> _delegate;
    NSPredicate *_predicateForEnablingContact;
    NSPredicate *_predicateForSelectionOfContact;
    NSPredicate *_predicateForSelectionOfProperty;
    ABAddressBookRef _book;
}

@synthesize displayedPropertyKeys = _displayedPropertyKeys;
@synthesize delegate = _delegate;
@synthesize predicateForEnablingContact = _predicateForEnablingContact;
@synthesize predicateForSelectionOfContact = _predicateForSelectionOfContact;
@synthesize predicateForSelectionOfProperty = _predicateForSelectionOfProperty;

- (void)dealloc
{
    if (_book)
        CFRelease(_book);
}

- (ABAddressBookRef)revenant_addressBook
{
    if (!_book)
        _book = [RevenantContactsBook createBook:NULL];
    return _book;
}

- (NSArray<NSString *> *)revenant_keys
{
    return _displayedPropertyKeys ?: [RevenantContacts contactKeys];
}

- (NSArray<NSNumber *> *)revenant_displayedProperties
{
    if (!_displayedPropertyKeys)
        return nil;
    NSMutableArray *properties = [NSMutableArray array];
    for (NSString *key in _displayedPropertyKeys) {
        ABPropertyID property = [RevenantContacts propertyForKey:key];
        if (property != kABPropertyInvalidID)
            [properties addObject:@(property)];
    }
    return properties;
}

- (BOOL)revenant_selectsMultipleContacts
{
    return [_delegate respondsToSelector:@selector(contactPicker:didSelectContacts:)];
}

- (BOOL)revenant_selectsMultipleProperties
{
    return [_delegate respondsToSelector:@selector(contactPicker:didSelectContactProperties:)];
}

- (void)viewDidLoad
{
    [super viewDidLoad];
    if (self.revenant_selectsMultipleContacts || self.revenant_selectsMultipleProperties || _predicateForEnablingContact)
        [self revenant_showList];
    else
        [self revenant_showPeoplePicker];
}

- (void)revenant_embed:(UIViewController *)child
{
    [self addChildViewController:child];
    child.view.frame = self.view.bounds;
    child.view.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    [self.view addSubview:child.view];
    [child didMoveToParentViewController:self];
}

- (void)revenant_showPeoplePicker
{
    ABPeoplePickerNavigationController *people = [[ABPeoplePickerNavigationController alloc] init];
    people.addressBook = [self revenant_addressBook];
    people.displayedProperties = [self revenant_displayedProperties];
    people.peoplePickerDelegate = self;
    [self revenant_embed:people];
}

- (CNContact *)revenant_contactForRecord:(ABRecordRef)record
{
    return [RevenantContactsUIBridge contactForRecord:record];
}

- (ABRecordRef)revenant_recordForContact:(CNContact *)contact
{
    return ABAddressBookGetPersonWithRecordID([self revenant_addressBook], (ABRecordID)[contact.identifier intValue]);
}

- (CNContactProperty *)revenant_propertyOfContact:(CNContact *)contact property:(ABPropertyID)property identifier:(ABMultiValueIdentifier)identifier
{
    return [RevenantContactsUIBridge propertyOfContact:contact property:property identifier:identifier];
}

- (void)revenant_close
{
    if (self.presentingViewController)
        [self dismissViewControllerAnimated:YES completion:nil];
    else
        [self.navigationController popViewControllerAnimated:YES];
}

- (void)revenant_finishWithContact:(CNContact *)contact
{
    id<CNContactPickerDelegate> delegate = _delegate;
    if ([delegate respondsToSelector:@selector(contactPicker:didSelectContact:)])
        [delegate contactPicker:self didSelectContact:contact];
    [self revenant_close];
}

- (void)revenant_finishWithProperty:(CNContactProperty *)property
{
    id<CNContactPickerDelegate> delegate = _delegate;
    if ([delegate respondsToSelector:@selector(contactPicker:didSelectContactProperty:)])
        [delegate contactPicker:self didSelectContactProperty:property];
    [self revenant_close];
}

- (void)revenant_cancel
{
    id<CNContactPickerDelegate> delegate = _delegate;
    if ([delegate respondsToSelector:@selector(contactPickerDidCancel:)])
        [delegate contactPickerDidCancel:self];
    [self revenant_close];
}

- (BOOL)revenant_selectProperty:(ABPropertyID)property ofPerson:(ABRecordRef)person identifier:(ABMultiValueIdentifier)identifier
{
    CNContactProperty *chosen = [self revenant_propertyOfContact:[self revenant_contactForRecord:person] property:property identifier:identifier];
    if (!chosen || ![RevenantContactPickerLogic propertySelectionReturnsProperty:chosen predicate:_predicateForSelectionOfProperty])
        return YES;
    [self revenant_finishWithProperty:chosen];
    return NO;
}

- (void)peoplePickerNavigationControllerDidCancel:(ABPeoplePickerNavigationController *)peoplePicker
{
    [self revenant_cancel];
}

- (BOOL)peoplePickerNavigationController:(ABPeoplePickerNavigationController *)peoplePicker shouldContinueAfterSelectingPerson:(ABRecordRef)person
{
    CNContact *contact = [self revenant_contactForRecord:person];
    if (![RevenantContactPickerLogic contactSelectionReturnsContact:contact predicate:_predicateForSelectionOfContact])
        return YES;
    [self revenant_finishWithContact:contact];
    return NO;
}

- (BOOL)peoplePickerNavigationController:(ABPeoplePickerNavigationController *)peoplePicker shouldContinueAfterSelectingPerson:(ABRecordRef)person property:(ABPropertyID)property identifier:(ABMultiValueIdentifier)identifier
{
    return [self revenant_selectProperty:property ofPerson:person identifier:identifier];
}

- (BOOL)personViewController:(ABPersonViewController *)personViewController shouldPerformDefaultActionForPerson:(ABRecordRef)person property:(ABPropertyID)property identifier:(ABMultiValueIdentifier)identifier
{
    return [self revenant_selectProperty:property ofPerson:person identifier:identifier];
}

- (NSArray<CNContact *> *)revenant_allContacts
{
    NSMutableArray *contacts = [NSMutableArray array];
    NSMutableSet *taken = [NSMutableSet set];
    CFArrayRef people = ABAddressBookCopyArrayOfAllPeople([self revenant_addressBook]);
    for (CFIndex index = 0; people && index < CFArrayGetCount(people); index++) {
        ABRecordRef record = (ABRecordRef)CFArrayGetValueAtIndex(people, index);
        NSString *identifier = [NSString stringWithFormat:@"%d", (int)ABRecordGetRecordID(record)];
        if ([taken containsObject:identifier])
            continue;
        CNContact *contact = [self revenant_contactForRecord:record];
        [taken addObject:identifier];
        [taken addObjectsFromArray:[contact revenant_linkedIdentifiers]];
        [contacts addObject:contact];
    }
    if (people)
        CFRelease(people);
    return contacts;
}

- (NSString *)revenant_titleOfValue:(id)value
{
    if ([value isKindOfClass:[NSString class]])
        return value;
    if ([value isKindOfClass:[CNPhoneNumber class]])
        return [value stringValue];
    if ([value isKindOfClass:[CNPostalAddress class]])
        return [CNPostalAddressFormatter stringFromPostalAddress:value style:CNPostalAddressFormatterStyleMailingAddress];
    return [value description];
}

- (NSArray *)revenant_contactSectionsWithTitles:(NSArray **)titles
{
    UILocalizedIndexedCollation *collation = [UILocalizedIndexedCollation currentCollation];
    NSMutableArray *buckets = [NSMutableArray array];
    for (NSUInteger index = 0; index < collation.sectionTitles.count; index++)
        [buckets addObject:[NSMutableArray array]];
    for (CNContact *contact in [self revenant_allContacts]) {
        RevenantContactPickerRow *row = [[RevenantContactPickerRow alloc] init];
        row.title = [CNContactFormatter stringFromContact:contact style:CNContactFormatterStyleFullName] ?: @"";
        row.enabled = [RevenantContactPickerLogic contactIsEnabled:contact predicate:_predicateForEnablingContact];
        row.object = contact;
        [buckets[[collation sectionForObject:row collationStringSelector:@selector(title)]] addObject:row];
    }
    NSMutableArray *sections = [NSMutableArray array];
    for (NSMutableArray *bucket in buckets)
        [sections addObject:[collation sortedArrayFromArray:bucket collationStringSelector:@selector(title)]];
    *titles = collation.sectionTitles;
    return sections;
}

- (NSArray *)revenant_propertySectionsWithTitles:(NSArray **)titles
{
    NSMutableArray *sections = [NSMutableArray array];
    NSMutableArray *names = [NSMutableArray array];
    for (CNContact *contact in [self revenant_allContacts]) {
        NSMutableArray *rows = [NSMutableArray array];
        for (NSDictionary *values in [RevenantContactPickerLogic propertiesOfContact:contact forKeys:[self revenant_keys]]) {
            CNContactProperty *property = [CNContactProperty revenant_propertyWithContact:contact key:values[@"key"] value:values[@"value"]
                                                                              identifier:values[@"identifier"] label:values[@"label"]];
            RevenantContactPickerRow *row = [[RevenantContactPickerRow alloc] init];
            row.title = [self revenant_titleOfValue:values[@"value"]];
            row.detail = values[@"label"] ? [CNLabeledValue localizedStringForLabel:values[@"label"]] : nil;
            row.enabled = [RevenantContactPickerLogic propertySelectionReturnsProperty:property predicate:_predicateForSelectionOfProperty];
            row.object = property;
            [rows addObject:row];
        }
        if (rows.count) {
            [sections addObject:rows];
            [names addObject:[CNContactFormatter stringFromContact:contact style:CNContactFormatterStyleFullName] ?: @""];
        }
    }
    *titles = names;
    return sections;
}

- (void)revenant_showList
{
    BOOL propertyMode = self.revenant_selectsMultipleProperties && !self.revenant_selectsMultipleContacts;
    BOOL multiple = self.revenant_selectsMultipleContacts || self.revenant_selectsMultipleProperties;
    NSArray *titles = nil;
    NSArray *sections = propertyMode ? [self revenant_propertySectionsWithTitles:&titles] : [self revenant_contactSectionsWithTitles:&titles];
    __weak CNContactPickerViewController *weakSelf = self;
    RevenantContactPickerList *list = [[RevenantContactPickerList alloc] initWithSections:sections sectionTitles:titles indexed:!propertyMode multiple:multiple
        chooser:^(RevenantContactPickerList *choosing, RevenantContactPickerRow *row) {
            [weakSelf revenant_chooseRow:row inList:choosing];
        }
        done:^(RevenantContactPickerList *finishing, NSArray *chosen) {
            [weakSelf revenant_finishChosen:chosen propertyMode:propertyMode];
        }
        cancel:^(RevenantContactPickerList *cancelling) {
            [weakSelf revenant_cancel];
        }];
    [self revenant_embed:[[UINavigationController alloc] initWithRootViewController:list]];
}

- (void)revenant_chooseRow:(RevenantContactPickerRow *)row inList:(RevenantContactPickerList *)list
{
    CNContact *contact = row.object;
    if ([RevenantContactPickerLogic contactSelectionReturnsContact:contact predicate:_predicateForSelectionOfContact]) {
        [self revenant_finishWithContact:contact];
        return;
    }
    ABRecordRef record = [self revenant_recordForContact:contact];
    if (!record)
        return;
    ABPersonViewController *card = [[ABPersonViewController alloc] init];
    card.addressBook = [self revenant_addressBook];
    card.displayedPerson = record;
    card.displayedProperties = [self revenant_displayedProperties];
    card.personViewDelegate = self;
    [list.navigationController pushViewController:card animated:YES];
}

- (void)revenant_finishChosen:(NSArray *)chosen propertyMode:(BOOL)propertyMode
{
    id<CNContactPickerDelegate> delegate = _delegate;
    if (propertyMode) {
        if ([delegate respondsToSelector:@selector(contactPicker:didSelectContactProperties:)])
            [delegate contactPicker:self didSelectContactProperties:chosen];
    } else if ([delegate respondsToSelector:@selector(contactPicker:didSelectContacts:)]) {
        [delegate contactPicker:self didSelectContacts:chosen];
    }
    [self revenant_close];
}

@end
