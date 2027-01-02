# UserNotifications delivered notifications on iOS 6

`getDeliveredNotificationsWithCompletionHandler:`, `removeDeliveredNotificationsWithIdentifiers:` and
`removeAllDeliveredNotifications` are iOS 10 API. iOS 6 offers no way to list or remove the notifications that are in the
notification centre: `UIApplication` has `scheduleLocalNotification:`, `cancelLocalNotification:`,
`cancelAllLocalNotifications`, `scheduledLocalNotifications` and `presentLocalNotificationNow:`, and no selector that names a
presented notification. The selectors of `UIApplication` and `UILocalNotification` were listed on iOS 6.1.3.

So the class keeps its own record, in `frameworks/Backports/src/UserNotifications/UNUserNotificationCenter.m`. The bookkeeping is
in `frameworks/Backports/src/UserNotifications/RevenantNotificationRecords.h`, as functions of the pending list and the date, so
that `frameworks/Backports/tests/UserNotifications/records.m` checks it on the host without `UIApplication`.

## What is recorded

- A request with no trigger, which `addNotificationRequest:` presents at once, is recorded with the date of the call.
- A request with a trigger stays pending until its fire date. When it has left the scheduled list and its fire date has passed, it
  is recorded with that fire date, once: the entry leaves the scheduled record in the same step. A request that left the list
  before its fire date was cancelled, by the application or by the system, and is not recorded.
- A repeating request stays scheduled. Each call that finds a period that has passed records the last fire date that has passed,
  and moves the scheduled entry to the next fire date. One record per identifier is kept.
- A request that is no longer in `scheduledLocalNotifications` and had a fire date ahead, or repeats, was cancelled. Its entry leaves
  the scheduled record, also when the application cancelled it through `UIApplication` and not through the centre.
- A record with an identifier that is already listed replaces that record, as Apple's centre does when a notification with the same
  identifier is delivered again. The list does not grow for a reused identifier.
- A notification that the user opens (a tap, or a launch from a notification) is removed from the list, as Apple removes an opened
  notification from the centre. A notification received while the application is active is not recorded: iOS 6 draws nothing
  for it.

`getDeliveredNotificationsWithCompletionHandler:` first records the fired requests, then returns the list as `UNNotification`
objects in the order they were recorded.

`removeDeliveredNotificationsWithIdentifiers:` and `removeAllDeliveredNotifications` remove the matching records. For a
presented notification whose `UILocalNotification` this launch still holds, they also call `cancelLocalNotification:`.

## Storage

The records are kept in memory and written through to `NSUserDefaults`, under `space.kern0x1b.revenant.UNDeliveredNotifications`
(each record: identifier, archived request, date) and `space.kern0x1b.revenant.UNScheduledNotifications` (the scheduled list: identifier,
archived request, fire date, repeat unit and calendar). The memory copy is loaded from the defaults on first use.

## Against Apple

- The application's list is the record, not the notification centre. A notification that the user dismissed by hand stays in the
  list until the application removes it, because iOS 6 tells the application nothing about the centre. This is the case that the
  application cannot see on iOS 6.
- A scheduled notification is recorded when the application next looks, with its fire date, not the date it was shown.
- Notifications that arrive by push are not recorded.
- Whether `cancelLocalNotification:` removes a presented notification from the centre on iOS 6 is not verified here.

## What is checked

- `frameworks/Backports/tests/UserNotifications/records.m` (in `user_notifications_test.lua`, on the host): a fired request is recorded
  once, with its fire date; a replaced identifier keeps one record; a pending request is not recorded; a repeating request records its
  last passed fire date once per period; a daily repeat; a request cancelled before its fire date is not recorded; an opened request
  is not listed again after a later read; removal by identifier.
- `frameworks/Backports/tests/runtime/cases/user_notifications_delivered.m` runs on the iOS 6.1.3 emulator
  (`backports_runtime/user_notifications_delivered`). It checks that a presented notification is listed, that
  `removeDeliveredNotificationsWithIdentifiers:` removes only the named one, that a notification delivered again with an identifier it
  has is listed once, and that `removeAllDeliveredNotifications` leaves none. Against the previous library the identifier check failed
  with the identifier listed twice.

## What is not checked

- The backport on the real path. On the emulator, a plain `UILocalNotification` scheduled 8 seconds ahead by a `UIApplication`
  from `UIApplicationMain` fired (the application received it and the scheduled list went from one to none). The backport's own
  `UNUserNotificationCenter` was not run there: its sources do not compile as plain application sources, because the library
  compiles them with its own build rules, so the real path through the backport has no run yet.
- Persistence across launches. The runtime case's `NSUserDefaults` writes are not read back on the emulator (see the notes of the
  change), so the written-through copy is not read back there.
- The effect of `cancelLocalNotification:` on a presented notification in the centre.
