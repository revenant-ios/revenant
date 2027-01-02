# CloudKit Web Services requests

The CloudKit backport sends the requests of the CloudKit Web Services Reference of Apple, at
`https://api.apple-cloudkit.com/database/1/{container}/{environment}/{database}/{operation}`, and reads their answers. The
document builders and the answer readers are in `frameworks/Backports/src/CloudKit/RevenantCKDocuments.m`,
`RevenantCloudKitPaths.m` and `RevenantCKRecords.m`; the operations that send them are in `CKOperations8.m`,
`CKOperations1210.m` and `CKContainerDatabase8.m`.

## What was checked, and against what

The reference is Apple's CloudKit Web Services Reference, archived at
`developer.apple.com/library/archive/documentation/DataManagement/Conceptual/CloudKitWebServicesReference/`. Its pages were
read through a summarising fetch, so the field names below are those of the page as summarised; where a page does not
state a field, this document says so and the backport does not send the field.

No request has been sent to Apple's service. A request needs the container's own key, and none is in this repository. Every
check below is a host test that compares the body that would be sent with the reference, or a host test of an answer. The
network path is not run against Apple's service, and nothing here claims it was.

## Requests

| Operation | Path | Body sent | Answer read | Host test |
| --- | --- | --- | --- | --- |
| `zones/modify` | `zones/modify` | `operations`: one `create` or `delete` per zone, each with `zone.zoneID` | `zones`: a Zone Dictionary, or an entry with `serverErrorCode` | `checkZoneModify` |
| `subscriptions/modify` | `subscriptions/modify` | `operations`: `create` or `delete`, each with `subscription` | `subscriptions`: a Subscription Dictionary, or an entry with `serverErrorCode` | `checkSubscriptionModify` |
| `subscriptions/lookup` | `subscriptions/lookup` | `subscriptions`: `[{subscriptionID}]` | `subscriptions` | `checkAnswers` |
| `records/lookup` | `records/lookup` | `records`: `[{recordName}]`, one request per zone, `zoneID` and `desiredKeys` at the top | `records`: a Record Dictionary, or an entry with `serverErrorCode` | `checkLookupAndChanges` |
| `records/query` | `records/query` | `query` (`recordType`, `filterBy`, `sortBy`), `zoneID`, `desiredKeys`, `resultsLimit`, `continuationMarker` | `records`, `continuationMarker` | `checkQueryDocument` |
| `changes/zone` | `changes/zone` | `zones`: `[{zoneID, syncToken, resultsLimit, desiredKeys}]` | `zones`: `syncToken`, `moreComing`, `records` (a record with `deleted` is a deletion), or `serverErrorCode` | `checkLookupAndChanges` |
| `changes/database` | `changes/database` | `syncToken`, `resultsLimit` | `zones`, `syncToken`, `moreComing` | not tested on the host |
| `zones/list`, `subscriptions/list` | the same path | none, sent as `GET` | as above | not tested on the host |
| `records/modify` | `records/modify` | see `records/modify` below | `records` | `checkShape` and the other `cloudkit_request_bodies` checks |

The path of every request names the database scope: `database/1/{container}/{environment}/{public|private|shared}/...`.
An operation that names no database is refused with `CKErrorInvalidArguments`, because the path without the scope is not one
the reference documents. Before, the operations sent their requests without the scope.

### Zone IDs and dates

A Zone ID Dictionary has `zoneName` and `ownerRecordName`. The backport sent `ownerName`, which the reference does not
document, and now sends `ownerRecordName`. A missing `ownerRecordName` in an answer means the current user's zone, which the
backport names `CKOwnerDefaultName`.

A record answer gives its creation and modification times in `created.timestamp` and `modified.timestamp`, as milliseconds
since 1970, and its users in `created.userRecordName` and `modified.userRecordName`. These fill `creationDate`,
`modificationDate`, `creatorUserRecordID` and `lastModifiedUserRecordID`. Before, the backport read `creationDate` and
`modificationDate` keys that the reference does not have.

### How a value is recognised as a date

