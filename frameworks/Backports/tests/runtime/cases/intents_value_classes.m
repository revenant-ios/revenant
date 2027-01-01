#import "../app/revenant_check.h"
#import "stdout_capture.h"
#import "intents_value_expected.h"
#import <Intents/Intents.h>

static NSMutableArray<NSString *> *revenant_intents_lines;

static void revenant_intents_run(void)
{
    INRideDriver *driver = [[INRideDriver alloc] initWithPhoneNumber:@"+15550100" nameComponents:nil displayName:nil image:nil rating:@"4.9"];
    [revenant_intents_lines addObject:[NSString stringWithFormat:@"driver phone [%@] rating [%@] handleValue [%@] handleType %ld",
        driver.phoneNumber, driver.rating, driver.personHandle.value, (long)driver.personHandle.type]];
    INRideDriver *named = [[INRideDriver alloc] initWithPhoneNumber:@"+15550100" nameComponents:nil displayName:@"Sam" image:nil rating:nil];
    [revenant_intents_lines addObject:[NSString stringWithFormat:@"driver2 displayName [%@] rating [%@] nameComponents [%@]",
        named.displayName, named.rating ?: @"nil", named.nameComponents ? @"set" : @"nil"]];
    [revenant_intents_lines addObject:[NSString stringWithFormat:@"driver copy equal %d", [[driver copy] isEqual:driver]]];
    INRideDriver *driverBack = [NSKeyedUnarchiver unarchiveObjectWithData:[NSKeyedArchiver archivedDataWithRootObject:driver]];
    [revenant_intents_lines addObject:[NSString stringWithFormat:@"driver archive equal %d rating [%@]", [driverBack isEqual:driver], driverBack.rating]];

    INDateComponentsRange *empty = [[INDateComponentsRange alloc] initWithStartDateComponents:nil endDateComponents:nil];
    [revenant_intents_lines addObject:[NSString stringWithFormat:@"range start %@ end %@ rule %@",
        empty.startDateComponents ? @"set" : @"nil", empty.endDateComponents ? @"set" : @"nil", empty.recurrenceRule ? @"set" : @"nil"]];
    NSDateComponents *components = [[NSDateComponents alloc] init];
    components.year = 2027;
    components.month = 1;
    components.day = 2;
    NSDate *sent = [NSDate dateWithTimeIntervalSince1970:1000];
    INMessage *message = [[INMessage alloc] initWithIdentifier:@"m1" conversationIdentifier:@"c1" content:@"hello" dateSent:sent
                                                        sender:nil recipients:nil groupName:nil serviceName:@"svc"
                                                   messageType:INMessageTypeText referencedMessage:nil sticker:nil reaction:nil];
    [revenant_intents_lines addObject:[NSString stringWithFormat:@"message identifier [%@] content [%@] type %ld service [%@] conversation [%@]",
        message.identifier, message.content, (long)message.messageType, message.serviceName, message.conversationIdentifier]];
    [revenant_intents_lines addObject:[NSString stringWithFormat:@"message sender %@ recipients %@ group %@ sticker %@ reaction %@",
        message.sender ?: @"nil", message.recipients ?: @"nil", message.groupName ?: @"nil", message.sticker ?: @"nil", message.reaction ?: @"nil"]];
    [revenant_intents_lines addObject:[NSString stringWithFormat:@"message copy equal %d", [[message copy] isEqual:message]]];
    INMessage *messageBack = [NSKeyedUnarchiver unarchiveObjectWithData:[NSKeyedArchiver archivedDataWithRootObject:message]];
    [revenant_intents_lines addObject:[NSString stringWithFormat:@"message archive equal %d content [%@]", [messageBack isEqual:message], messageBack.content]];
    INMessage *brief = [[INMessage alloc] initWithIdentifier:@"m2" content:@"short" dateSent:sent sender:nil recipients:nil];
    [revenant_intents_lines addObject:[NSString stringWithFormat:@"message short content [%@] type %ld service [%@] equal %d",
        brief.content, (long)brief.messageType, brief.serviceName ?: @"nil", [brief isEqual:message]]];

    INDateComponentsRange *range = [[INDateComponentsRange alloc] initWithStartDateComponents:components endDateComponents:nil];
    [revenant_intents_lines addObject:[NSString stringWithFormat:@"range2 start year %ld copy equal %d",
        (long)range.startDateComponents.year, [[range copy] isEqual:range]]];
    INDateComponentsRange *rangeBack = [NSKeyedUnarchiver unarchiveObjectWithData:[NSKeyedArchiver archivedDataWithRootObject:range]];
    [revenant_intents_lines addObject:[NSString stringWithFormat:@"range archive equal %d", [rangeBack isEqual:range]]];
}

static void revenant_intents_collect(void)
{
    revenant_intents_lines = [NSMutableArray array];
    revenant_intents_run();
}

REVENANT_CASE(intents_value_classes)
{
    revenant_intents_collect();
    NSString *first = nil;
    NSUInteger differing = revenant_compare_lines(revenant_intents_lines, revenant_intents_value_expected,
                                                   revenant_intents_value_expected_count, &first);
    revenant_expect_true(@"INRideDriver and INDateComponentsRange are allocated, answer their initializers and properties, and copy and archive as the iOS simulator's Intents framework does",
                         (differing == 0) != (BOOL)negative, first ?: @"");
}
