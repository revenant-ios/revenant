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

No request has been sent to Apple's service. A request needs the container's API token, and none is in this repository. Every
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

A list of assets is refused on save. The reference's upload step names one field per token (`fieldName`, "the name of an Asset
or Asset list field"), and its `singleFile` answer is for one asset, so no upload of the items of a list is described. The
record is refused for its own item with `CKErrorInvalidArguments`, which names the list, under `CKPartialErrorsByItemIDKey`;
the top-level error is `CKErrorPartialFailure`. Proved on the host by `cloudkit_assets`.

### Downloading fetched assets

The Asset Dictionary in `Types.html` has `downloadURL`, "Location of the asset data to download. Present only when fetching the
enclosing record". A fetched `CKAsset` gets a local `fileURL` from that download, and the backport does it before the record
is delivered:

- **Where the bytes go.** The file is streamed to disk in chunks, and never held in memory. It is written as
  `<name>.partial` beside its final name, and renamed to the final name only when the bytes are complete. A failed, refused,
  short or cancelled download removes its partial file, so no file that looks complete is left for a failed transfer.
- **The size.** The Asset Dictionary's `size` is the size of the file. A download that ends before it, or runs past it, fails
  its record. The `Content-Length` of the response must also be that size, when the response names one.
- **The checksum is not verified.** The reference calls `fileChecksum` "Signature of the file returned from the file upload
  step" and names no algorithm, so the backport does not check it. The name of the cached file is the SHA-256 of the
  `fileChecksum`, and that is the only use the backport makes of it.
- **Progress and results.** `perRecordProgressBlock` reports fractions below 1.0 for a record with an asset while its asset
  downloads; the transfer never reports 1.0 itself. Each record gets exactly one 1.0, before its `perRecordCompletionBlock`,
  as `CKFetchRecordsOperation.h` documents. A record whose asset fails is delivered to `perRecordCompletionBlock` with the
  error and is not delivered as a success. The fetch's operation error is `CKErrorPartialFailure`, with the error under
  `CKPartialErrorsByItemIDKey`. A query reports the same through `recordMatchedBlock`, and `fetchRecordWithID` answers the error.
- **Application callbacks** run on a serial queue of their own operation, never inside a transfer. A transfer has a queue of
  its own, so a slow callback holds up neither another operation's transfer nor another operation's callbacks, and an
  application may wait in a completion for another fetch. Each transfer writes to a file named for it, so two operations that
  fetch the same asset at once each have their own partial file; a file that is already complete at the end is kept, and the
  other transfer's partial file is removed.
- **Changes.** The library has two operations that return records. `CKFetchRecordChangesOperation` has a `recordChangedBlock`
  with no error, so a record whose download fails is not delivered, and the failure is the operation's error. The newer
  `CKFetchRecordZoneChangesOperation` has `recordWasChangedBlock(recordID, record, error)`, which reports a failed record with
  its error, and a `recordZoneFetchCompletionBlock` per zone with an error. Its header says a token returned before an error
  "along with the record changes that preceded it, are valid", which is why a token is not taken further than that: a zone or
  changes answer with a failed download is given the token it was requested with, not the new one, so the next fetch brings
  the batch again. Records already delivered come again, and a record whose download succeeded is not skipped. The headers do
  not say what an application should do; this is the backport's choice. The operation's top-level error is
  `CKErrorPartialFailure` for the zone operation and the download's error for the older one. Not proved against Apple.
- **One block at a time.** The zones of a changes operation are delivered one after another, so its blocks never run at the
  same time. `cloudkit_assets` checks it with six zones.
- **Cancellation.** Cancelling the operation cancels the running transfer. The record whose download was running, and each
  record not yet downloaded, gets `CKErrorOperationCancelled`, and a fetch's operation error is also `CKErrorOperationCancelled`
  rather than a partial failure. The headers do not document this, and Apple's pages for `CKErrorOperationCancelled` and
  `CKOperation` render no text in our fetch, so the choice is the backport's and not checked against Apple. The host test and
  the device case each check a 64 MB transfer that must stop well before its end.
