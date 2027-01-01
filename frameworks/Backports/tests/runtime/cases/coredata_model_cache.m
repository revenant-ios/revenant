#import "../app/revenant_check.h"
#import <CoreData/CoreData.h>
#include <sqlite3.h>

static NSManagedObjectModel *revenant_model(BOOL second)
{
    NSAttributeDescription *title = [NSAttributeDescription new];
    title.name = second ? @"title" : @"text";
    title.renamingIdentifier = @"text";
    title.attributeType = NSStringAttributeType;
    title.optional = YES;
    NSAttributeDescription *blob = [NSAttributeDescription new];
    blob.name = @"blob";
    blob.attributeType = NSBinaryDataAttributeType;
    blob.optional = YES;
    blob.allowsExternalBinaryDataStorage = YES;
    NSAttributeDescription *count = [NSAttributeDescription new];
    count.name = @"count";
    count.attributeType = NSInteger32AttributeType;
    count.optional = YES;
    NSEntityDescription *note = [NSEntityDescription new];
    note.name = @"Note";
    note.properties = second ? @[title, blob, count] : @[title, blob];
    NSManagedObjectModel *model = [NSManagedObjectModel new];
    model.entities = @[note];
    return model;
}

static NSManagedObjectContext *revenant_context(NSManagedObjectModel *model, NSURL *url, NSError **error)
{
    NSPersistentStoreCoordinator *coordinator = [[NSPersistentStoreCoordinator alloc] initWithManagedObjectModel:model];
    NSDictionary *options = @{NSMigratePersistentStoresAutomaticallyOption: @YES, NSInferMappingModelAutomaticallyOption: @YES};
    if (![coordinator addPersistentStoreWithType:NSSQLiteStoreType configuration:nil URL:url options:options error:error])
        return nil;
    NSManagedObjectContext *context = [[NSManagedObjectContext alloc] initWithConcurrencyType:NSMainQueueConcurrencyType];
    context.persistentStoreCoordinator = coordinator;
    return context;
}

static NSInteger revenant_cache_rows(NSURL *url, const char *change)
{
    sqlite3 *database = NULL;
    sqlite3_stmt *query = NULL;
    NSInteger rows = -1;
    sqlite3_open(url.path.fileSystemRepresentation, &database);
    if (change)
        sqlite3_exec(database, change, NULL, NULL, NULL);
    if (sqlite3_prepare_v2(database, "SELECT count(*) FROM Z_MODELCACHE", -1, &query, NULL) == SQLITE_OK && sqlite3_step(query) == SQLITE_ROW)
        rows = sqlite3_column_int(query, 0);
    sqlite3_finalize(query);
    sqlite3_close(database);
    return rows;
}

static NSURL *revenant_written_store(NSString *folder, NSString *name)
{
    NSURL *url = [NSURL fileURLWithPath:[folder stringByAppendingPathComponent:name]];
    @autoreleasepool {
        NSError *error = nil;
        NSManagedObjectContext *context = revenant_context(revenant_model(NO), url, &error);
        NSManagedObject *note = [NSEntityDescription insertNewObjectForEntityForName:@"Note" inManagedObjectContext:context];
        [note setValue:@"first" forKey:@"text"];
        [note setValue:[NSMutableData dataWithLength:400000] forKey:@"blob"];
        revenant_expect_true(@"the first store is written", [context save:&error], error.description);
    }
    return url;
}

REVENANT_CASE(coredata_model_cache)
{
    revenant_expect_true(@"the Core Data backports are loaded", revenant_backport_class("CoreData", "NSPersistentContainer") != Nil, @"");
    NSString *folder = [NSTemporaryDirectory() stringByAppendingPathComponent:@"coredata_model_cache"];
    NSFileManager *files = [NSFileManager defaultManager];
    [files removeItemAtPath:folder error:NULL];
    [files createDirectoryAtPath:folder withIntermediateDirectories:YES attributes:nil error:NULL];

    NSError *error = nil;
    NSURL *kept = revenant_written_store(folder, @"kept.store");
    revenant_expect_integer(@"a new store holds its model once", revenant_cache_rows(kept, negative ? "DROP TABLE Z_MODELCACHE" : NULL), 1);
    NSManagedObjectContext *context = revenant_context(revenant_model(YES), kept, &error);
    revenant_expect_true(@"a store opens with a changed model", context != nil, error.description);
    NSArray *notes = [context executeFetchRequest:[NSFetchRequest fetchRequestWithEntityName:@"Note"] error:&error];
    revenant_expect_integer(@"the object is carried over", notes.count, 1);
    revenant_expect_string(@"the renamed attribute is carried over", [notes.lastObject valueForKey:@"title"], @"first");
    revenant_expect_integer(@"the data kept in a file of its own is carried over", [[notes.lastObject valueForKey:@"blob"] length], 400000);
    revenant_expect_integer(@"the changed store holds one model", revenant_cache_rows(kept, NULL), 1);
    error = nil;
    revenant_expect_true(@"the model held now is the changed one", revenant_context(revenant_model(NO), kept, &error) != nil, error.description);

    NSURL *bare = revenant_written_store(folder, @"bare.store");
    revenant_expect_integer(@"the model is taken out of the second store", revenant_cache_rows(bare, "DROP TABLE Z_MODELCACHE"), -1);
    error = nil;
    revenant_expect_true(@"a store without a model does not open with a changed one", revenant_context(revenant_model(YES), bare, &error) == nil, @"");
    revenant_expect_integer(@"the error is the system's", error.code, NSMigrationMissingSourceModelError);
    [files removeItemAtPath:folder error:NULL];
}
