#import "../app/revenant_check.h"
#import <UserNotifications/UserNotifications.h>

static void revenant_delivered_flag(NSString *check, BOOL ok, NSString *detail, int negative)
{
    revenant_expect_true(check, ok != (BOOL)negative, detail);
}

static void revenant_delivered_pump(NSTimeInterval seconds, BOOL (^done)(void))
{
    NSDate *deadline = [NSDate dateWithTimeIntervalSinceNow:seconds];
    while (!done() && [deadline timeIntervalSinceNow] > 0)
        [[NSRunLoop currentRunLoop] runMode:NSDefaultRunLoopMode beforeDate:[NSDate dateWithTimeIntervalSinceNow:0.05]];
}

static NSArray *revenant_delivered_identifiers(UNUserNotificationCenter *center)
{
    __block NSArray *found = nil;
    [center getDeliveredNotificationsWithCompletionHandler:^(NSArray *notifications) {
        found = notifications ?: @[];
    }];
    revenant_delivered_pump(2.0, ^BOOL {
        return found != nil;
    });
    NSMutableArray *identifiers = [NSMutableArray array];
    for (UNNotification *notification in found ?: @[])
        [identifiers addObject:notification.request.identifier];
    return identifiers;
}

static void revenant_delivered_add(UNUserNotificationCenter *center, NSString *identifier)
{
    UNMutableNotificationContent *content = [[UNMutableNotificationContent alloc] init];
    content.body = identifier;
    UNNotificationRequest *request = [UNNotificationRequest requestWithIdentifier:identifier content:content trigger:nil];
    __block BOOL done = NO;
    [center addNotificationRequest:request withCompletionHandler:^(NSError *error) {
        done = YES;
    }];
    revenant_delivered_pump(2.0, ^BOOL {
        return done;
    });
}

REVENANT_CASE(user_notifications_delivered)
{
    UNUserNotificationCenter *center = [UNUserNotificationCenter currentNotificationCenter];
    revenant_delivered_add(center, @"revenant-a");
    revenant_delivered_add(center, @"revenant-b");
    NSArray *listed = revenant_delivered_identifiers(center);
    revenant_delivered_flag(@"a notification presented now is listed as delivered",
                            [listed containsObject:@"revenant-a"] && [listed containsObject:@"revenant-b"],
                            [listed componentsJoinedByString:@","], negative);

    [center removeDeliveredNotificationsWithIdentifiers:@[@"revenant-a"]];
    listed = revenant_delivered_identifiers(center);
    revenant_delivered_flag(@"removeDelivered removes only the named notification",
                            ![listed containsObject:@"revenant-a"] && [listed containsObject:@"revenant-b"],
                            [listed componentsJoinedByString:@","], negative);

    revenant_delivered_add(center, @"revenant-b");
    listed = revenant_delivered_identifiers(center);
    NSUInteger listedTwice = 0;
    for (NSString *identifier in listed)
        if ([identifier isEqualToString:@"revenant-b"])
            listedTwice++;
    revenant_delivered_flag(@"a notification delivered again with an identifier it has replaces the listed one",
                            listedTwice == 1, [listed componentsJoinedByString:@","], negative);

    [center removeAllDeliveredNotifications];
    listed = revenant_delivered_identifiers(center);
    revenant_delivered_flag(@"removeAllDelivered leaves nothing delivered", listed.count == 0,
                            [listed componentsJoinedByString:@","], negative);
}
