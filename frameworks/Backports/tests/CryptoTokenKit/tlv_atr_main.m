#import "tlv_atr_lines.h"

int main(void)
{
    @autoreleasepool {
        NSMutableArray<NSString *> *lines = [NSMutableArray array];
        revenant_tlv_run(lines);
        for (NSString *line in lines)
            puts(line.UTF8String);
    }
    return 0;
}