- **Plain http.** A `downloadURL` with the `http` scheme is refused unless the configured service itself is `http`. The service
  is `https` in every build, so no download over plain http is made; the host case `cloudkit_assets` checks the refusal with a
  record whose `downloadURL` names the loopback server over `http`.
- **Where the files live, and who removes them.** The files are in `Library/Caches/org.revenant.cloudkit/assets`, which iOS may
  purge under storage pressure, as it does every Caches folder. The backport does not bound the folder's size and does not
  delete a finished file except to replace it with one of the same name. An application that needs a bound removes the files it
  no longer uses. A download of a file already there with the same size is not repeated; that is the cache.
- **Items of a fetched list** are downloaded like single assets, since the Asset Dictionary in the reference is the same for
  either.

Proved on the host by `cloudkit_assets` (38 checks). Before this change, these checks failed: one progress 1.0 per record; plain
http refused; a cancelled fetch's operation error; a second fetch awaited inside a completion; two fetches of one asset at once
(both succeed, and each holds the whole file); a cancel at any moment ending within 3 s; 6000 records on a 512 KB thread (the
recursion overflowed the stack); the changes download, its error and its token, for both changes operations. The other checks
passed before and after: the streamed bytes, the short, refused and cancelled downloads leaving no file, the cached file, a
list's items, a list refused on save, and forty assets fetched at once. The shared-set defect is not shown by a test: forty
concurrent downloads did not fail on the old code, so it is removed by the code's structure, not by a failing check.

Proved on iOS 6.1.3 by the runtime case `cloudkit_assets`, with its negative control, and memory sampled during the download
(resident size, sampled every 5 ms): an 8 MB asset grows it by 3.3 MB and a 32 MB asset by 5.5 MB, so the file is streamed.
The growth does not scale with the size, as a file held in memory would (a whole-file buffer would add about 24 MB for the
32 MB file). Earlier runs measured 4.5 MB and 5.6 MB for the same sizes.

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

## Authentication

The reference's authentication is two query items, and no header. "To access a container as a user, append this subpath to
the end of the web service URL. Provide an API token you created using CloudKit Dashboard and optionally, a web token to
authenticate the user" (`SettingUpWebServices.html`, Composing Web Service Requests), written as
`?ckAPIToken=[API token]&ckWebAuthToken=[Web Auth Token]`.

- **API token.** "An API token allowing access to the container. The `ckAPIToken` key is required." It is created per
  container by its developer. The backport reads it from the app's Info.plist, in a `CKAPITokens` dictionary keyed by
  container identifier. `CKAPITokens` is the backport's own key; the reference does not name a place for the token. Without
  an API token for the container, every request fails with `CKErrorNotAuthenticated` before it is sent.
- **Web auth token.** Sent as `ckWebAuthToken`; "it is optional, but if omitted and required, the request fails". It
  expires 30 minutes after it is created, or after 2 weeks when the user chose "Keep me signed in". "Each token is intended
  for a single round trip to the server. Whenever a token is sent to the server, a new token is provided in the response from
  the server. Once the response is received, the previous token is no longer valid. It must be discarded and the new,
  returned token used in the next request." The backport keeps it in the keychain, per container and environment, and the
  old NSUserDefaults entries are removed. A private or shared request waits for the previous one of its container and
  environment, so each request sends the token the response before it returned. The stored token is deleted only when the
  server refuses it, with status 401 or 421 (`ErrorCodes.html`). A request that gets no HTTP answer (no network, a timeout, a
  lost connection), and any other status such as a 503, keeps the stored token. An answer without a new token keeps the old
  one too. If the server has already used that token, the next request is refused and the token is deleted then. A token the
  keychain cannot store is kept, and the error is logged with its OSStatus; the operation reports the server's own answer,
  and the next request is refused. The private requests of a container run one at a time, and the lane is released before
  the completion runs, so a completion may send another private request and wait for it. Proved on the host by
  `cloudkit_transport`, which drives the transport through a loopback server and a store that can fail: a lost connection,
  a 503, a store failure and a request awaited inside a completion each have a check.
