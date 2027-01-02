#import <Foundation/Foundation.h>
#import <CoreLocation/CoreLocation.h>
#import <CloudKit/CloudKit.h>

@class CKContainer, CKDatabase, CKRecord, CKRecordID, CKRecordZone, CKRecordZoneID, CKQuery, CKQueryCursor;

NS_ASSUME_NONNULL_BEGIN

extern NSString *const RevenantCKHost;
extern NSString *const RevenantCKDevelopmentEnvironment;
extern NSString *const RevenantCKProductionEnvironment;

extern NSError *RevenantCKError(CKErrorCode code, NSString *_Nullable message, NSDictionary *_Nullable extra);
extern NSError *RevenantCKErrorFromPayload(NSDictionary *payload, NSDictionary *_Nullable extra);
extern NSError *RevenantCKNotAuthenticated(void);
extern NSError *RevenantCKBadContainer(NSString *_Nullable containerIdentifier);
extern NSError *RevenantCKTransportError(NSError *underlying);

extern NSString *const RevenantCKRedirectURLKey;

@protocol RevenantCKWebAuthStore <NSObject>
- (nullable NSString *)tokenForAccount:(NSString *)account;
- (int32_t)setToken:(nullable NSString *)token forAccount:(NSString *)account;
@end

@interface RevenantCKKeychainWebAuthStore : NSObject <RevenantCKWebAuthStore>
@end

@interface RevenantCKCredentials : NSObject
+ (instancetype)shared;
- (instancetype)initWithStore:(id<RevenantCKWebAuthStore>)store;
- (nullable NSString *)apiTokenForContainer:(NSString *)containerIdentifier;
- (nullable NSString *)webAuthTokenForContainer:(NSString *)containerIdentifier environment:(NSString *)environment;
- (int32_t)setWebAuthToken:(nullable NSString *)token forContainer:(NSString *)containerIdentifier environment:(NSString *)environment;
- (nullable NSString *)userRecordIDForContainer:(NSString *)containerIdentifier;
- (void)setUserRecordID:(nullable NSString *)userRecordID forContainer:(NSString *)containerIdentifier;
@end

extern NSString *RevenantCKQueryEscape(NSString *value);

typedef void (^RevenantCKCompletion)(id _Nullable body, NSError *_Nullable error);

@interface RevenantCKTransport : NSObject
+ (instancetype)shared;
- (instancetype)initWithCredentials:(RevenantCKCredentials *)credentials;
- (void)sendAnswer:(NSURLRequest *)request completion:(void (^)(id _Nullable payload, NSInteger status, NSError *_Nullable error))completion;
- (void)performContainer:(CKContainer *)container
                database:(nullable CKDatabase *)database
             environment:(NSString *)environment
                  method:(NSString *)method
                    path:(NSString *)path
                    body:(nullable NSDictionary *)body
              completion:(RevenantCKCompletion)completion;
- (void)send:(NSURLRequest *)request completion:(RevenantCKCompletion)completion;
- (NSString *)environmentForContainer:(CKContainer *)container;
- (void)setContainer:(CKContainer *)container forDatabase:(CKDatabase *)database environment:(NSString *)environment;
- (NSMapTable *)containerForDatabase;
- (NSMapTable *)environmentForDatabase;
@property (nonatomic, strong, nullable) NSMapTable *containers;
@property (nonatomic, strong, nullable) NSMapTable *environments;
@end

extern NSDictionary *_Nullable RevenantCKSubscriptionDocument(CKSubscription *subscription, NSError **error);
extern CKRecordZone *_Nullable RevenantCKZoneWithDocument(NSDictionary *document);
extern CKSubscription *_Nullable RevenantCKSubscriptionWithDocument(NSDictionary *document);
extern NSDictionary *_Nullable RevenantCKModifyZonesDocument(NSArray<CKRecordZone *> *saves, NSArray<CKRecordZoneID *> *deletes, NSError **error);
extern NSDictionary *_Nullable RevenantCKModifySubscriptionsDocument(NSArray<CKSubscription *> *saves, NSArray<CKSubscriptionID> *deletes, NSError **error);
extern NSDictionary *_Nullable RevenantCKLookupRecordsDocument(NSArray<CKRecordID *> *recordIDs, NSArray *_Nullable desiredKeys, NSError **error);
extern NSDictionary *RevenantCKFetchChangesDocument(CKRecordZoneID *zoneID, NSString *_Nullable syncToken, NSUInteger resultsLimit, NSArray *_Nullable desiredKeys);
extern NSError *_Nullable RevenantCKItemError(NSDictionary *_Nullable document);
extern NSArray<NSDictionary *> *RevenantCKModifyRecordsPlans(NSArray<CKRecord *> *saves, NSArray<CKRecordID *> *deletes,
                                                      CKRecordSavePolicy policy, BOOL atomic, NSDictionary *uploaded,
                                                      NSDictionary *_Nullable *_Nullable refused);