A value is a date only where the reference names it as one. Those places are `created.timestamp` and `modified.timestamp` of a
record answer, which fill `creationDate` and `modificationDate`; a timestamp that is a number of milliseconds is read as a
date, and one that is text is not. The backport read text as an ISO 8601 date before; the reference gives no text form for a
timestamp, so that reading is removed.

### Dates in field values

A date is sent as a number of milliseconds since 1970, as the reference's Date/Time type says. The reference does not say how
a field value in an answer marks its type: a Record Field Dictionary is `{value, type}` with `type` optional, and the page
gives no list of type names for an answer. The backport therefore reads every number of a field as an `NSNumber`, and a date
stored in a field comes back as its number of milliseconds. This is a limit of the reference, not a choice of the backport;
the backport does not guess a date from a number or from a string.

## Errors in answers

An entry of an answer is an error when it has `serverErrorCode`, as the Record, Zone and Subscription Fetch Error Dictionaries
have it. The reference states no other discriminator. The code of the error is the one `serverErrorCode` maps to, and
`reason`, `retryAfter` and `redirectURL` are kept with it. Before, the backport looked for a `serverError` key, which the
reference does not have, so a failed entry was stored as a saved record.

## Queries

A query sends `query.recordType`, `query.filterBy` and `query.sortBy`. The reference lists these comparators: `EQUALS`,
`NOT_EQUALS`, `LESS_THAN`, `LESS_THAN_OR_EQUALS`, `GREATER_THAN`, `GREATER_THAN_OR_EQUALS`, `BEGINS_WITH`, `IN`, and more the
backport does not use. A predicate of several terms joined by AND is sent as several `filterBy` entries. The reference does not
state how the entries combine; the backport reads them as AND, as CloudKit queries combine their filters. An OR, a NOT, a
comparison that is case-insensitive or modified with ANY, ALL or SOME, a `LIKE` or a `CONTAINS` has no form in the reference,
and is refused with `CKErrorInvalidArguments`.

The system fields of the reference are `recordName`, `createdTimestamp`, `modifiedTimestamp`, `createdUserRecordName`,
`modifiedUserRecordName`, `parent` and `share`, and a filter or a sort descriptor names one of them with `systemFieldName`.
The backport maps `recordID`, `creationDate`, `modificationDate`, `creatorUserRecordID`, `lastModifiedUserRecordID`, `parent`
and `share` to them.

A continuation keeps the body of the first request, with its query, inside the cursor; the reference's `continuationMarker`
is carried with it. The reference does not say whether a continuation request must repeat the query, so the backport repeats
it.

The reference does not say whether `zoneWide` has a default when `zoneID` is nil, so the backport sends neither.

## Subscriptions

A Subscription Dictionary has `subscriptionID`, `subscriptionType` (`zone` or `query`), `zoneID`, `query`, `firesOn`,
`firesOnce`, `zoneWide` and `notificationInfo`. `firesOn` is `create`, `update` or `delete`; `firesOnce` is a Boolean.

- A zone subscription omits `zoneID`, `query` and `firesOn`, as the reference says. The reference does not say which zone a zone
  subscription then watches, so the backport does not send the zone of a `CKRecordZoneSubscription`, and this is not proved.
- A database subscription has no form in the reference, which lists zone and query subscriptions. It is refused.
- The notification keys the reference documents are `alertBody`, `alertLocalizationKey`, `alertLocalizationArgs`,
  `alertActionLocalizationKey`, `alertLaunchImage`, `soundName`, `shouldBadge` and `shouldSendContentAvailable`. A notification
  title, subtitle, category, desired keys or mutable content has no form in the reference and is refused.
- A save sends `operationType: create`. The reference has an `update` as well, but it does not say whether a `create` of an
  existing subscription replaces it, and the backport has no change tag to choose between them. This is not proved.
- A subscription that is read back keeps its predicate only for the comparators above and for field names; a filter on a system
  field comes back without its predicate term.

## Records modify

The body of `records/modify` is `operations`, `zoneID` and `atomic`, and each operation carries `operationType` and `record`.
`create`, `update`, `forceUpdate` and `forceDelete` are used, as before. The reference documents `zoneID` at the top and
`atomic` for custom zones. A record with encrypted values, a parent or a share is refused, as the reference documents no way to
send them.

## Records in several zones

