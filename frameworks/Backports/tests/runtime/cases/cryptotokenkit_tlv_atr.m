#import "../app/revenant_check.h"
#import "../../CryptoTokenKit/tlv_atr_lines.h"
#import "cryptotokenkit_expected.h"

REVENANT_CASE(cryptotokenkit_tlv_atr)
{
    NSMutableArray<NSString *> *lines = [NSMutableArray array];
    revenant_tlv_run(lines);
    revenant_expect_integer(@"the TLV and ATR corpus answers with the number of lines macOS gives", lines.count, revenant_tlv_expected_count);
    NSUInteger differing = 0;
    NSString *first = nil;
    for (NSUInteger index = 0; index < lines.count && index < revenant_tlv_expected_count; index++) {
        NSString *expected = [NSString stringWithUTF8String:revenant_tlv_expected[index]];
        if ([lines[index] isEqualToString:expected])
            continue;
        differing++;
        if (!first)
            first = [NSString stringWithFormat:@"line %lu: found %@, macOS %@", (unsigned long)index, lines[index], expected];
    }
    revenant_expect_true(@"every TLV and ATR answer equals macOS's", (differing == 0) != (BOOL)negative, first ?: @"");
}