extern NSDictionary *RevenantCKAnswerInZone(NSDictionary *document, CKRecordZoneID *_Nullable zoneID);
extern NSDictionary *RevenantCKFieldsSnapshot(CKRecord *record);
extern NSDictionary *_Nullable RevenantCKModifyRecordsDocument(NSArray<CKRecord *> *saves, NSArray<CKRecordID *> *deletes,
                                                               CKRecordSavePolicy policy, BOOL atomic, NSError **error);
extern NSDictionary *_Nullable RevenantCKModifyRecordsDocumentWithAssets(NSArray<CKRecord *> *saves, NSArray<CKRecordID *> *deletes,
                                                                        CKRecordSavePolicy policy, BOOL atomic, NSDictionary *uploaded,
                                                                        NSDictionary *_Nullable *_Nullable refused, NSError **error);
extern NSArray<NSString *> *_Nullable RevenantCKRecordAssetKeys(CKRecord *record, NSError **error);
extern NSArray<NSString *> *RevenantCKRecordAssetUploadKeys(CKRecord *record, CKRecordSavePolicy policy);
extern BOOL RevenantCKRecordSendsAllKeys(CKRecord *record, CKRecordSavePolicy policy);
extern NSDictionary *_Nullable RevenantCKAssetServerDocument(id _Nullable value);
extern void RevenantCKAssetSetFileURL(CKAsset *asset, NSURL *fileURL);
typedef void (^RevenantCKRecordProgress)(CKRecord *record, double fraction);
typedef void (^RevenantCKRecordDelivery)(CKRecord *record, NSError *_Nullable error);
extern void RevenantCKPrepareRecords(NSArray<CKRecord *> *records, CKOperation *_Nullable operation,
                                     RevenantCKRecordProgress progress, RevenantCKRecordDelivery deliver, void (^finished)(void));
extern NSArray *_Nullable RevenantCKAssetTokens(NSArray<CKRecord *> *records, CKRecordSavePolicy policy, NSError **error);
extern NSDictionary *RevenantCKAssetToken(CKRecord *record, NSString *fieldName);
extern NSString *_Nullable RevenantCKAssetUploadURL(NSDictionary *answer, NSString *recordName, NSString *fieldName);
extern void RevenantCKUploadAssetFile(NSURL *file, NSURL *destination, void (^completion)(NSDictionary *_Nullable singleFile, NSError *_Nullable error));
extern void RevenantCKUploadAssets(CKContainer *_Nullable container, CKDatabase *_Nullable database, NSArray<CKRecord *> *records,
                                   CKRecordSavePolicy policy, CKOperation *_Nullable operation,
                                   void (^completion)(NSDictionary *_Nullable uploaded, NSDictionary *_Nullable failures, NSError *_Nullable cancelled));
@interface CKAsset (RevenantCKServerDocument)
- (instancetype)initRevenantWithServerDocument:(NSDictionary *)document;
@end
extern NSData *_Nullable RevenantCKSystemFieldsSnapshotToken(CKServerChangeToken *_Nullable token);
extern CKServerChangeToken *_Nullable RevenantCKServerTokenFromData(NSData *data);
extern NSDictionary *RevenantCKSystemFieldsSnapshot(CKRecord *record);

