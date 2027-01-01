#import "RevenantMCPrivate.h"
#import <string.h>

static BOOL RevenantMCIsLetter(unichar character)
{
    return (character >= 'a' && character <= 'z') || (character >= 'A' && character <= 'Z');
}

BOOL RevenantMCValidServiceType(NSString *serviceType)
{
    if (serviceType == nil) {
        return NO;
    }
    NSData *bytes = [serviceType dataUsingEncoding:NSASCIIStringEncoding];
    if (bytes == nil || bytes.length < 1 || bytes.length > REVENANT_MC_SERVICE_TYPE_LIMIT) {
        return NO;
    }
    const unsigned char *text = bytes.bytes;
    BOOL hasLetter = NO;
    for (NSUInteger index = 0; index < bytes.length; index++) {
        unsigned char character = text[index];
        if (RevenantMCIsLetter(character)) {
            hasLetter = YES;
        } else if (character == '-') {
            if (index == 0 || index == bytes.length - 1 || text[index - 1] == '-') {
                return NO;
            }
        } else if (!(character >= '0' && character <= '9')) {
            return NO;
        }
    }
    return hasLetter;
}

BOOL RevenantMCValidDiscoveryInfo(NSDictionary *info)
{
    if (info == nil) {
        return YES;
    }
    for (NSString *key in info) {
        NSString *value = info[key];
        NSUInteger keyLength = [key lengthOfBytesUsingEncoding:NSUTF8StringEncoding];
        NSUInteger valueLength = [value lengthOfBytesUsingEncoding:NSUTF8StringEncoding];
        if (keyLength + 1 + valueLength > REVENANT_MC_TXT_ENTRY_LIMIT) {
            return NO;
        }
    }
    return YES;
}

NSData *RevenantMCEncodePropertyList(id object)
{
    return [NSPropertyListSerialization dataWithPropertyList:object format:NSPropertyListBinaryFormat_v1_0 options:0 error:NULL];
}

id RevenantMCDecodePropertyList(NSData *data)
{
    if (data.length == 0) {
        return nil;
    }
    return [NSPropertyListSerialization propertyListWithData:data options:NSPropertyListImmutable format:NULL error:NULL];
}

static NSDictionary *revenant_dictionary(NSData *payload)
{
    id object = RevenantMCDecodePropertyList(payload);
    return [object isKindOfClass:[NSDictionary class]] ? object : nil;
}

static BOOL revenant_integer(NSDictionary *fields, NSString *key, long long minimum, long long maximum, BOOL required, long long *value)
{
    id object = fields[key];
    if (object == nil) {
        return !required;
    }
    if (![object isKindOfClass:[NSNumber class]]) {
        return NO;
    }
    const char *type = [object objCType];
    if (type == NULL || type[0] == '\0' || type[0] == 'f' || type[0] == 'd' || strchr("cCsSiIlLqQ", type[0]) == NULL) {
        return NO;
    }
    long long number = [object longLongValue];
    if (number < minimum || number > maximum) {
        return NO;
    }
    *value = number;
    return YES;
}

static BOOL revenant_text(NSDictionary *fields, NSString *key, NSUInteger minimumBytes, NSUInteger maximumBytes, BOOL required, NSString **value)
{
    id object = fields[key];
    if (object == nil) {
        *value = nil;
        return !required;
    }
    if (![object isKindOfClass:[NSString class]]) {
        return NO;
    }
    NSUInteger length = [object lengthOfBytesUsingEncoding:NSUTF8StringEncoding];
    if (length < minimumBytes || length > maximumBytes) {
        return NO;
    }
    *value = object;
    return YES;
}

static BOOL revenant_data(NSDictionary *fields, NSString *key, NSUInteger maximumBytes, BOOL required, NSData **value)
{
    id object = fields[key];
    if (object == nil) {
        *value = nil;
        return !required;
    }
    if (![object isKindOfClass:[NSData class]] || [object length] > maximumBytes) {
        return NO;
    }
    *value = object;
    return YES;
}

