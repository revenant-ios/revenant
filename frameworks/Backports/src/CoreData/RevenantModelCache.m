#import "RevenantCoreData.h"
#import "../setup.h"
#import <objc/runtime.h>
#include <dlfcn.h>
#include <sqlite3.h>
#include <zlib.h>

typedef NSManagedObjectModel *(*RevenantSourceModel)(id, SEL, NSURL *, NSDictionary *, NSError **);
typedef NSPersistentStore *(*RevenantAddStore)(id, SEL, NSString *, NSString *, NSURL *, NSDictionary *, NSError **);

static NSString *const RevenantMigratedStoreKey = @"RevenantMigratedStore";
static RevenantSourceModel revenant_source_model_original;
static RevenantAddStore revenant_add_store_original;

static sqlite3 *revenant_open(NSURL *url, int flags)
{
    sqlite3 *database = NULL;
    if (sqlite3_open_v2(url.path.fileSystemRepresentation, &database, flags, NULL) != SQLITE_OK) {
        sqlite3_close(database);
        return NULL;
    }
    sqlite3_busy_timeout(database, 1000);
    return database;
}

static BOOL revenant_has_cache(sqlite3 *database)
{
    sqlite3_stmt *query = NULL;
    BOOL found = sqlite3_prepare_v2(database, "SELECT 1 FROM sqlite_master WHERE type='table' AND name='Z_MODELCACHE'", -1, &query, NULL) == SQLITE_OK
        && sqlite3_step(query) == SQLITE_ROW;
    sqlite3_finalize(query);
    return found;
}

static NSData *revenant_deflated(NSData *data)
{
    z_stream stream = {0};
    if (deflateInit2(&stream, Z_DEFAULT_COMPRESSION, Z_DEFLATED, -MAX_WBITS, MAX_MEM_LEVEL, Z_DEFAULT_STRATEGY) != Z_OK)
        return nil;
    NSMutableData *packed = [NSMutableData dataWithLength:deflateBound(&stream, data.length)];
    stream.next_in = (Bytef *)data.bytes;
    stream.avail_in = (uInt)data.length;
    stream.next_out = packed.mutableBytes;
    stream.avail_out = (uInt)packed.length;
    int result = deflate(&stream, Z_FINISH);
    packed.length = stream.total_out;
    deflateEnd(&stream);
    return result == Z_STREAM_END ? packed : nil;
}

static NSData *revenant_inflated(const void *bytes, int length)
{
    z_stream stream = {0};
    if (length <= 0 || inflateInit2(&stream, -MAX_WBITS) != Z_OK)
        return nil;
    NSMutableData *whole = [NSMutableData data];
    unsigned char part[16384];
    stream.next_in = (Bytef *)bytes;
    stream.avail_in = (uInt)length;
    int result = Z_OK;
    while (result == Z_OK) {
        stream.next_out = part;
        stream.avail_out = sizeof part;
        result = inflate(&stream, Z_NO_FLUSH);
        [whole appendBytes:part length:sizeof part - stream.avail_out];
    }
    inflateEnd(&stream);
    return result == Z_STREAM_END ? whole : nil;
}

static NSManagedObjectModel *revenant_cached_model(NSURL *url)
{
    sqlite3 *database = revenant_open(url, SQLITE_OPEN_READONLY);
    if (!database)
        return nil;
    NSData *archive = nil;
    sqlite3_stmt *query = NULL;
    if (sqlite3_prepare_v2(database, "SELECT Z_CONTENT FROM Z_MODELCACHE", -1, &query, NULL) == SQLITE_OK && sqlite3_step(query) == SQLITE_ROW)
        archive = revenant_inflated(sqlite3_column_blob(query, 0), sqlite3_column_bytes(query, 0));
    sqlite3_finalize(query);
    sqlite3_close(database);
    @try {
        id model = archive ? [NSKeyedUnarchiver unarchiveObjectWithData:archive] : nil;
        return [model isKindOfClass:[NSManagedObjectModel class]] ? model : nil;
    } @catch (NSException *exception) {
        NSLog(@"CoreData: error: the model kept in %@ could not be read: %@", url.path, exception.reason);
        return nil;
    }
}