extern CKUserIdentity *_Nullable RevenantCKUserIdentityWithDocument(NSDictionary *document);
extern CKUserIdentityLookupInfo *_Nullable RevenantCKLookupInfoWithDocument(NSDictionary *document);
extern CKShareParticipant *_Nullable RevenantCKShareParticipantWithDocument(NSDictionary *document);
extern CKShareMetadata *_Nullable RevenantCKShareMetadataWithDocument(NSDictionary *document, CKContainer *_Nullable container);

@interface RevenantCKOPScheduler : NSObject
+ (void)add:(NSOperation *)operation;
+ (void)complete:(NSOperation *)operation;
+ (void)cancelAll;
@end

@interface CKDatabase (RevenantCKPrivate)
- (nullable CKContainer *)ck_container;
@end

@interface CKContainer (RevenantCKPrivate)
- (nullable CKRecordID *)currentUserRecordID;
@end

@interface CKOperation (RevenantCKShared)
- (void)revenant_setUp;
- (void)revenant_finish;
- (nullable NSError *)partialFailureWithItems:(NSDictionary *)items;
- (void)runMethod:(NSString *)method path:(NSString *)path body:(nullable NSDictionary *)body
      completion:(void (^)(id _Nullable body, NSError *_Nullable error))completion;
- (nullable CKDatabase *)revenant_requestDatabase;
- (void)revenant_send:(NSString *)method path:(NSString *)path body:(nullable NSDictionary *)body
           completion:(void (^)(id _Nullable answer, NSError *_Nullable error))completion;
- (void)revenant_sendAll:(NSArray<NSDictionary *> *)requests
              completion:(void (^)(NSArray *answers, NSArray *errors))completion;
@end

extern CKUserIdentity *_Nullable RevenantCKUserIdentityWithDocument(NSDictionary *document);
extern CKUserIdentityLookupInfo *_Nullable RevenantCKLookupInfoWithDocument(NSDictionary *document);
extern CKShareParticipant *_Nullable RevenantCKShareParticipantWithDocument(NSDictionary *document);
extern CKShareMetadata *_Nullable RevenantCKShareMetadataWithDocument(NSDictionary *document, CKContainer *_Nullable container);

extern NSString *RevenantCKDatabaseRoot(CKDatabase *database);
extern NSString *RevenantCKDatabaseScopeName(CKDatabase *database);
extern NSString *RevenantCKRequestPath(NSString *containerIdentifier, NSString *environment, NSString *scope, NSString *path);
extern NSDictionary *RevenantCKRecordIDDocument(CKRecordID *recordID);
extern CKRecordZoneID *_Nullable RevenantCKZoneIDFromDocument(NSDictionary *_Nullable json);
extern NSDictionary *RevenantCKZoneIDDocument(CKRecordZoneID *zoneID);
extern CKRecordID *_Nullable RevenantCKRecordIDFromDocument(NSDictionary *_Nullable json);

extern NSDictionary *_Nullable RevenantCKQueryDocument(CKQuery *query, NSString *_Nullable zoneID,
                                                      NSArray *_Nullable desiredKeys, NSUInteger resultsLimit,
                                                      NSError **error);
extern NSData *RevenantCKQueryCursorToken(NSDictionary *body, NSString *_Nullable continuationMarker);
extern NSDictionary *_Nullable RevenantCKQueryCursorBody(CKQueryCursor *cursor, NSString *_Nullable *_Nullable continuationMarker);
extern NSArray<CKRecord *> *RevenantCKRecordsFromResults(NSArray *results, NSSet *_Nullable desiredKeys);
extern CKRecord *_Nullable RevenantCKRecordFromResult(NSDictionary *result, NSSet *_Nullable desiredKeys);

extern id _Nullable RevenantCKValueFromJSON(id _Nullable json, Class _Nullable *_Nullable kind);
extern id _Nullable RevenantCKValueToJSON(id _Nullable value);
extern NSDictionary *RevenantCKFieldsToJSON(NSDictionary *fields);
extern NSDictionary *RevenantCKFieldsFromJSON(NSDictionary *_Nullable json);
extern NSDate *_Nullable RevenantCKDateFromJSON(id json);
extern NSString *RevenantCKMD5Hex(NSData *data);
extern double RevenantCKMilliseconds(NSDate *date);

NS_ASSUME_NONNULL_END
