#import "RevenantCloudKit.h"
#import "RevenantCKConstants.h"

#import <CoreFoundation/CoreFoundation.h>

NSString *const RevenantCKHost = @"https://api.apple-cloudkit.com";
NSString *const RevenantCKDevelopmentEnvironment = @"development";
NSString *const RevenantCKProductionEnvironment = @"production";
NSString *const RevenantCKRedirectURLKey = @"redirectURL";

static CKErrorCode RevenantCKCodeForServerError(NSString *server)
{
    static NSDictionary *codes;
    if (!codes) {
        codes = @{@"ACCESS_DENIED": @(CKErrorPermissionFailure),
                  @"ATOMIC_ERROR": @(CKErrorBatchRequestFailed),
                  @"AUTHENTICATION_FAILED": @(CKErrorNotAuthenticated),
                  @"AUTHENTICATION_REQUIRED": @(CKErrorNotAuthenticated),
                  @"BAD_REQUEST": @(CKErrorInvalidArguments),
                  @"CONFLICT": @(CKErrorServerRecordChanged),
                  @"INTERNAL_ERROR": @(CKErrorInternalError),
                  @"NOT_FOUND": @(CKErrorUnknownItem),
                  @"QUOTA_EXCEEDED": @(CKErrorQuotaExceeded),
                  @"THROTTLED": @(CKErrorRequestRateLimited),
                  @"TRY_AGAIN_LATER": @(CKErrorServiceUnavailable),
                  @"VALIDATING_REFERENCE_ERROR": @(CKErrorInvalidArguments),
                  @"ZONE_NOT_FOUND": @(CKErrorZoneNotFound)};
    }
    NSNumber *found = codes[server.uppercaseString];
    return found ? (CKErrorCode)found.integerValue : CKErrorInternalError;
}

NSError *RevenantCKError(CKErrorCode code, NSString *message, NSDictionary *extra)
{
    NSMutableDictionary *info = [NSMutableDictionary dictionary];
    if (message.length) {
        info[NSLocalizedDescriptionKey] = message;
    }
    if (extra.count) {
        [info addEntriesFromDictionary:extra];
    }
    return [NSError errorWithDomain:CKErrorDomain code:code userInfo:info];
}

NSError *RevenantCKErrorFromPayload(NSDictionary *payload, NSDictionary *extra)
{
    if (![payload isKindOfClass:[NSDictionary class]]) {
        return RevenantCKError(CKErrorInternalError, nil, extra);
    }
    NSString *server = payload[@"serverErrorCode"];
    NSString *message = [payload[@"reason"] isKindOfClass:[NSString class]] ? payload[@"reason"] : nil;
    if (!message && [payload[@"errorMessage"] isKindOfClass:[NSString class]]) {
        message = payload[@"errorMessage"];
    }
    CKErrorCode code = [server isKindOfClass:[NSString class]] ? RevenantCKCodeForServerError(server)
                                                             : CKErrorInternalError;
    NSNumber *numeric = payload[@"code"];
    if ([numeric isKindOfClass:[NSNumber class]] && numeric.integerValue > 0 &&
        numeric.integerValue <= CKErrorAccountTemporarilyUnavailable) {
        code = (CKErrorCode)numeric.integerValue;
    }
    NSMutableDictionary *merged = extra ? [extra mutableCopy] : [NSMutableDictionary dictionary];
    id retry = payload[@"retryAfter"];
    if ([retry isKindOfClass:[NSString class]]) {
        merged[CKErrorRetryAfterKey] = @([(NSString *)retry doubleValue]);
    } else if ([retry isKindOfClass:[NSNumber class]]) {
        merged[CKErrorRetryAfterKey] = retry;
    }
    NSDictionary *partial = payload[@"partialErrors"];
    if ([partial isKindOfClass:[NSDictionary class]] && partial.count) {
        merged[CKPartialErrorsByItemIDKey] = partial;
        if (code == CKErrorInternalError) {
            code = CKErrorPartialFailure;
        }
    }
    for (NSString *key in @[@"serverRecord", @"clientRecord", @"ancestorRecord"]) {
        NSDictionary *record = payload[key];
        if ([record isKindOfClass:[NSDictionary class]]) {
            NSString *outgoing = [key isEqualToString:@"serverRecord"] ? CKRecordChangedErrorServerRecordKey
                             : [key isEqualToString:@"clientRecord"] ? CKRecordChangedErrorClientRecordKey
                             : CKRecordChangedErrorAncestorRecordKey;
            merged[outgoing] = RevenantCKRecordFromResult(record, nil);
        }
    }
    NSString *reset = payload[@"userDidResetEncryptedData"];
    if ([reset isKindOfClass:[NSString class]]) {
        merged[CKErrorUserDidResetEncryptedDataKey] = @([(NSString *)reset boolValue]);
    }
    if ([payload[RevenantCKRedirectURLKey] isKindOfClass:[NSString class]]) {
        merged[RevenantCKRedirectURLKey] = payload[RevenantCKRedirectURLKey];
    }
    return RevenantCKError(code, message, merged);
}

NSError *RevenantCKNotAuthenticated(void)
{
    return RevenantCKError(CKErrorNotAuthenticated, @"Not authenticated", nil);
}

NSError *RevenantCKBadContainer(NSString *containerIdentifier)
{
    return RevenantCKError(CKErrorBadContainer,
                         containerIdentifier.length ? @"Un-provisioned or unauthorized container" : @"No container",
                         nil);
}

NSError *RevenantCKTransportError(NSError *underlying)
{
    BOOL refused = [underlying.domain isEqualToString:NSURLErrorDomain] ||
                   [underlying.domain isEqualToString:NSPOSIXErrorDomain] ||
                   [underlying.domain isEqualToString:NSOSStatusErrorDomain] ||
                   [underlying.domain isEqualToString:@"kCFErrorDomainCFString"];
    NSMutableDictionary *info = [NSMutableDictionary dictionary];
    info[NSUnderlyingErrorKey] = underlying;
    if (underlying.localizedDescription.length) {
        info[NSLocalizedDescriptionKey] = underlying.localizedDescription;
    }
    return [NSError errorWithDomain:CKErrorDomain
                               code:refused ? CKErrorNetworkFailure : CKErrorNetworkUnavailable
                           userInfo:info];
}