static void revenant_keep_model(NSManagedObjectModel *model, NSURL *url, BOOL migrated)
{
    sqlite3 *database = revenant_open(url, SQLITE_OPEN_READWRITE);
    if (!database)
        return;
    if (!migrated && revenant_has_cache(database)) {
        sqlite3_close(database);
        return;
    }
    NSData *content = revenant_deflated([NSKeyedArchiver archivedDataWithRootObject:model]);
    sqlite3_stmt *insert = NULL;
    BOOL kept = content
        && sqlite3_exec(database, "BEGIN IMMEDIATE; CREATE TABLE IF NOT EXISTS Z_MODELCACHE (Z_CONTENT BLOB); DELETE FROM Z_MODELCACHE", NULL, NULL, NULL) == SQLITE_OK
        && sqlite3_prepare_v2(database, "INSERT INTO Z_MODELCACHE VALUES (?)", -1, &insert, NULL) == SQLITE_OK
        && sqlite3_bind_blob(insert, 1, content.bytes, (int)content.length, SQLITE_STATIC) == SQLITE_OK
        && sqlite3_step(insert) == SQLITE_DONE;
    sqlite3_finalize(insert);
    if (!kept || sqlite3_exec(database, "COMMIT", NULL, NULL, NULL) != SQLITE_OK) {
        NSLog(@"CoreData: error: the model was not kept in %@: %s", url.path, sqlite3_errmsg(database));
        sqlite3_exec(database, "ROLLBACK", NULL, NULL, NULL);
    }
    sqlite3_close(database);
}

static NSManagedObjectModel *revenant_source_model(id self, SEL _cmd, NSURL *url, NSDictionary *metadata, NSError **error)
{
    [NSThread currentThread].threadDictionary[RevenantMigratedStoreKey] = @YES;
    NSError *missing = nil;
    NSManagedObjectModel *model = revenant_source_model_original(self, _cmd, url, metadata, &missing);
    if (!model) {
        NSManagedObjectModel *cached = revenant_cached_model(url);
        NSDictionary *held = metadata[NSStoreModelVersionHashesKey];
        NSDictionary *known = cached.entityVersionHashesByName;
        BOOL matches = held.count > 0;
        for (NSString *entity in held)
            matches = matches && [known[entity] isEqual:held[entity]];
        model = matches ? cached : nil;
    }
    if (!model && error)
        *error = missing;
    return model;
}

static NSPersistentStore *revenant_add_store(NSPersistentStoreCoordinator *self, SEL _cmd, NSString *type, NSString *configuration,
                                             NSURL *url, NSDictionary *options, NSError **error)
{
    NSMutableDictionary *thread = [NSThread currentThread].threadDictionary;
    id outer = thread[RevenantMigratedStoreKey];
    [thread removeObjectForKey:RevenantMigratedStoreKey];
    NSPersistentStore *store = revenant_add_store_original(self, _cmd, type, configuration, url, options, error);
    BOOL migrated = thread[RevenantMigratedStoreKey] != nil;
    if (outer)
        thread[RevenantMigratedStoreKey] = outer;
    else
        [thread removeObjectForKey:RevenantMigratedStoreKey];
    if (store && [store.type isEqual:NSSQLiteStoreType] && !store.isReadOnly && store.URL.isFileURL)
        revenant_keep_model(self.managedObjectModel, store.URL, migrated);
    return store;
}

REVENANT_SETUP(load, revenant_keep_models_in_stores)
{
    Dl_info container, library;
    if (!dladdr((__bridge const void *)objc_getClass("NSPersistentContainer"), &container)
        || !dladdr((const void *)revenant_source_model, &library) || container.dli_fbase != library.dli_fbase)
        return;
    Method source = class_getInstanceMethod(objc_getClass("NSStoreMigrationPolicy"), sel_registerName("sourceModelForStoreAtURL:metadata:error:"));
    Method add = class_getInstanceMethod([NSPersistentStoreCoordinator class], @selector(addPersistentStoreWithType:configuration:URL:options:error:));
    if (!source || !add)
        return;
    revenant_source_model_original = (RevenantSourceModel)method_setImplementation(source, (IMP)revenant_source_model);
    revenant_add_store_original = (RevenantAddStore)method_setImplementation(add, (IMP)revenant_add_store);
}
