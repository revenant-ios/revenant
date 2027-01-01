#if defined(REVENANT_HOST_BUILD)
#define PHAdjustmentData RevenantPHAdjustmentData
#endif

#import <Foundation/Foundation.h>
#import <Photos/PHAdjustmentData.h>

static void report_raise(NSString *label, void (^body)(void))
{
    @try {
        body();
        printf("%s: no exception\n", label.UTF8String);
    } @catch (NSException *exception) {
        printf("%s: raised %s\n", label.UTF8String, exception.name.UTF8String);
    }
}

int main(void)
{
    @autoreleasepool {
        NSMutableString *identifier = [NSMutableString stringWithString:@"com.example.filter"];
        NSMutableString *version = [NSMutableString stringWithString:@"1.0"];
        NSMutableData *payload = [NSMutableData dataWithBytes:"abc" length:3];
        PHAdjustmentData *adjustment = [[PHAdjustmentData alloc] initWithFormatIdentifier:identifier formatVersion:version data:payload];
        printf("identifier: %s\n", adjustment.formatIdentifier.UTF8String);
        printf("version: %s\n", adjustment.formatVersion.UTF8String);
        printf("data length: %lu\n", (unsigned long)adjustment.data.length);
        printf("data is the object passed: %d\n", adjustment.data == payload);
        printf("identifier is copied: %d\n", adjustment.formatIdentifier != identifier);
        [identifier appendString:@".changed"];
        [version appendString:@".changed"];
        [payload appendBytes:"def" length:3];
        printf("identifier after the source changed: %s\n", adjustment.formatIdentifier.UTF8String);
        printf("version after the source changed: %s\n", adjustment.formatVersion.UTF8String);
        printf("data length after the source changed: %lu\n", (unsigned long)adjustment.data.length);
        printf("is an NSObject: %d\n", [adjustment isKindOfClass:[NSObject class]]);
        printf("responds to a data setter: %d\n", [adjustment respondsToSelector:@selector(setData:)]);
        printf("responds to copyWithZone: %d\n", [adjustment respondsToSelector:@selector(copyWithZone:)]);
        printf("responds to isEqual: %d\n", [adjustment respondsToSelector:@selector(isEqual:)]);

        report_raise(@"nil identifier", ^{
            PHAdjustmentData *value = [[PHAdjustmentData alloc] initWithFormatIdentifier:nil formatVersion:@"1" data:[NSData data]];
            printf("nil identifier result: %s\n", value ? "object" : "nil");
        });
        report_raise(@"nil version", ^{
            PHAdjustmentData *value = [[PHAdjustmentData alloc] initWithFormatIdentifier:@"id" formatVersion:nil data:[NSData data]];
            printf("nil version result: %s\n", value ? "object" : "nil");
        });
        report_raise(@"nil data", ^{
            PHAdjustmentData *value = [[PHAdjustmentData alloc] initWithFormatIdentifier:@"id" formatVersion:@"1" data:nil];
            printf("nil data result: %s\n", value ? "object" : "nil");
        });
        report_raise(@"plain init", ^{
            PHAdjustmentData *value = [[PHAdjustmentData alloc] init];
            printf("plain init result: %s\n", value ? "object" : "nil");
            printf("plain init identifier: %s\n", value.formatIdentifier ? "set" : "nil");
            printf("plain init data: %s\n", value.data ? "set" : "nil");
        });
    }
    return 0;
}
