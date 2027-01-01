#import "../app/revenant_check.h"
#import <CloudKit/CloudKit.h>

static void expect_integer_same(NSString *check, long long value, long long expected, int negative)
{
    revenant_expect_true(check, (value == expected) != (BOOL)negative, [NSString stringWithFormat:@"%lld is not %lld", value, expected]);
}

static void expect_flag_same(NSString *check, BOOL value, BOOL expected, int negative)
{
    revenant_expect_true(check, (value == expected) != (BOOL)negative, [NSString stringWithFormat:@"%d is not %d", value, expected]);
}

static void wait_until(BOOL (^done)(void))
{
    NSDate *limit = [NSDate dateWithTimeIntervalSinceNow:10];
    while (!done() && [limit timeIntervalSinceNow] > 0) {
        [[NSRunLoop currentRunLoop] runMode:NSDefaultRunLoopMode beforeDate:[NSDate dateWithTimeIntervalSinceNow:0.05]];
    }
}

REVENANT_CASE(cloudkit_no_account)
{
    CKContainer *container = [CKContainer containerWithIdentifier:@"iCloud.org.revenant.cases"];

    __block BOOL statusDone = NO;
    __block CKAccountStatus status = -1;
    __block NSError *statusError = nil;
    [container accountStatusWithCompletionHandler:^(CKAccountStatus accountStatus, NSError *error) {
        status = accountStatus;
        statusError = error;
        statusDone = YES;
    }];
    wait_until(^{ return statusDone; });
    expect_integer_same(@"account status without an account", status, CKAccountStatusNoAccount, negative);
    expect_flag_same(@"account status reports no error", statusError == nil, YES, negative);

    __block BOOL userDone = NO;
    __block CKRecordID *userRecordID = nil;
    __block NSError *userError = nil;
    [container fetchUserRecordIDWithCompletionHandler:^(CKRecordID *recordID, NSError *error) {
        userRecordID = recordID;
        userError = error;
        userDone = YES;
    }];
    wait_until(^{ return userDone; });
    expect_flag_same(@"user record id is not made up", userRecordID == nil, YES, negative);
    expect_flag_same(@"user record id error is the domain", [userError.domain isEqualToString:CKErrorDomain], YES, negative);
    expect_integer_same(@"user record id error is not authenticated", userError.code, CKErrorNotAuthenticated, negative);

    CKDatabase *database = [container privateCloudDatabase];
    CKRecord *record = [[CKRecord alloc] initWithRecordType:@"Note" recordID:[[CKRecordID alloc] initWithRecordName:@"one"]];
    record[@"title"] = @"Milk";

    __block BOOL saveDone = NO;
    __block NSError *saveError = nil;
    CKModifyRecordsOperation *save = [[CKModifyRecordsOperation alloc] initWithRecordsToSave:@[record] recordIDsToDelete:nil];
    save.modifyRecordsCompletionBlock = ^(NSArray *saved, NSArray *deleted, NSError *error) {
        saveError = error;
        saveDone = YES;
    };
    [database addOperation:save];
    wait_until(^{ return saveDone; });
    expect_integer_same(@"saving a record without an account is not authenticated", saveError.code, CKErrorNotAuthenticated, negative);

    __block BOOL emptyDone = NO;
    __block NSError *emptyError = nil;
    CKModifyRecordsOperation *empty = [[CKModifyRecordsOperation alloc] initWithRecordsToSave:nil recordIDsToDelete:nil];
    empty.modifyRecordsCompletionBlock = ^(NSArray *saved, NSArray *deleted, NSError *error) {
        emptyError = error;
        emptyDone = YES;
    };
    [database addOperation:empty];
    wait_until(^{ return emptyDone; });
    expect_integer_same(@"an empty save without an account is not authenticated", emptyError.code, CKErrorNotAuthenticated, negative);

    __block BOOL zonesDone = NO;
    __block NSError *zonesError = nil;
    CKModifyRecordZonesOperation *zones = [[CKModifyRecordZonesOperation alloc] initWithRecordZonesToSave:nil recordZoneIDsToDelete:nil];
    zones.modifyRecordZonesCompletionBlock = ^(NSArray *saved, NSArray *deleted, NSError *error) {
        zonesError = error;
        zonesDone = YES;
    };
    [database addOperation:zones];
    wait_until(^{ return zonesDone; });
    expect_integer_same(@"an empty zone save without an account is not authenticated", zonesError.code, CKErrorNotAuthenticated, negative);
}
