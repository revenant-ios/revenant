#import "RevenantContactsUI.h"

#pragma clang diagnostic ignored "-Wdeprecated-declarations"
#pragma clang diagnostic ignored "-Wincomplete-implementation"

typedef NS_ENUM(NSInteger, RevenantContactCardKind) {
    RevenantContactCardKnown,
    RevenantContactCardNew,
    RevenantContactCardUnknown,
};

@interface CNContactViewController () <ABPersonViewControllerDelegate, ABNewPersonViewControllerDelegate, ABUnknownPersonViewControllerDelegate>
@end

@implementation CNContactViewController {
    UIViewController *_card;
    RevenantContactCardKind _kind;
    ABAddressBookRef _book;
    ABRecordRef _record;
    NSArray<NSString *> *_displayedPropertyKeys;
    __weak id<CNContactViewControllerDelegate> _delegate;
    CNContactStore *_contactStore;
    CNGroup *_parentGroup;
    CNContainer *_parentContainer;
    NSString *_alternateName;
    NSString *_message;
    BOOL _allowsEditing;
    BOOL _allowsActions;
    BOOL _shouldShowLinkedContacts;
}

@synthesize displayedPropertyKeys = _displayedPropertyKeys;
@synthesize delegate = _delegate;
@synthesize contactStore = _contactStore;
@synthesize parentGroup = _parentGroup;
@synthesize parentContainer = _parentContainer;
@synthesize alternateName = _alternateName;
@synthesize message = _message;
@synthesize allowsEditing = _allowsEditing;
@synthesize allowsActions = _allowsActions;
@synthesize shouldShowLinkedContacts = _shouldShowLinkedContacts;

+ (id<CNKeyDescriptor>)descriptorForRequiredKeys
{
    return [RevenantContactsKeyDescriptor descriptorWithKeys:[RevenantContacts contactKeys]];
}

+ (ABAddressBookRef)revenant_openBook
{
    return [RevenantContactsBook createBook:NULL];
}

+ (instancetype)revenant_controllerWithKind:(RevenantContactCardKind)kind book:(ABAddressBookRef)book record:(ABRecordRef)record card:(UIViewController *)card
{
    CNContactViewController *controller = [[self alloc] init];
    controller->_kind = kind;
    controller->_book = book;
    controller->_record = record;
    controller->_card = card;
    controller->_allowsEditing = kind != RevenantContactCardUnknown;
    controller->_allowsActions = YES;
    return controller;
}

+ (instancetype)viewControllerForContact:(CNContact *)contact
{
    ABAddressBookRef book = [self revenant_openBook];
    ABRecordRef record = ABAddressBookGetPersonWithRecordID(book, (ABRecordID)[contact.identifier intValue]);
    if (record)
        CFRetain(record);
    else
        record = [RevenantContactsBook createRecordWithContact:contact];
    ABPersonViewController *card = [[ABPersonViewController alloc] init];
    card.addressBook = book;
    card.displayedPerson = record;
    card.allowsEditing = YES;
    CNContactViewController *controller = [self revenant_controllerWithKind:RevenantContactCardKnown book:book record:record card:card];
    card.personViewDelegate = controller;
    return controller;
}

+ (instancetype)viewControllerForUnknownContact:(CNContact *)contact
{
    ABRecordRef record = [RevenantContactsBook createRecordWithContact:contact];
    ABUnknownPersonViewController *card = [[ABUnknownPersonViewController alloc] init];
    card.displayedPerson = record;
    card.allowsActions = YES;
    card.allowsAddingToAddressBook = YES;
    CNContactViewController *controller = [self revenant_controllerWithKind:RevenantContactCardUnknown book:NULL record:record card:card];
    card.unknownPersonViewDelegate = controller;
    return controller;
}

+ (instancetype)viewControllerForNewContact:(CNContact *)contact
{
    ABAddressBookRef book = [self revenant_openBook];
    ABRecordRef record = contact ? [RevenantContactsBook createRecordWithContact:contact] : ABPersonCreate();
    ABNewPersonViewController *card = [[ABNewPersonViewController alloc] init];
    card.addressBook = book;
    card.displayedPerson = record;
    CNContactViewController *controller = [self revenant_controllerWithKind:RevenantContactCardNew book:book record:record card:card];
    card.newPersonViewDelegate = controller;
    return controller;
}

- (void)dealloc
{
    if (_record)
        CFRelease(_record);
    if (_book)
        CFRelease(_book);
}

- (UINavigationItem *)navigationItem
{
    return _card ? _card.navigationItem : [super navigationItem];
}

- (CNContact *)contact
{
    return _record ? [RevenantContactsUIBridge contactForRecord:_record] : nil;
}

- (void)setDisplayedPropertyKeys:(NSArray<NSString *> *)keys
{
    _displayedPropertyKeys = [keys copy];
    if (_kind != RevenantContactCardKnown)
        return;
    NSMutableArray *properties = [NSMutableArray array];
    for (NSString *key in _displayedPropertyKeys) {
        ABPropertyID property = [RevenantContacts propertyForKey:key];
        if (property != kABPropertyInvalidID)
            [properties addObject:@(property)];
    }
    ((ABPersonViewController *)_card).displayedProperties = properties;
}

