#import "../app/revenant_check.h"
#import <CloudKit/CloudKit.h>
#import <Contacts/Contacts.h>
#import <CoreML/CoreML.h>
#import <HealthKit/HealthKit.h>
#import <UIKit/UIKit.h>

static id revenant_secure_round_trip(id object, NSString **problem)
{
    @try {
        NSMutableData *data = [NSMutableData data];
        NSKeyedArchiver *archiver = [[NSKeyedArchiver alloc] initForWritingWithMutableData:data];
        archiver.requiresSecureCoding = YES;
        [archiver encodeObject:object forKey:@"object"];
        [archiver finishEncoding];
        NSKeyedUnarchiver *unarchiver = [[NSKeyedUnarchiver alloc] initForReadingWithData:data];
        unarchiver.requiresSecureCoding = YES;
        return [unarchiver decodeObjectOfClass:[object class] forKey:@"object"];
    } @catch (NSException *exception) {
        *problem = exception.reason;
        return nil;
    }
}

static void revenant_expect_kept(NSString *name, id object, NSString *keyPath, id expected)
{
    NSString *problem = nil;
    id decoded = revenant_secure_round_trip(object, &problem);
    id found = nil;
    @try {
        found = [decoded valueForKeyPath:keyPath];
    } @catch (NSException *exception) {
        problem = exception.reason;
    }
    revenant_expect_true([NSString stringWithFormat:@"%@ keeps %@", name, keyPath], [found isEqual:expected],
                         problem ?: [NSString stringWithFormat:@"found %@", found]);
}