- **Where the next token is read from.** The reference says a new token is provided in the response, but it does not name
  the key that carries it (`SettingUpWebServices.html`, and the Types, Querying and Modifying pages give no key either). The
  backport reads a top-level `ckWebAuthToken` in the response body, which is the backport's own assumption, taken from the
  query item's name. Not proved against Apple.
- **Encoding.** "To URL encode the `ckWebAuthToken` string, replace '+' with '%2B', '/' with '%2F', and '=' with '%3D'."
  The backport escapes those three and the other characters the URL standard reserves (`!*'();:@&=+$,/?%#[]`), so a token
  is sent in the same form whatever characters it has. Proved by `cloudkit_operations` on iOS 6.1.3: the query of a private
  request is exactly `ckAPIToken=test-api-token&ckWebAuthToken=seed%2B%2F%3D1` for the token `seed+/=1`.
- **Refusal.** The Error Codes page lists `AUTHENTICATION_REQUIRED`, "The request requires authentication but none was
  provided", with HTTP status 421, and `AUTHENTICATION_FAILED`, "Authentication was rejected", with 401 (`ErrorCodes.html`).
  The backport maps both to `CKErrorNotAuthenticated`. The error keeps `redirectURL`, which the reference gives with
  `AUTHENTICATION_REQUIRED`; the page gives that key as "[redirect URL]" and describes it only as the sign-in address.
  A refused request does not carry a new token, so the stored one is discarded. Proved on iOS 6.1.3 by
  `cloudkit_operations`: a token the server has replaced is refused with `CKErrorNotAuthenticated`, and the error carries the
  sign-in URL the server sent.
- **Public database.** The reference does not say that a public read needs a user. The backport sends the API token alone
  for the public database, and the runtime case reads a public record with no web auth token stored, and the query of that
  request is exactly `ckAPIToken=test-api-token`.
- **Account status.** With a web auth token stored for the container and environment the status is
  `CKAccountStatusAvailable`, otherwise `CKAccountStatusNoAccount`, as a device without an iCloud account gives. This is
  the backport's rule; the reference does not define account status.

### Sign-in

The reference describes the sign-in: the sign-in page returns `ckWebAuthToken` "through a custom URL, as in
`https://[my-callback-url]/?ckWebAuthToken=[Web Auth Token]`", or, without a custom URL, "register an event listener with the
window object to be notified when the user signs in" (`SettingUpWebServices.html`). The redirect URL of an
`AUTHENTICATION_REQUIRED` answer is that sign-in page.

The backport does not show the page and does not receive the token. An unmodified application gives the backport no
callback URL and has no call that the backport could see to present the page, and the reference's sign-in runs in the
application's own window or web view. iOS 6 has a web view, but nothing in the public CloudKit API tells the backport that
the application wants it shown. So the token of a signed-in user reaches the backport only through the keychain entry this
class writes, which the application does not write, and private and shared databases fail with `CKErrorNotAuthenticated`
for an unmodified application. This is not implemented, and it is not faked.

### What an unmodified application gets

An application built without a token from its container's developer carries no API token. The reference says the API token
is "created using CloudKit Dashboard" by the developer, so without one, the backport behaves as a device that is not signed in
to iCloud: public reads need the token, and the backport sends no request without one. The place for a token is the
`CKAPITokens` key of the application's Info.plist, which the application sets. The backport does not read a token from
anywhere else, and it does not take one from the system.

### Server-to-server keys

The reference's server-to-server requests are signed with three headers, `X-Apple-CloudKit-Request-KeyID`,
`X-Apple-CloudKit-Request-ISO8601Date` and `X-Apple-CloudKit-Request-SignatureV1`, for the public database "from a server
process or script", and "if you use both methods, the request will fail" (`SettingUpWebServices.html`). A key is a private
key for a server. The backport does not send these headers, and it does not carry a key: a private key inside an application
can be taken from the application by anyone.

