# UserNotifications delivered notifications on iOS 6

`getDeliveredNotificationsWithCompletionHandler:`, `removeDeliveredNotificationsWithIdentifiers:` and
`removeAllDeliveredNotifications` are iOS 10 API. iOS 6 offers no way to list or remove the notifications that are in the
notification centre: `UIApplication` has `scheduleLocalNotification:`, `cancelLocalNotification:`,
`cancelAllLocalNotifications`, `scheduledLocalNotifications` and `presentLocalNotificationNow:`, and no selector that names a
presented notification. The selectors of `UIApplication` and `UILocalNotification` were listed on iOS 6.1.3.

So the class keeps its own record, in `frameworks/Backports/src/UserNotifications/UNUserNotificationCenter.m`
(`revenant_record_fired`, `revenant_record_delivered`, `revenant_remove_delivered`).

## What is recorded

- A request with no trigger, which `addNotificationRequest:` presents at once, is recorded with the date of the call.
- A request with a trigger is kept as pending with its fire date. Every call that changes the pending list first looks for
  the pending requests that have left the list. One whose fire date has passed is recorded with that fire date. One that
  left the list with a fire date still ahead was cancelled, by the application or by the system, and is not recorded.
- A notification that opens the application or is received while the application is active is not recorded. iOS 6 draws
  nothing for a notification received in front, and a tapped one is not kept as delivered here.

`getDeliveredNotificationsWithCompletionHandler:` first looks for fired requests, then returns the record as
`UNNotification` objects in the order they were recorded.

`removeDeliveredNotificationsWithIdentifiers:` and `removeAllDeliveredNotifications` remove the matching records. For a
presented notification whose `UILocalNotification` this launch still holds, they also call `cancelLocalNotification:`.

## Storage

The record is kept in memory and written through to `NSUserDefaults`, under `space.kern0x1b.revenant.UNDeliveredNotifications`
(the records) and `space.kern0x1b.revenant.UNScheduledNotifications` (the pending snapshot). The memory copy is loaded from the
defaults on first use.

## Against Apple

- The application's list is the record, not the notification centre. A notification that the user dismissed stays in the list
  until the application removes it, because iOS 6 tells the application nothing about the centre.
- A scheduled notification is recorded when the application next looks, with its fire date, not the date it was shown. A
  repeating request is never recorded, since it stays pending.
- Notifications that arrive by push are not recorded.
- Whether `cancelLocalNotification:` removes a presented notification from the centre on iOS 6 is not verified here.

## What is checked

- `frameworks/Backports/tests/runtime/cases/user_notifications_delivered.m` runs on the iOS 6.1.3 emulator
  (`backports_runtime/user_notifications_delivered`). It checks that a presented notification is listed, that
  `removeDeliveredNotificationsWithIdentifiers:` removes only the named one, and that `removeAllDeliveredNotifications` leaves
  none. Before the change the first two checks failed: the list was always empty.

## What is not checked

- The scheduled path. The emulator lists no scheduled local notification, even one that a plain `UIApplication`
  `scheduleLocalNotification:` call adds, so the fire detection has no input there. The phone is not used for test
  notifications.
- Persistence across launches. The emulator's `NSUserDefaults` returns nil for every value it is given, strings included, so
  the written-through copy is not read back there.
- The effect of `cancelLocalNotification:` on a presented notification in the centre.
