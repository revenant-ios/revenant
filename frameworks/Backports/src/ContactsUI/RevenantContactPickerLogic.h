#import <Foundation/Foundation.h>
#import <Contacts/Contacts.h>

@interface RevenantContactPickerRow : NSObject
@property (nonatomic, copy) NSString *title;
@property (nonatomic, copy) NSString *detail;
@property (nonatomic, assign) BOOL enabled;
@property (nonatomic, strong) id object;
@end

@interface RevenantContactPickerLogic : NSObject
+ (BOOL)object:(id)object satisfies:(NSPredicate *)predicate;
+ (BOOL)contactIsEnabled:(CNContact *)contact predicate:(NSPredicate *)predicate;
+ (BOOL)contactSelectionReturnsContact:(CNContact *)contact predicate:(NSPredicate *)predicate;
+ (BOOL)propertySelectionReturnsProperty:(id)property predicate:(NSPredicate *)predicate;
+ (NSArray<NSDictionary *> *)propertiesOfContact:(CNContact *)contact forKeys:(NSArray<NSString *> *)keys;
@end