REVENANT_CASE(secure_collections)
{
    NSArray *strings = @[@"one", @"two"];

    CKNotificationInfo *info = [[CKNotificationInfo alloc] init];
    info.desiredKeys = strings;
    info.alertLocalizationArgs = strings;
    revenant_expect_kept(@"CKNotificationInfo", info, @"desiredKeys", negative ? @[] : strings);
    revenant_expect_kept(@"CKNotificationInfo", info, @"alertLocalizationArgs", strings);

    CNMutablePostalAddress *address = [[CNMutablePostalAddress alloc] init];
    address.city = @"Paris";
    revenant_expect_kept(@"CNPostalAddress", address, @"city", @"Paris");

    CNChangeHistoryFetchRequest *history = [[CNChangeHistoryFetchRequest alloc] init];
    history.additionalContactKeyDescriptors = @[CNContactGivenNameKey];
    history.excludedTransactionAuthors = strings;
    revenant_expect_kept(@"CNChangeHistoryFetchRequest", history, @"additionalContactKeyDescriptors", @[CNContactGivenNameKey]);
    revenant_expect_kept(@"CNChangeHistoryFetchRequest", history, @"excludedTransactionAuthors", strings);

    CNContactFetchRequest *request = [[CNContactFetchRequest alloc] initWithKeysToFetch:@[CNContactGivenNameKey, CNContactPhoneNumbersKey]];
    revenant_expect_kept(@"CNContactFetchRequest", request, @"keysToFetch", request.keysToFetch);
    CNContactFetchRequest *described = [[CNContactFetchRequest alloc] initWithKeysToFetch:@[[CNContactFormatter descriptorForRequiredKeysForStyle:CNContactFormatterStyleFullName]]];
    revenant_expect_kept(@"CNContactFetchRequest with a descriptor", described, @"keysToFetch.@count", @1);

    CNMutableContact *contact = [[CNMutableContact alloc] init];
    contact.givenName = @"Ada";
    contact.imageData = [@"image" dataUsingEncoding:NSUTF8StringEncoding];
    NSDateComponents *birthday = [[NSDateComponents alloc] init];
    birthday.year = 1815;
    birthday.month = 12;
    birthday.day = 10;
    contact.birthday = birthday;
    contact.phoneNumbers = @[[CNLabeledValue labeledValueWithLabel:CNLabelHome value:[CNPhoneNumber phoneNumberWithStringValue:@"555"]]];
    contact.emailAddresses = @[[CNLabeledValue labeledValueWithLabel:CNLabelWork value:@"ada@example.com"]];
    contact.postalAddresses = @[[CNLabeledValue labeledValueWithLabel:CNLabelHome value:[address copy]]];
    contact.contactRelations = @[[CNLabeledValue labeledValueWithLabel:CNLabelContactRelationFriend value:[CNContactRelation contactRelationWithName:@"Charles"]]];
    contact.socialProfiles = @[[CNLabeledValue labeledValueWithLabel:CNLabelHome value:[[CNSocialProfile alloc] initWithUrlString:nil username:@"ada" userIdentifier:nil service:CNSocialProfileServiceTwitter]]];
    contact.instantMessageAddresses = @[[CNLabeledValue labeledValueWithLabel:CNLabelHome value:[[CNInstantMessageAddress alloc] initWithUsername:@"ada" service:CNInstantMessageServiceSkype]]];
    contact.dates = @[[CNLabeledValue labeledValueWithLabel:CNLabelDateAnniversary value:birthday]];
    revenant_expect_kept(@"CNContact", contact, @"givenName", @"Ada");
    revenant_expect_kept(@"CNContact", contact, @"imageData", contact.imageData);
    revenant_expect_kept(@"CNContact", contact, @"birthday.year", @1815);
    revenant_expect_kept(@"CNContact", contact, @"phoneNumbers.value.stringValue", @[@"555"]);
    revenant_expect_kept(@"CNContact", contact, @"emailAddresses.value", @[@"ada@example.com"]);
    revenant_expect_kept(@"CNContact", contact, @"postalAddresses.value.city", @[@"Paris"]);
    revenant_expect_kept(@"CNContact", contact, @"contactRelations.value.name", @[@"Charles"]);
    revenant_expect_kept(@"CNContact", contact, @"socialProfiles.value.username", @[@"ada"]);
    revenant_expect_kept(@"CNContact", contact, @"instantMessageAddresses.value.username", @[@"ada"]);
    revenant_expect_kept(@"CNContact", contact, @"dates.value.day", @[@10]);

    MLMultiArray *numbers = [[MLMultiArray alloc] initWithShape:@[@2, @3] dataType:MLMultiArrayDataTypeDouble error:NULL];
    numbers[5] = @7;
    NSString *problem = nil;
    MLMultiArray *numbersBack = revenant_secure_round_trip(numbers, &problem);
    revenant_expect_true(@"MLMultiArray keeps its shape and values", [numbersBack.shape isEqual:(@[@2, @3])] && [numbersBack[5] isEqual:@7], problem ?: @"");
    revenant_expect_kept(@"MLSequence of strings", [MLSequence sequenceWithStringArray:strings], @"stringValues", strings);
    revenant_expect_kept(@"MLSequence of numbers", [MLSequence sequenceWithInt64Array:@[@1, @2]], @"int64Values", @[@1, @2]);

    NSDate *start = [NSDate dateWithTimeIntervalSince1970:1000];
    HKWorkoutEvent *pause = [HKWorkoutEvent workoutEventWithType:HKWorkoutEventTypePause date:start];
    HKWorkout *workout = [HKWorkout workoutWithActivityType:HKWorkoutActivityTypeRunning startDate:start endDate:[start dateByAddingTimeInterval:60]
                                              workoutEvents:@[pause] totalEnergyBurned:nil totalDistance:nil metadata:nil];
    revenant_expect_kept(@"HKWorkout", workout, @"workoutEvents.date", @[start]);

    NSPresentationIntent *table = [NSPresentationIntent tableIntentWithIdentity:1 columnCount:2 alignments:@[@0, @2] nestedInsideIntent:nil];
    revenant_expect_kept(@"NSPresentationIntent", table, @"columnAlignments", @[@0, @2]);

    UIMutableUserNotificationAction *reply = [[UIMutableUserNotificationAction alloc] init];
    reply.parameters = @{UIUserNotificationTextInputActionButtonTitleKey: @"Send"};
    revenant_expect_kept(@"UIUserNotificationAction", reply, @"parameters", reply.parameters);
}