The earlier backport's JWT in a `Bearer` header, signed with a key in the app bundle, is removed. The reference names neither
a JWT nor a `Bearer` authorization.

## Default database

An operation without a database uses `[container privateCloudDatabase]`, as the SDK documents for `CKDatabaseOperation`; a
database set on the operation is used instead. The container is the operation's configuration container, and without one the
default container. Before, such an operation had no container and failed with `CKErrorBadContainer`. Proved on the host by
`cloudkit_credentials`, and on iOS 6.1.3 by the runtime case, which queues operations with a configuration container.

## Formats checked against the reference

Each request's keys were read from its reference page (the archived CloudKit Web Services Reference) and compared with what
the backport sends. The check is by reading, not by Apple's service.

| Request | Reference page | Result |
| --- | --- | --- |
| `zones/modify` | `ModifyZones.html`: `operations` of `operationType` `create` or `delete`, each with `zone.zoneID` | matches |
| `subscriptions/modify` | `ModifySubscriptions.html`: `operations` of `create`, `update` or `delete`, each with `subscription` | matches; the backport sends `create` and `delete` only |
| `subscriptions/list` | `GetSubscriptions.html`: `GET`, no body | matches |
| `records/lookup` | `LookupRecords.html`: `records` of `recordName`, `zoneID`, `desiredKeys`, `numbersAsStrings` | matches |
| `records/query` | `QueryingRecords.html`: `query`, `zoneID`, `resultsLimit`, `continuationMarker`, `desiredKeys`, `zoneWide`, `numbersAsStrings` | matches; the comparators are not listed on that page, so they are not compared |
| `records/modify` | `ModifyRecords.html`: `operations`, `zoneID`, `atomic`, `desiredKeys`, `numbersAsStrings`; `operationType` of `create`, `update`, `forceUpdate`, `delete`, `forceDelete` (and `replace`, `forceReplace`, which the backport does not send) | matches; the record keys are `recordName`, `recordType`, `fields`, `recordChangeTag` |
| `changes/database` | `FetchingDatabaseChanges(changeszone).html`: `syncToken`, `resultsLimit` | matches |
| `changes/zone` | `FetchingRecordZoneChanges(changeszone).html`: `zones` of `zoneID`, `reverse`, `desiredKeys`, `numberAsStrings`, `resultsLimit`, `desiredRecordTypes` | see the list below |
| `assets/upload` | `UploadAssets.html`: `zoneID`, `tokens` of `recordName`, `recordType`, `fieldName`; answer `tokens` with `url`, and `singleFile` | matches |
| Zone ID | `Types.html`, Zone ID Dictionary: `zoneName` (required), `ownerRecordName` | matches, and the changes page's example with `ownerName` is not the dictionary |
| Deleted record | `Types.html`, Common Response Keys: `deleted` | matches |
| Error names | `ErrorCodes.html` | the backport maps these names; see the list below |

Fields the backport sends, or reads, that the reference does not have:

- `changes/zone`: a `syncToken` key in each zone entry. The reference's zone entry has no such request key; the page says to
  request more changes "using the included `syncToken` key" without naming where it goes. Not proved against Apple.
- The `X-CloudKit-Container` header, which the backport sent on every request. The reference names no such header; it is
  removed.
- The `Content-Type` of the file POST to an upload URL is `application/x-www-form-urlencoded`, the `curl -d@` default. The
  reference gives no header for the file step, and the backport sends this one.
- The `CKAPITokens` Info.plist key, and the `ckWebAuthToken` top-level response key. The reference names neither (see
  Authentication).
- Error names the backport used before and that `ErrorCodes.html` does not list (`RATE_LIMIT`, `SERVICE_UNAVAILABLE`,
  `NOT_IMPLEMENTED`) are removed. Names the page lists and the backport does not map: `EXISTS` (409), which falls to
  `CKErrorInternalError`.

Limits the reference states and the backport does not enforce: an upload URL is valid for 15 minutes and a file is at most
15 MB (`UploadAssets.html`). The backport does not check either, as before.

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
