#import "../app/revenant_check.h"
#import <CloudKit/CloudKit.h>

REVENANT_CASE(cloudkit_record_value)
{
    CKRecordID *identifier = [[CKRecordID alloc] initWithRecordName:@"one"];
    NSArray *values = @[@"text", @1, @YES, @[@"text"], [NSDate date], [NSData data],
                        [[CKReference alloc] initWithRecordID:identifier action:CKReferenceActionNone],
                        [[CKAsset alloc] initWithFileURL:[NSURL fileURLWithPath:@"/etc/hosts"]],
                        [[CLLocation alloc] initWithLatitude:1 longitude:2]];
    for (id value in values)
        revenant_expect_true([NSString stringWithFormat:@"%@ is a record value", [value class]],
                             [value conformsToProtocol:@protocol(CKRecordValue)] != (BOOL)negative, @"");
    revenant_expect_true(@"a dictionary is not a record value",
                         ![@{} conformsToProtocol:@protocol(CKRecordValue)] != (BOOL)negative, @"");
}
