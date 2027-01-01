#import <AddressBook/AddressBook.h>
#import <Foundation/Foundation.h>

const ABPropertyID kABPersonAlternateBirthdayProperty = 49;
const CFStringRef kABPersonAlternateBirthdayCalendarIdentifierKey = CFSTR("calendarIdentifier");
const CFStringRef kABPersonAlternateBirthdayEraKey = CFSTR("era");
const CFStringRef kABPersonAlternateBirthdayYearKey = CFSTR("year");
const CFStringRef kABPersonAlternateBirthdayMonthKey = CFSTR("month");
const CFStringRef kABPersonAlternateBirthdayIsLeapMonthKey = CFSTR("isLeapMonth");
const CFStringRef kABPersonAlternateBirthdayDayKey = CFSTR("day");

static BOOL revenant_ab_cjk_character(unichar character)
{
    return (character >= 0x1100 && character <= 0x11FF)
        || (character >= 0x3040 && character <= 0x30FF)
        || (character >= 0x3130 && character <= 0x318F)
        || (character >= 0x3400 && character <= 0x4DBF)
        || (character >= 0x4E00 && character <= 0x9FFF)
        || (character >= 0xAC00 && character <= 0xD7AF)
        || (character >= 0xF900 && character <= 0xFAFF);
}

static NSString *revenant_ab_name(ABRecordRef record, ABPropertyID property)
{
    NSString *name = CFBridgingRelease(ABRecordCopyValue(record, property));
    return [name isKindOfClass:[NSString class]] && name.length > 0 ? name : nil;
}

static BOOL revenant_ab_last_name_first(ABRecordRef record)
{
    NSString *first = revenant_ab_name(record, kABPersonFirstNameProperty);
    NSString *last = revenant_ab_name(record, kABPersonLastNameProperty);
    if (first == nil && last == nil) {
        return NO;
    }
    BOOL firstCJK = first == nil || revenant_ab_cjk_character([first characterAtIndex:0]);
    BOOL lastCJK = last == nil || revenant_ab_cjk_character([last characterAtIndex:0]);
    return firstCJK && lastCJK;
}

ABPersonCompositeNameFormat ABPersonGetCompositeNameFormatForRecord(ABRecordRef record)
{
    return revenant_ab_last_name_first(record) ? kABPersonCompositeNameFormatLastNameFirst : kABPersonCompositeNameFormatFirstNameFirst;
}

CFStringRef ABPersonCopyCompositeNameDelimiterForRecord(ABRecordRef record)
{
    return revenant_ab_last_name_first(record) ? CFStringCreateCopy(kCFAllocatorDefault, CFSTR("")) : CFStringCreateCopy(kCFAllocatorDefault, CFSTR(" "));
}
