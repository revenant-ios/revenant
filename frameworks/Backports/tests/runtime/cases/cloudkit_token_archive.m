#import "../app/revenant_check.h"
#import <CloudKit/CloudKit.h>

static id token_from(NSData *data)
{
    return [CKServerChangeToken performSelector:NSSelectorFromString(@"tokenWithData:") withObject:data];
}

static NSData *token_data(id token)
{
    return [token performSelector:NSSelectorFromString(@"data")];
}

static void expect_flag_archive(NSString *check, BOOL value, BOOL expected, int negative)
{
    revenant_expect_true(check, (value == expected) != (BOOL)negative, [NSString stringWithFormat:@"%d is not %d", value, expected]);
}

static id archived_round_trip(id object)
{
    return [NSKeyedUnarchiver unarchiveObjectWithData:[NSKeyedArchiver archivedDataWithRootObject:object]];
}

REVENANT_CASE(cloudkit_token_archive)
{
    const unsigned char bytes[] = {1, 2, 3, 255};
    NSData *data = [NSData dataWithBytes:bytes length:sizeof bytes];
    id token = token_from(data);
    id restored = archived_round_trip(token);
    expect_flag_archive(@"change token keeps its data", [token_data(restored) isEqualToData:data], YES, negative);
    expect_flag_archive(@"change token is equal after the archive", [restored isEqual:token], YES, negative);
    expect_flag_archive(@"change token is not empty after the archive", token_data(restored) != nil, YES, negative);

    NSSortDescriptor *title = [NSSortDescriptor sortDescriptorWithKey:@"title" ascending:YES];
    CKQuery *query = [[CKQuery alloc] initWithRecordType:@"Note" predicate:[NSPredicate predicateWithValue:YES]];
    query.sortDescriptors = @[title];
    CKQuery *queryBack = archived_round_trip(query);
    expect_flag_archive(@"query keeps its sort descriptors", [queryBack.sortDescriptors count] == 1, YES, negative);
    expect_flag_archive(@"query keeps the sort key", [[queryBack.sortDescriptors.firstObject key] isEqualToString:@"title"], YES, negative);
    expect_flag_archive(@"query keeps its record type", [queryBack.recordType isEqualToString:@"Note"], YES, negative);

    CKAsset *asset = [[CKAsset alloc] initWithFileURL:[NSURL fileURLWithPath:@"/etc/hosts"]];
    CKAsset *assetBack = archived_round_trip(asset);
    expect_flag_archive(@"asset keeps its file path", [assetBack.fileURL.path isEqualToString:@"/etc/hosts"], YES, negative);
}
