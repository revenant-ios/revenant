#if defined(REVENANT_HOST_BUILD)
#define TKTLVRecord RevenantTKTLVRecord
#define TKBERTLVRecord RevenantTKBERTLVRecord
#define TKSimpleTLVRecord RevenantTKSimpleTLVRecord
#define TKCompactTLVRecord RevenantTKCompactTLVRecord
#define TKSmartCardATR RevenantTKSmartCardATR
#define TKSmartCardATRInterfaceGroup RevenantTKSmartCardATRInterfaceGroup
#endif
#import <Foundation/Foundation.h>
#import <CryptoTokenKit/CryptoTokenKit.h>
#import <stdarg.h>
#import <string.h>
#import <stdio.h>

static NSString *className(id object)
{
    NSString *name = NSStringFromClass([object class]);
    return [name hasPrefix:@"Revenant"] ? [name substringFromIndex:@"Revenant".length] : name;
}

static NSMutableArray<NSString *> *revenant_tlv_lines;

static void revenant_emit(const char *format, ...)
{
    char buffer[8192];
    va_list arguments;
    va_start(arguments, format);
    vsnprintf(buffer, sizeof buffer, format, arguments);
    va_end(arguments);
    size_t length = strlen(buffer);
    if (length > 0 && buffer[length - 1] == '\n')
        buffer[length - 1] = '\0';
    [revenant_tlv_lines addObject:[NSString stringWithUTF8String:buffer]];
}

#define printf revenant_emit

static NSData *dataFromHex(NSString *hex)
{
    NSMutableData *data = [NSMutableData data];
    for (NSUInteger index = 0; index + 1 < hex.length; index += 2) {
        unsigned int byte = 0;
        [[NSScanner scannerWithString:[hex substringWithRange:NSMakeRange(index, 2)]] scanHexInt:&byte];
        uint8_t value = (uint8_t)byte;
        [data appendBytes:&value length:1];
    }
    return data;
}

static NSString *hexOf(NSData *data)
{
    if (!data)
        return @"nil";
    NSMutableString *text = [NSMutableString string];
    const uint8_t *bytes = data.bytes;
    for (NSUInteger index = 0; index < data.length; index++)
        [text appendFormat:@"%02X", bytes[index]];
    return text;
}

static NSString *describeRecord(TKTLVRecord *record)
{
    if (!record)
        return @"nil";
    return [NSString stringWithFormat:@"%@ tag=%llX value=%@ data=%@", className(record), (unsigned long long)record.tag,
            hexOf(record.value), hexOf(record.data)];
}

static void printSequence(NSString *label, NSArray *records)
{
    if (!records) {
        printf("%s sequence nil\n", label.UTF8String);
        return;
    }
    printf("%s sequence count=%lu\n", label.UTF8String, (unsigned long)records.count);
    for (TKTLVRecord *record in records)
        printf("%s   %s\n", label.UTF8String, describeRecord(record).UTF8String);
}

static void printBER(NSString *hex)
{
    NSData *data = dataFromHex(hex);
    printf("BER %s -> %s\n", hex.UTF8String, describeRecord([TKBERTLVRecord recordFromData:data]).UTF8String);
    printSequence([NSString stringWithFormat:@"BER %@", hex], [TKBERTLVRecord sequenceOfRecordsFromData:data]);
}

static void printSimple(NSString *hex)
{
    NSData *data = dataFromHex(hex);
    printf("SIMPLE %s -> %s\n", hex.UTF8String, describeRecord([TKSimpleTLVRecord recordFromData:data]).UTF8String);
    printSequence([NSString stringWithFormat:@"SIMPLE %@", hex], [TKSimpleTLVRecord sequenceOfRecordsFromData:data]);
}

static void printCompact(NSString *hex)
{
    NSData *data = dataFromHex(hex);
    printf("COMPACT %s -> %s\n", hex.UTF8String, describeRecord([TKCompactTLVRecord recordFromData:data]).UTF8String);
    printSequence([NSString stringWithFormat:@"COMPACT %@", hex], [TKCompactTLVRecord sequenceOfRecordsFromData:data]);
}

static void printATR(NSString *hex)
{
    TKSmartCardATR *atr = [[TKSmartCardATR alloc] initWithBytes:dataFromHex(hex)];
    printf("ATR %s -> %s\n", hex.UTF8String, atr ? "ok" : "nil");
    if (!atr)
        return;
    printf("ATR bytes %s historical %s protocols %s\n", hexOf(atr.bytes).UTF8String, hexOf(atr.historicalBytes).UTF8String,
           [[atr.protocols componentsJoinedByString:@","] UTF8String]);
    for (NSInteger index = 0; index < 4; index++) {
        @try {
            TKSmartCardATRInterfaceGroup *group = [atr interfaceGroupAtIndex:index];
            printf("ATR group %ld %s\n", (long)index, group ? [[NSString stringWithFormat:@"TA=%@ TB=%@ TC=%@ protocol=%@", group.TA, group.TB, group.TC, group.protocol] UTF8String] : "nil");
        } @catch (NSException *exception) {
            printf("ATR group %ld raised %s\n", (long)index, exception.name.UTF8String);
        }
    }
    for (NSInteger protocol = 0; protocol <= 1; protocol++) {
        TKSmartCardATRInterfaceGroup *group = [atr interfaceGroupForProtocol:protocol];
        printf("ATR for protocol %ld %s\n", (long)protocol, group ? [[NSString stringWithFormat:@"TA=%@ TB=%@ TC=%@ protocol=%@", group.TA, group.TB, group.TC, group.protocol] UTF8String] : "nil");
    }
    NSArray *historical = atr.historicalRecords;
    printSequence(@"ATR historical", historical);
}



