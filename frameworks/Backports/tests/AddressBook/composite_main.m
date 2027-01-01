#import <Foundation/Foundation.h>
#import <AddressBook/AddressBook.h>

static void show(const char *label, NSString *first, NSString *last)
{
    ABRecordRef record = ABPersonCreate();
    if (first) {
        ABRecordSetValue(record, kABPersonFirstNameProperty, (__bridge CFTypeRef)first, NULL);
    }
    if (last) {
        ABRecordSetValue(record, kABPersonLastNameProperty, (__bridge CFTypeRef)last, NULL);
    }
    CFStringRef delimiter = ABPersonCopyCompositeNameDelimiterForRecord(record);
    printf("%s format %u delimiter [%s]\n", label, (unsigned int)ABPersonGetCompositeNameFormatForRecord(record),
        delimiter ? [(__bridge NSString *)delimiter UTF8String] : "NULL");
    if (delimiter) {
        CFRelease(delimiter);
    }
    CFRelease(record);
}

int main(void)
{
    @autoreleasepool {
        printf("alternate birthday property %d\n", (int)kABPersonAlternateBirthdayProperty);
        printf("keys %s %s %s %s %s %s\n",
            [(__bridge NSString *)kABPersonAlternateBirthdayCalendarIdentifierKey UTF8String],
            [(__bridge NSString *)kABPersonAlternateBirthdayEraKey UTF8String],
            [(__bridge NSString *)kABPersonAlternateBirthdayYearKey UTF8String],
            [(__bridge NSString *)kABPersonAlternateBirthdayMonthKey UTF8String],
            [(__bridge NSString *)kABPersonAlternateBirthdayIsLeapMonthKey UTF8String],
            [(__bridge NSString *)kABPersonAlternateBirthdayDayKey UTF8String]);
        show("empty", nil, nil);
        show("latin", @"Ada", @"Lovelace");
        show("first only latin", @"Ada", nil);
        show("last only latin", nil, @"Lovelace");
        show("chinese", @"小明", @"王");
        show("korean", @"철수", @"김");
        show("kana", @"たろう", @"やまだ");
        show("cyrillic", @"Иван", @"Петров");
        show("mixed first cjk", @"太郎", @"Smith");
        show("mixed last cjk", @"Ada", @"山田");
        show("hangul first latin last", @"철수", @"Kim");
        show("hiragana first katakana last", @"たろう", @"ヤマダ");
        show("cjk punctuation first", @"・", @"山田");
        show("last cjk only", nil, @"山田");
        show("first cjk only", @"太郎", nil);
    }
    return 0;
}
