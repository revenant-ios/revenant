#import <UIKit/UIKit.h>
#import <AddressBook/AddressBook.h>
#import <AddressBookUI/AddressBookUI.h>
#import <Contacts/Contacts.h>
#import <ContactsUI/ContactsUI.h>
#import "RevenantContactPickerLogic.h"

@interface RevenantContacts : NSObject
+ (NSArray<NSString *> *)contactKeys;
+ (ABPropertyID)propertyForKey:(NSString *)key;
+ (NSString *)keyForProperty:(ABPropertyID)property;
@end

@interface RevenantContactsKeyDescriptor : NSObject <CNKeyDescriptor>
+ (instancetype)descriptorWithKeys:(NSArray<NSString *> *)keys;
@end

@interface RevenantContactsBook : NSObject
+ (ABAddressBookRef)createBook:(NSError **)error CF_RETURNS_RETAINED;
+ (CNContact *)contactWithRecord:(ABRecordRef)record keys:(NSSet *)keys unify:(BOOL)unify mutable:(BOOL)mutableObjects;
+ (ABRecordRef)createRecordWithContact:(CNContact *)contact CF_RETURNS_RETAINED;
+ (ABRecordRef)sourceOfGroupWithIdentifier:(NSString *)identifier inBook:(ABAddressBookRef)book CF_RETURNS_NOT_RETAINED;
@end

@interface RevenantContactsUIBridge : NSObject
+ (CNContact *)contactForRecord:(ABRecordRef)record;
+ (ABMultiValueIdentifier)addressBookIdentifierOfContact:(CNContact *)contact key:(NSString *)key identifier:(NSString *)identifier;
+ (CNContactProperty *)propertyOfContact:(CNContact *)contact property:(ABPropertyID)property identifier:(ABMultiValueIdentifier)identifier;
@end

@interface CNContact (RevenantContactsUI)
- (NSArray<NSString *> *)revenant_linkedIdentifiers;
@end

@interface CNLabeledValue (RevenantContactsUI)
- (ABMultiValueIdentifier)revenant_addressBookIdentifier;
@end

@interface CNContactProperty (RevenantContactsUI)
+ (instancetype)revenant_propertyWithContact:(CNContact *)contact key:(NSString *)key value:(id)value
                                  identifier:(NSString *)identifier label:(NSString *)label;
@end

@interface RevenantContactPickerList : UITableViewController
- (instancetype)initWithSections:(NSArray<NSArray<RevenantContactPickerRow *> *> *)sections
                   sectionTitles:(NSArray<NSString *> *)sectionTitles
                         indexed:(BOOL)indexed
                        multiple:(BOOL)multiple
                         chooser:(void (^)(RevenantContactPickerList *list, RevenantContactPickerRow *row))chooser
                            done:(void (^)(RevenantContactPickerList *list, NSArray *chosen))done
                          cancel:(void (^)(RevenantContactPickerList *list))cancel;
@end