static void revenant_tlv_run(NSMutableArray<NSString *> *lines)
{
    revenant_tlv_lines = lines;
        @try { [TKTLVRecord recordFromData:dataFromHex(@"5A01AA")]; printf("base record returned\n"); } @catch (NSException *exception) { printf("base record raised %s: %s\n", exception.name.UTF8String, exception.reason.UTF8String); }
        @try { [TKTLVRecord sequenceOfRecordsFromData:dataFromHex(@"5A01AA")]; printf("base sequence returned\n"); } @catch (NSException *exception) { printf("base sequence raised %s: %s\n", exception.name.UTF8String, exception.reason.UTF8String); }
        printf("ber dataForTag 5A=%s 9F7F=%s 7F49=%s 1F=%s\n", hexOf([TKBERTLVRecord dataForTag:0x5A]).UTF8String,
               hexOf([TKBERTLVRecord dataForTag:0x9F7F]).UTF8String, hexOf([TKBERTLVRecord dataForTag:0x7F49]).UTF8String,
               hexOf([TKBERTLVRecord dataForTag:0x1F]).UTF8String);
        printf("ber init %s\n", describeRecord([[TKBERTLVRecord alloc] initWithTag:0x5A value:dataFromHex(@"AABB")]).UTF8String);
        printf("ber init long %s\n", describeRecord([[TKBERTLVRecord alloc] initWithTag:0x9F7F value:[NSMutableData dataWithLength:200]]).UTF8String);
        TKBERTLVRecord *inner = [[TKBERTLVRecord alloc] initWithTag:0x5A value:dataFromHex(@"01")];
        TKBERTLVRecord *outer = [[TKBERTLVRecord alloc] initWithTag:0x70 records:@[inner, inner]];
        printf("ber constructed %s\n", describeRecord(outer).UTF8String);
        printBER(@"5A01AA");
        printBER(@"5A00");
        printBER(@"9F7F00");
        printBER(@"9F7F8001AA");
        printBER(@"5A8180");
        printBER(@"5A82010001");
        printBER(@"5A83010203");
        printBER(@"5A02AA");
        printBER(@"5A01AA00");
        printBER(@"5A01AA5B01BB");
        printBER(@"7009A1015A01AAFF01");
        printBER(@"7F490102");
        printBER(@"5A8080");
        printBER(@"");
        printBER(@"5A");
        printBER(@"1F");
        printBER(@"9F80");
        printBER(@"FF00");
        printBER(@"5A0100");
        printBER(@"5A820001AA");
        printBER(@"5A8101AA");
        printBER(@"5A8300000001AA");
        printBER(@"5A820100");
        printBER(@"5A82010001AA");
        printBER(@"5B8080A0");
        printBER(@"5A8100");
        printBER(@"5A820000");
        printBER(@"5A8200FF00");
        printBER(@"5A820100FF");
        printBER(@"5A81FF00");
        printBER(@"7F4901AA7F4902BB");
        printBER(@"5A01AAFF");
        printBER(@"5A01AA0000");
        printBER(@"5A01AA000102");
        printBER(@"5A01AA00FF");
        printBER(@"5A01AA5B00");
        printBER(@"5A01AA5B");
        printBER(@"5A0100000000");
        printSimple(@"0102AA");
        printSimple(@"0102AA0100");
        printSimple(@"01FF");
        printSimple(@"0100");
        printSimple(@"FF0101");
        printSimple(@"01FFAABBCC");
        printSimple(@"0102AA0100FF");
        printSimple(@"0105");
        printSimple(@"");
        printCompact(@"A1");
        printCompact(@"A10102");
        printCompact(@"A3AABBCC");
        printCompact(@"0F");
        printCompact(@"A1AA00");
        printCompact(@"0000");
        printCompact(@"A0A0");
        printCompact(@"00A1AA");
        printSimple(@"0000");
        printSimple(@"00");
        printSimple(@"0100");
        printSimple(@"02FFAA");
        printSimple(@"0001AA");
        printSimple(@"0101AA0102BB");
        printATR(@"3B00");
        printATR(@"3A00");
        printATR(@"3B80");
        printATR(@"3B9513810100000000000");
        printATR(@"3B951381010000000000");
        printATR(@"3B70AABBCC");
        printATR(@"3B0180");
        printATR(@"3B0280");
        printATR(@"3B02800A");
        printATR(@"3B02800A0101");
        printATR(@"3B0100AA");
        printATR(@"3B8F8001805A0A0103E1400000000000000000");
        printATR(@"3B8F8001805A0A0103E1400000000000000000E1");
        printATR(@"3B6080");
        printATR(@"3B8F8001805A0A0103E1400000000000000000E0");
        printATR(@"3B6C00FF1F0000");
        printATR(@"3F65250000");
        printATR(@"3B");
        printATR(@"3B0100");
        printATR(@"");
        printATR(@"3B8080");
        printATR(@"3B3F00");
        NSData *sourceBytes = dataFromHex(@"3B0100");
        __block NSUInteger sourceIndex = 0;
        TKSmartCardATR *fromSource = [[TKSmartCardATR alloc] initWithSource:^int{
            return sourceIndex < sourceBytes.length ? ((const uint8_t *)sourceBytes.bytes)[sourceIndex++] : -1;
        }];
        printf("ATR from source %s\n", fromSource ? hexOf(fromSource.bytes).UTF8String : "nil");
}