The reference takes one zone per `records/modify` request. `CKModifyRecordsOperation` with records or deletions of several
zones sends one request per zone, in the order in which the zones first appear, and the requests are sent together.

- `atomic` is sent with each request. The reference says it applies to custom zones, and each request is one zone, so
  atomicity holds within a zone. No transaction spans zones, because the reference has none; a zone that fails does not
  undo a zone that succeeded.
- A record that has no form in the reference (encrypted values, a parent or a share, a list of assets) is refused with
  `CKErrorInvalidArguments` in `CKPartialErrorsByItemIDKey`, keyed by its `CKRecordID`; the other records of its zone are
  sent.
- A request that fails as a whole fails each of its records with that error. The operation finishes with
  `CKErrorPartialFailure` when any record failed, and with the saved records and the deleted record IDs otherwise.
- The answer of a request gives one result per record, in the same order as the operations. A success is a Record
  Dictionary, or a deletion when it has `deleted`; an error has `serverErrorCode`.

The planning of the requests is `RevenantCKModifyRecordsPlans`, which `cloudkit_request_bodies` checks on the host. The
requests themselves are not sent to Apple's service.

## Assets

A save uploads the assets it sends, in the steps of the reference's "Uploading Assets" page:

1. `assets/upload` with `zoneID` and `tokens`, one token per asset field: `{recordName, recordType, fieldName}`. Records of
   each zone get their own request, with that zone's `zoneID`. The answer gives `tokens`, each with the `url` to upload to.
   Uploads are keyed by the record's `CKRecordID`, so two records of one name in two zones keep their own assets.
2. The file is sent to that URL as a `POST` whose body is the file itself, streamed from the file on disk with an input
   stream and a `Content-Length` of the file's size, so the file is not read into memory. The `Content-Type` is
   `application/x-www-form-urlencoded`, which the reference's `curl -d@file` example sends. The answer holds `singleFile`,
   with `wrappingKey`, `fileChecksum`, `receipt`, `referenceChecksum` and `size`.
3. The `singleFile` dictionary is the `value` of the asset's field in `records/modify`, without the `singleFile` wrapper,
   as the reference's example shows.

Which assets are uploaded follows the save policy. The backport sends the fields the policy sends (all of them for
`CKRecordSaveAllKeys` and for a new record, the changed ones otherwise), and uploads a sent asset only when its field has
changed or the record was never fetched. An asset of a fetched record that is not changed is not uploaded, and it is not
sent either: the reference says `update` and `forceUpdate` change only the fields they send, so the server keeps it. The
reference's `assets/rereference` page is for using an asset in another record and describes no re-save of an unchanged
asset, so the backport does not send a fetched asset's dictionary back. A fetched asset has no local file, so a changed
fetched asset without a new file fails its record with `CKErrorAssetFileNotFound`.

An asset that cannot be uploaded fails only its record, with the error of that step: `CKErrorAssetFileNotFound` for a file
that is missing or not set, or the error the step answered. Without `atomic`, the other records of the zone are saved. With
`atomic` (a custom zone), the batch of the zone is not sent, and each of its other records fails with
`CKErrorBatchRequestFailed`, as the SDK documents for an atomic batch with a failed item. The operation reports
`CKErrorPartialFailure` with every record's error under `CKPartialErrorsByItemIDKey`.

The reference says an upload URL is valid for 15 minutes and that a file is at most 15 MB. The backport does not check the
size itself: the SDK has no error for a file that is too large, and the server's answer is returned as it is.

A list of assets has no upload step in the reference that the backport can follow, so a record with one is refused with
`CKErrorInvalidArguments`. An asset that is read back from an answer is not downloaded: the reference's `downloadURL` is not
read.

Tested on the host: the upload runs against a local HTTP server, in-process, that checks the method, the `Content-Length` and
the MD5 of the bytes it receives. A 64 MB file is uploaded, and the test fails if the peak memory grows by 32 MB or more. The
save path is tested with a test transport that replaces the requests: an unchanged fetched asset is not uploaded, an
unreadable asset fails only its record, and each kind of failure releases the records and the assets. No upload has been
made to Apple's service.

## Cancel and completion