NSDictionary *RevenantMCParseHello(NSData *payload)
{
    NSDictionary *fields = revenant_dictionary(payload);
    long long version = 0, encryption = 0, port = 0, identity = 0;
    NSString *name = nil, *identifier = nil;
    if (fields == nil
        || !revenant_integer(fields, @"v", REVENANT_MC_PROTOCOL_VERSION, REVENANT_MC_PROTOCOL_VERSION, YES, &version)
        || !revenant_text(fields, @"peer", 1, 63, YES, &name)
        || !revenant_text(fields, @"id", 1, REVENANT_MC_IDENTIFIER_LIMIT, YES, &identifier)
        || !revenant_integer(fields, @"enc", 0, 2, YES, &encryption)
        || !revenant_integer(fields, @"port", 0, 65535, YES, &port)
        || !revenant_integer(fields, @"identity", 0, 1, NO, &identity)) {
        return nil;
    }
    return @{@"v": @(version), @"peer": name, @"id": identifier, @"enc": @(encryption), @"port": @(port), @"identity": @(identity)};
}

NSDictionary *RevenantMCParseInvite(NSData *payload)
{
    NSDictionary *fields = revenant_dictionary(payload);
    long long mesh = 0;
    NSData *context = nil;
    NSString *secret = nil;
    if (fields == nil
        || !revenant_data(fields, @"context", REVENANT_MC_CONTEXT_LIMIT, NO, &context)
        || !revenant_integer(fields, @"mesh", 0, 1, NO, &mesh)
        || !revenant_text(fields, @"secret", 1, REVENANT_MC_SECRET_LIMIT, NO, &secret)) {
        return nil;
    }
    return @{@"context": context ?: [NSData data], @"mesh": @(mesh), @"secret": secret ?: @""};
}

NSDictionary *RevenantMCParseAccept(NSData *payload)
{
    NSDictionary *fields = revenant_dictionary(payload);
    long long secure = 0, encryption = 0, port = 0;
    if (fields == nil
        || !revenant_integer(fields, @"secure", 0, 1, YES, &secure)
        || !revenant_integer(fields, @"enc", 0, 2, YES, &encryption)
        || !revenant_integer(fields, @"port", 0, 65535, YES, &port)) {
        return nil;
    }
    return @{@"secure": @(secure), @"enc": @(encryption), @"port": @(port)};
}

NSDictionary *RevenantMCParseStreamOpen(NSData *payload)
{
    NSDictionary *fields = revenant_dictionary(payload);
    long long identifier = 0;
    NSString *name = nil;
    if (fields == nil
        || !revenant_integer(fields, @"id", 0, UINT32_MAX, YES, &identifier)
        || !revenant_text(fields, @"name", 0, REVENANT_MC_NAME_LIMIT, NO, &name)) {
        return nil;
    }
    return @{@"id": @(identifier), @"name": name ?: @""};
}

NSDictionary *RevenantMCParseResourceBegin(NSData *payload)
{
    NSDictionary *fields = revenant_dictionary(payload);
    long long identifier = 0, size = 0;
    NSString *name = nil;
    if (fields == nil
        || !revenant_integer(fields, @"id", 0, UINT32_MAX, YES, &identifier)
        || !revenant_text(fields, @"name", 1, REVENANT_MC_NAME_LIMIT, YES, &name)
        || !revenant_integer(fields, @"size", 0, REVENANT_MC_RESOURCE_SIZE_LIMIT, YES, &size)) {
        return nil;
    }
    return @{@"id": @(identifier), @"name": name, @"size": @(size)};
}

NSDictionary *RevenantMCParseResourceEnd(NSData *payload)
{
    NSDictionary *fields = revenant_dictionary(payload);
    long long identifier = 0, cancelled = 0, failed = 0;
    if (fields == nil
        || !revenant_integer(fields, @"id", 0, UINT32_MAX, YES, &identifier)
        || !revenant_integer(fields, @"cancelled", 0, 1, NO, &cancelled)
        || !revenant_integer(fields, @"failed", 0, 1, NO, &failed)) {
        return nil;
    }
    return @{@"id": @(identifier), @"cancelled": @(cancelled), @"failed": @(failed)};
}

