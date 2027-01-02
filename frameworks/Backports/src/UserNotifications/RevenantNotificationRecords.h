#import <Foundation/Foundation.h>
#import <math.h>

static inline NSTimeInterval RevenantFixedRepeatPeriod(NSCalendarUnit unit)
{
    switch (unit) {
        case NSMinuteCalendarUnit: return 60;
        case NSHourCalendarUnit: return 3600;
        case NSDayCalendarUnit: return 86400;
        case NSWeekCalendarUnit: return 604800;
        default: return 0;
    }
}

static inline void RevenantRepeatDates(NSDate *fire, NSCalendarUnit unit, NSCalendar *calendar, NSDate *now, NSDate **last, NSDate **next)
{
    NSTimeInterval period = RevenantFixedRepeatPeriod(unit);
    if (period > 0) {
        double steps = floor([now timeIntervalSinceDate:fire] / period);
        *last = [fire dateByAddingTimeInterval:steps * period];
        *next = [*last dateByAddingTimeInterval:period];
        return;
    }
    NSDateComponents *step = [[NSDateComponents alloc] init];
    if (unit == NSMonthCalendarUnit)
        step.month = 1;
    else
        step.year = 1;
    NSDate *current = fire;
    NSDate *following = [calendar dateByAddingComponents:step toDate:current options:0];
    while ([following compare:now] != NSOrderedDescending) {
        current = following;
        following = [calendar dateByAddingComponents:step toDate:current options:0];
    }
    *last = current;
    *next = following;
}

static inline NSDictionary *RevenantDeliveryRecord(NSDictionary *entry, NSDate *date)
{
    return @{@"identifier": entry[@"identifier"], @"request": entry[@"request"], @"date": date};
}

static inline NSArray *RevenantFiredRecords(NSArray *scheduled, NSSet *pending, NSDate *now, NSArray **remaining)
{
    NSMutableArray *fired = [NSMutableArray array];
    NSMutableArray *kept = [NSMutableArray array];
    for (NSDictionary *entry in scheduled) {
        NSDate *fire = entry[@"fire"];
        NSCalendarUnit unit = [entry[@"unit"] unsignedIntegerValue];
        BOOL isPending = [pending containsObject:entry[@"identifier"]];
        BOOL isAhead = [fire compare:now] == NSOrderedDescending;
        if (!isPending && (unit != 0 || isAhead))
            continue;
        if (isAhead) {
            [kept addObject:entry];
            continue;
        }
        if (unit == 0) {
            if (isPending) {
                [kept addObject:entry];
                continue;
            }
            [fired addObject:RevenantDeliveryRecord(entry, fire)];
            continue;
        }
        NSCalendar *calendar = entry[@"calendar"] ? [NSKeyedUnarchiver unarchiveObjectWithData:entry[@"calendar"]] : nil;
        NSDate *last = nil, *next = nil;
        RevenantRepeatDates(fire, unit, calendar, now, &last, &next);
        [fired addObject:RevenantDeliveryRecord(entry, last)];
        NSMutableDictionary *advanced = [entry mutableCopy];
        advanced[@"fire"] = next;
        [kept addObject:advanced];
    }
    if (remaining)
        *remaining = kept;
    return fired;
}

static inline NSArray *RevenantRecordDelivered(NSArray *delivered, NSDictionary *record)
{
    NSMutableArray *kept = [NSMutableArray array];
    for (NSDictionary *existing in delivered)
        if (![existing[@"identifier"] isEqualToString:record[@"identifier"]])
            [kept addObject:existing];
    [kept addObject:record];
    return kept;
}

static inline NSArray *RevenantRemoveDelivered(NSArray *delivered, NSSet *identifiers)
{
    if (!identifiers)
        return @[];
    NSMutableArray *kept = [NSMutableArray array];
    for (NSDictionary *existing in delivered)
        if (![identifiers containsObject:existing[@"identifier"]])
            [kept addObject:existing];
    return kept;
}