A `CKOperation` is a concurrent `NSOperation`: it is executing until it finishes with its own completion, not when its
`main` returns. Before, the system took it as finished when `main` returned, so `-cancel` had no effect on a request in
flight. A modify operation checks for cancellation before it uploads each asset and before it sends `records/modify`. A
cancelled operation finishes with `CKErrorOperationCancelled` and sends no later request, also when it was cancelled before
it started. A request that is already in
flight is not aborted: its answer is delivered as it arrives.

When every request of a fetch or a modify of records fails, as without a network or an account, the operation reports that
error itself. `CKErrorPartialFailure` means that some items failed and the operation went through.

An operation keeps a strong reference to itself until it finishes, so an operation started without a queue, and released
before its answer, still reports the answer.

## Item callbacks

A successful deletion calls `perRecordDeleteBlock` with no error, and a failed deletion calls it with its error. A deletion
does not call `perRecordSaveBlock`. Zone and subscription deletions call their per-item blocks with the answer for each
item.

## Transport

The requests are sent with `NSURLConnection sendAsynchronousRequest:queue:`. Before, each request was scheduled on the run
loop of the thread that started it; an operation runs on a queue thread whose run loop is not run, so the answers of those
requests could not arrive.

Proved on iOS 6.1.3 in the emulator, by the runtime case `cloudkit_operations`: a loopback HTTP server runs in the app's
process, and an `NSURLProtocol` routes `apple-cloudkit.com` requests to it, so `NSURLConnection`, the stream upload and the
concurrent operation run on iOS 6. The case fetches on an `NSOperationQueue` and with released operations, queries two
pages, saves with an asset, cancels before start and in flight, and uses the `CKDatabase` convenience methods, with a
negative control. The emulator is not a device: the timing of a real network is not proved.

## Credentials

A request is signed with the container's key: a `.p8` file in the app bundle, named by `CKWebServicesKeyFileName` or
`<container>.p8`, and the team identifier in `CKWebServicesTeamIdentifier`. The key file is a PEM of PKCS#8 (`BEGIN PRIVATE
KEY`, as Apple issues it) or SEC1 (`BEGIN EC PRIVATE KEY`). The reader takes the base64 body between the header and the END
line, tolerates CRLF and text before the header, reads the 32-byte scalar from the DER, and refuses truncated or malformed
DER without reading past its end. Before, the reader took the text up to the last dashes, so a key from Apple was never read
and every request answered `CKErrorNotAuthenticated`.

Proved on the host by `cloudkit_credentials`, under AddressSanitizer: the scalars of the PKCS#8, SEC1, CRLF and preamble forms
equal the scalars openssl reports for the same key, and the four malformed inputs are refused. Not proved: that a signature
made with the key verifies against its public key. The signer is micro-ecc, which has only an iOS build in the package store
and no host build, and its verifier is not exported to the app, so neither check runs here.

## Default database

An operation without a database uses `[container privateCloudDatabase]`, as the SDK documents for `CKDatabaseOperation`; a
database set on the operation is used instead. The container is the operation's configuration container, and without one the
default container. Before, such an operation had no container and failed with `CKErrorBadContainer`. Proved on the host by
`cloudkit_credentials`, and on iOS 6.1.3 by the runtime case, which queues operations with a configuration container.

## Not compared or not done

- `zones/lookup` is not compared with the reference. `users/*`, `shares/*` and `tokens/*` are not compared either: their
  operations (`CKDiscoverUserIdentitiesOperation`, `CKFetchShareMetadataOperation`, `CKAcceptSharesOperation`,
  `CKShareRequestAccessOperation`, `CKFetchWebAuthTokenOperation`) are `CKOperation`s without a database, which the database
  scope of the paths needs. They now fail with `CKErrorInvalidArguments` instead of sending a path without that scope.
- `changes/database` and `changes/zone` are compared with their pages, and `changes/zone` is only for private and shared
  databases. A deletion in `changes/zone` is a record with `deleted`, and the reference gives no type for it; the backport
  passes the record's `recordType` when it has one, and an empty string otherwise.
- `fetchAllChanges` has no form in the reference and is refused.
- Swift names: see `api-gaps.txt`.
