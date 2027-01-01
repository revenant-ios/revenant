#import "RevenantMCPrivate.h"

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

NSString *RevenantMCRandomInstanceName(void)
{
    static const char alphabet[] = "abcdefghijklmnopqrstuvwxyz0123456789";
    char name[13];
    for (NSUInteger index = 0; index < sizeof name; index++) {
        name[index] = alphabet[arc4random_uniform(sizeof alphabet - 1)];
    }
    return [[NSString alloc] initWithBytes:name length:sizeof name encoding:NSASCIIStringEncoding];
}
