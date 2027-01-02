#import <Foundation/Foundation.h>
#import "../../src/UserNotifications/RevenantNotificationRecords.h"

static int failures;

static void expect(BOOL ok, const char *text)
{
    if (!ok) {
        printf("FAIL %s\n", text);
        failures++;
    }
}

static NSDictionary *scheduled(NSString *identifier, NSDate *fire, NSCalendarUnit unit)
{
    NSData *request = [identifier dataUsingEncoding:NSUTF8StringEncoding];
    NSMutableDictionary *entry = [NSMutableDictionary dictionaryWithDictionary:@{@"identifier": identifier, @"request": request,
                                                                                 @"fire": fire, @"unit": @(unit)}];
    if (unit) {
        NSCalendar *calendar = [[NSCalendar alloc] initWithCalendarIdentifier:NSGregorianCalendar];
        calendar.timeZone = [NSTimeZone timeZoneForSecondsFromGMT:0];
        entry[@"calendar"] = [NSKeyedArchiver archivedDataWithRootObject:calendar];
    }
    return entry;
}

static NSDate *at(NSTimeInterval seconds)
{
    return [NSDate dateWithTimeIntervalSince1970:1000000 + seconds];
}

static NSArray *identifiers(NSArray *records)
{
    NSMutableArray *found = [NSMutableArray array];
    for (NSDictionary *record in records)
        [found addObject:record[@"identifier"]];
    return found;
}

int main(void)
{
    @autoreleasepool {
        NSArray *remaining = nil;
        NSArray *fired = RevenantFiredRecords(@[scheduled(@"once", at(10), 0)], [NSSet set], at(20), &remaining);
        expect(fired.count == 1 && [fired.firstObject[@"date"] isEqualToDate:at(10)], "a fired notification is recorded with its fire date");
        expect(remaining.count == 0, "a fired notification leaves the scheduled list");
        NSArray *second = RevenantFiredRecords(remaining, [NSSet set], at(30), &remaining);
        expect(second.count == 0, "a second read records nothing again");

        NSArray *delivered = RevenantRecordDelivered(@[], fired.firstObject);
        delivered = RevenantRecordDelivered(delivered, @{@"identifier": @"reused", @"request": [NSData data], @"date": at(40)});
        delivered = RevenantRecordDelivered(delivered, @{@"identifier": @"reused", @"request": [NSData data], @"date": at(50)});
        expect(delivered.count == 2, "delivering an identifier again replaces its record");
        expect([delivered.lastObject[@"date"] isEqualToDate:at(50)], "the replacing record carries the new date");

        NSArray *pending = @[scheduled(@"waiting", at(10), 0)];
        NSArray *stillPending = RevenantFiredRecords(pending, [NSSet setWithObject:@"waiting"], at(60), &remaining);
        expect(stillPending.count == 0 && remaining.count == 1, "a notification still pending is not recorded as fired");

        NSArray *repeating = @[scheduled(@"minute", at(100), NSMinuteCalendarUnit)];
        NSArray *rounds = RevenantFiredRecords(repeating, [NSSet setWithObject:@"minute"], at(250), &remaining);
        expect(rounds.count == 1 && [rounds.firstObject[@"date"] isEqualToDate:at(220)],
               "a repeating notification is recorded with its last fire date that has passed");
        expect([remaining.firstObject[@"fire"] isEqualToDate:at(280)], "a repeating notification keeps its next fire date");
        NSArray *none = RevenantFiredRecords(remaining, [NSSet setWithObject:@"minute"], at(270), &remaining);
        expect(none.count == 0, "a repeating notification is not recorded twice within one period");
        NSArray *later = RevenantFiredRecords(remaining, [NSSet setWithObject:@"minute"], at(400), &remaining);
        expect(later.count == 1 && [later.firstObject[@"date"] isEqualToDate:at(400)], "the next period is recorded once it has passed");

        NSArray *daily = @[scheduled(@"daily", at(0), NSDayCalendarUnit)];
        NSArray *days = RevenantFiredRecords(daily, [NSSet setWithObject:@"daily"], at(3 * 86400 + 5), &remaining);
        expect(days.count == 1 && [days.firstObject[@"date"] isEqualToDate:at(3 * 86400)], "a daily repeat is recorded at its last day");

        NSArray *cancelled = RevenantFiredRecords(@[scheduled(@"cancelled", at(500), 0)], [NSSet set], at(100), &remaining);
        expect(cancelled.count == 0 && remaining.count == 0, "a notification cancelled before its fire date leaves the scheduled list");
        NSArray *stopped = RevenantFiredRecords(@[scheduled(@"stopped", at(100), NSMinuteCalendarUnit)], [NSSet set], at(250), &remaining);
        expect(stopped.count == 0 && remaining.count == 0, "a repeating notification that was cancelled is not recorded any more");

        NSArray *tapped = RevenantFiredRecords(@[scheduled(@"opened", at(10), 0)], [NSSet set], at(20), &remaining);
        NSArray *list = RevenantRecordDelivered(@[], tapped.firstObject);
        list = RevenantRemoveDelivered(list, [NSSet setWithObject:@"opened"]);
        NSArray *afterTap = RevenantFiredRecords(remaining, [NSSet set], at(30), &remaining);
        for (NSDictionary *record in afterTap)
            list = RevenantRecordDelivered(list, record);
        expect(list.count == 0 && afterTap.count == 0, "an opened notification is not listed again by a later read");

        NSArray *kept = RevenantRemoveDelivered(@[@{@"identifier": @"a", @"request": [NSData data], @"date": at(1)},
                                                   @{@"identifier": @"b", @"request": [NSData data], @"date": at(2)}],
                                                [NSSet setWithObject:@"a"]);
        expect([identifiers(kept) isEqualToArray:@[@"b"]], "removing by identifier keeps the others");
        expect(RevenantRemoveDelivered(kept, nil).count == 0, "removing every record leaves none");

        printf(failures ? "records failed %d\n" : "records ok\n", failures);
    }
    return failures ? 1 : 0;
}
