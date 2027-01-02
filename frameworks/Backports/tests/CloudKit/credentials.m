#import "RevenantCloudKit.h"
#import <CloudKit/CloudKit.h>
#import <stdio.h>

static int failures;
static int checks;

static void expect(BOOL ok, const char *name)
{
    checks++;
    if (!ok) {
        failures++;
        printf("FAIL %s\n", name);
    }
}

@interface CKDatabaseOperation (RevenantCredentialsTest)
- (CKDatabase *)revenant_requestDatabase;
@end

static void printScalar(NSString *name, NSData *scalar)
{
    NSMutableString *hex = [NSMutableString string];
    const uint8_t *bytes = scalar.bytes;
    for (NSUInteger index = 0; index < scalar.length; index++) {
        [hex appendFormat:@"%02x", bytes[index]];
    }
    printf("SCALAR %s %s\n", [name UTF8String], [hex UTF8String]);
}

static void readKey(NSString *folder, NSString *name, BOOL accepted)
{
    NSString *pem = [NSString stringWithContentsOfFile:[folder stringByAppendingPathComponent:name]
                                              encoding:NSUTF8StringEncoding error:NULL];
    NSData *scalar = pem ? RevenantCKPEMPrivateKey(pem) : nil;
    if (!accepted) {
        expect(scalar == nil, [[NSString stringWithFormat:@"%@ is refused", name] UTF8String]);
        printf("REFUSED %s %s\n", [name UTF8String], scalar ? "accepted" : "refused");
        return;
    }
    expect(scalar.length == 32, [[NSString stringWithFormat:@"%@ yields a 32-byte scalar", name] UTF8String]);
    if (scalar.length == 32) {
        printScalar(name, scalar);
    }
}

static void checkDefaultDatabase(void)
{
    CKContainer *container = [CKContainer containerWithIdentifier:@"iCloud.org.revenant.test"];
    CKFetchRecordsOperation *fetch = [[CKFetchRecordsOperation alloc] init];
    CKOperationConfiguration *configuration = [[CKOperationConfiguration alloc] init];
    configuration.container = container;
    fetch.configuration = configuration;
    CKDatabase *defaulted = [fetch revenant_requestDatabase];
    expect(defaulted != nil, "an operation without a database and with a container has a database");
    expect([defaulted databaseScope] == CKDatabaseScopePrivate,
           "an operation without a database uses the private database of its container");
    expect([[defaulted ck_container].containerIdentifier isEqualToString:@"iCloud.org.revenant.test"],
           "the private database of an operation without a database is the container's");

    CKDatabase *publicDatabase = [container publicCloudDatabase];
    fetch.database = publicDatabase;
    expect([fetch revenant_requestDatabase] == publicDatabase, "a database set on the operation is the one used");
}

int main(int argc, char *argv[])
{
    @autoreleasepool {
        NSString *folder = [NSString stringWithUTF8String:argv[1]];
        readKey(folder, @"standard.p8", YES);
        readKey(folder, @"sec1.pem", YES);
        readKey(folder, @"crlf.p8", YES);
        readKey(folder, @"preamble.p8", YES);
        readKey(folder, @"truncated.p8", NO);
        readKey(folder, @"wrong-length.p8", NO);
        readKey(folder, @"no-footer.p8", NO);
        readKey(folder, @"empty.p8", NO);
        checkDefaultDatabase();
        printf("CREDENTIALS checks=%d failures=%d\n", checks, failures);
    }
    return 0;
}