NSDictionary *RevenantMCParseIdentifier(NSData *payload)
{
    NSDictionary *fields = revenant_dictionary(payload);
    long long identifier = 0;
    if (fields == nil || !revenant_integer(fields, @"id", 0, UINT32_MAX, YES, &identifier)) {
        return nil;
    }
    return @{@"id": @(identifier)};
}

NSArray *RevenantMCParseIntroduction(NSData *payload)
{
    NSDictionary *fields = revenant_dictionary(payload);
    if (fields == nil || ![fields[@"members"] isKindOfClass:[NSArray class]]) {
        return nil;
    }
    NSArray *members = fields[@"members"];
    if (members.count > REVENANT_MC_MEMBER_LIMIT) {
        return nil;
    }
    NSMutableArray *parsed = [NSMutableArray arrayWithCapacity:members.count];
    for (id member in members) {
        if (![member isKindOfClass:[NSDictionary class]]) {
            return nil;
        }
        NSDictionary *entry = member;
        long long port = 0;
        NSString *identifier = nil, *name = nil, *host = nil, *secret = nil;
        if (!revenant_text(entry, @"id", 1, REVENANT_MC_IDENTIFIER_LIMIT, YES, &identifier)
            || !revenant_text(entry, @"name", 1, 63, YES, &name)
            || !revenant_text(entry, @"host", 0, REVENANT_MC_HOST_LIMIT, YES, &host)
            || !revenant_integer(entry, @"port", 0, 65535, YES, &port)
            || !revenant_text(entry, @"secret", REVENANT_MC_SECRET_BYTES * 2, REVENANT_MC_SECRET_LIMIT, YES, &secret)) {
            return nil;
        }
        [parsed addObject:@{@"id": identifier, @"name": name, @"host": host, @"port": @(port), @"secret": secret}];
    }
    return parsed;
}

BOOL RevenantMCSplitIdentified(NSData *payload, uint32_t *identifier, NSData **body)
{
    if (payload.length < 4) {
        return NO;
    }
    const uint8_t *bytes = payload.bytes;
    *identifier = ((uint32_t)bytes[0] << 24) | ((uint32_t)bytes[1] << 16) | ((uint32_t)bytes[2] << 8) | (uint32_t)bytes[3];
    if (body) {
        *body = [payload subdataWithRange:NSMakeRange(4, payload.length - 4)];
    }
    return YES;
}

NSString *RevenantMCRandomSecret(void)
{
    uint8_t bytes[REVENANT_MC_SECRET_BYTES];
    if (SecRandomCopyBytes(kSecRandomDefault, sizeof bytes, bytes) != errSecSuccess) {
        return nil;
    }
    NSMutableString *text = [NSMutableString stringWithCapacity:sizeof bytes * 2];
    for (NSUInteger index = 0; index < sizeof bytes; index++) {
        [text appendFormat:@"%02x", bytes[index]];
    }
    return text;
}

BOOL RevenantMCSecretsMatch(NSString *expected, NSString *presented)
{
    NSData *left = [expected dataUsingEncoding:NSUTF8StringEncoding];
    NSData *right = [presented dataUsingEncoding:NSUTF8StringEncoding];
    if (left.length == 0 || left.length != right.length) {
        return NO;
    }
    const uint8_t *a = left.bytes;
    const uint8_t *b = right.bytes;
    uint8_t difference = 0;
    for (NSUInteger index = 0; index < left.length; index++) {
        difference |= a[index] ^ b[index];
    }
    return difference == 0;
}

NSString *RevenantMCRandomInstanceName(void)
{
    static const char alphabet[] = "abcdefghijklmnopqrstuvwxyz0123456789";
    char name[13];
    for (NSUInteger index = 0; index < sizeof name; index++) {
        name[index] = alphabet[arc4random_uniform(sizeof alphabet - 1)];
    }
    return [[NSString alloc] initWithBytes:name length:sizeof name encoding:NSASCIIStringEncoding];
}