- (void)setAllowsEditing:(BOOL)allowsEditing
{
    _allowsEditing = allowsEditing;
    if (_kind == RevenantContactCardKnown)
        ((ABPersonViewController *)_card).allowsEditing = allowsEditing;
}

- (void)setAllowsActions:(BOOL)allowsActions
{
    _allowsActions = allowsActions;
    if (_kind == RevenantContactCardKnown)
        ((ABPersonViewController *)_card).allowsActions = allowsActions;
    else if (_kind == RevenantContactCardUnknown)
        ((ABUnknownPersonViewController *)_card).allowsActions = allowsActions;
}

- (void)setShouldShowLinkedContacts:(BOOL)shouldShowLinkedContacts
{
    _shouldShowLinkedContacts = shouldShowLinkedContacts;
    if (_kind == RevenantContactCardKnown)
        ((ABPersonViewController *)_card).shouldShowLinkedPeople = shouldShowLinkedContacts;
}

- (void)setAlternateName:(NSString *)alternateName
{
    _alternateName = [alternateName copy];
    if (_kind == RevenantContactCardUnknown)
        ((ABUnknownPersonViewController *)_card).alternateName = _alternateName;
}

- (void)setMessage:(NSString *)message
{
    _message = [message copy];
    if (_kind == RevenantContactCardUnknown)
        ((ABUnknownPersonViewController *)_card).message = _message;
}

- (void)setParentGroup:(CNGroup *)parentGroup
{
    _parentGroup = parentGroup;
    if (_kind != RevenantContactCardNew)
        return;
    ABRecordID group = (ABRecordID)[parentGroup.identifier intValue];
    ABRecordRef record = _book ? ABAddressBookGetGroupWithRecordID(_book, group) : NULL;
    ((ABNewPersonViewController *)_card).parentGroup = record;
}

- (void)highlightPropertyWithKey:(NSString *)key identifier:(NSString *)identifier
{
    if (_kind != RevenantContactCardKnown || !_record)
        return;
    ABPropertyID property = [RevenantContacts propertyForKey:key];
    if (property == kABPropertyInvalidID)
        return;
    ABMultiValueIdentifier value = identifier ? [RevenantContactsUIBridge addressBookIdentifierOfContact:self.contact key:key identifier:identifier] : kABMultiValueInvalidIdentifier;
    [(ABPersonViewController *)_card setHighlightedItemForProperty:property withIdentifier:value];
}

- (void)viewDidLoad
{
    [super viewDidLoad];
    [self addChildViewController:_card];
    _card.view.frame = self.view.bounds;
    _card.view.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    [self.view addSubview:_card.view];
    [_card didMoveToParentViewController:self];
}

- (void)viewDidDisappear:(BOOL)animated
{
    [super viewDidDisappear:animated];
    if (_kind == RevenantContactCardKnown && (self.isMovingFromParentViewController || self.isBeingDismissed))
        [self revenant_completeWithContact:self.contact];
}

- (void)revenant_completeWithContact:(CNContact *)contact
{
    id<CNContactViewControllerDelegate> delegate = _delegate;
    if ([delegate respondsToSelector:@selector(contactViewController:didCompleteWithContact:)])
        [delegate contactViewController:self didCompleteWithContact:contact];
}

- (BOOL)revenant_performDefaultActionForPerson:(ABRecordRef)person property:(ABPropertyID)property identifier:(ABMultiValueIdentifier)identifier
{
    CNContactProperty *chosen = [RevenantContactsUIBridge propertyOfContact:[RevenantContactsUIBridge contactForRecord:person] property:property identifier:identifier];
    id<CNContactViewControllerDelegate> delegate = _delegate;
    if (!chosen || ![delegate respondsToSelector:@selector(contactViewController:shouldPerformDefaultActionForContactProperty:)])
        return YES;
    return [delegate contactViewController:self shouldPerformDefaultActionForContactProperty:chosen];
}

- (BOOL)personViewController:(ABPersonViewController *)personViewController shouldPerformDefaultActionForPerson:(ABRecordRef)person property:(ABPropertyID)property identifier:(ABMultiValueIdentifier)identifier
{
    return [self revenant_performDefaultActionForPerson:person property:property identifier:identifier];
}

- (BOOL)unknownPersonViewController:(ABUnknownPersonViewController *)personViewController shouldPerformDefaultActionForPerson:(ABRecordRef)person property:(ABPropertyID)property identifier:(ABMultiValueIdentifier)identifier
{
    return [self revenant_performDefaultActionForPerson:person property:property identifier:identifier];
}

- (void)newPersonViewController:(ABNewPersonViewController *)newPersonView didCompleteWithNewPerson:(ABRecordRef)person
{
    [self revenant_completeWithContact:person ? [RevenantContactsUIBridge contactForRecord:person] : nil];
}

- (void)unknownPersonViewController:(ABUnknownPersonViewController *)unknownCardViewController didResolveToPerson:(ABRecordRef)person
{
    [self revenant_completeWithContact:person ? [RevenantContactsUIBridge contactForRecord:person] : nil];
}

@end
