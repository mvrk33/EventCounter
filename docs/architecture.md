# How the app works

For anyone changing the code. The details are in comments next to the code; this page says where to look and which rules to keep.

## The main idea

The phone holds the data, and the cloud holds a copy. Every change is saved in [Hive](https://pub.dev/packages/hive) first and shown right away. Uploading comes after that and may fail or wait without the user noticing. Without an account, nothing is uploaded.

![Animated: a change goes from the screens to the state and the storage on the phone, and comes back to the screens at once. Widgets and reminders follow. With an account, sync uploads it to Firestore, where other phones get it.](diagrams/overview.svg)

The screens read their data from [Riverpod](https://riverpod.dev) providers. Events, habits, folders and care tasks each have one: `events_provider.dart`, `habits_provider.dart`, `folders_provider.dart` and `care_provider.dart`.

| Hive box | What is in it |
| --- | --- |
| `events_box`, `habits_box`, `folders_box`, `care_box` | Events, habits, folders and care tasks |
| `settings_box` | Settings, including the look and the app lock |
| `sync_meta_box` | What sync has to remember, such as deletions that still need uploading |

## Dates

An event or check-in belongs to a calendar day, not to a moment. Always go through [calendar_day.dart](../lib/shared/utils/calendar_day.dart) when you store or read one. Otherwise it can move to another day when the user travels.

`updatedAt` is different: it is a moment, and sync uses it to tell which version is newer.

## Sync

All of it is in [sync_service.dart](../lib/core/sync_service.dart).

```mermaid
flowchart TD
    start([A full sync begins]) --> other{Does the phone hold items<br/>of another account?}
    other -- yes --> ask[Sync nothing until<br/>the user has decided]
    other -- no --> down[Download the changes<br/>and combine them with what is here]
    down -- failed --> later[Upload nothing<br/>and try again later]
    down -- done --> read
    subgraph transaction [One transaction for some items at a time]
        read[Read the cloud copy again] --> compare{Does the phone<br/>add something?}
        compare -- yes --> write[Write the combined version]
        compare -- no --> keep[Leave the cloud as it is]
    end
    write --> done([Nothing is pending any more])
    keep --> done
```

- **Kinds:** events, habits, folders and care tasks go through the same code. What differs between them is in the list `_kinds`.
- **Order:** a full sync downloads first and uploads second. If the download fails, nothing is uploaded, because that could replace newer data. Full syncs run one at a time.
- **Conflicts:** the version changed last wins. Check-ins of a habit and ticks of a care task are combined from both versions. For events, changes of different parts are combined as well, and the later version wins only where both changed the same. For that, the phone keeps the version that its unsent changes started from, see `_withBothEdits`. Without it, for example right after an update or on a phone with 1.6.3 or before, the later version wins as a whole.

  ![Animated: phone A renames an event and phone B ticks an item, both without a connection. A uploads first. B compares, keeps its tick and uploads both. In the end every phone has both changes.](diagrams/two-phones.svg)

- **Too large:** the cloud takes at most 1 MB for an item. A larger one is left out and named by `tooLargeTitle`, the others are uploaded, and the sync counts as failed.
- **Uploads:** every upload reads the cloud copy, compares or merges, and writes in one transaction. So it never replaces something newer, and without a connection it fails instead of being sent late. Uploads and full syncs take turns.
- **Deletions:** a deleted item leaves a marker in the cloud. Without it, another device would upload the item again. An edit made after the deletion wins.
- **Offline:** changes are uploaded by the next full sync once there is a connection. A sync counts as pending from before an item is saved until the server has confirmed it, so closing the app at any point loses nothing.
- **Imports:** items from a backup file keep the time in the file, so a newer edit on another device wins. Importing an item that was deleted brings it back.
- **Changing accounts:** if the phone holds items of another account, nothing is synced until the user decides what happens to them.
- **Signing out:** always through `askAndSignOut`. The user keeps or removes the items on the phone. The key of end-to-end encryption goes too, unless something could be lost with it.
- **Older versions:** other phones of the same account may never be updated. `test/legacy` has the sync of an earlier release, and the random tests let it take part. Its files must stay as they were released.

## Encryption

Cloud data is always stored encrypted with AES-256-GCM, but there are two very different cases:

- **By default**, the key is derived from the user's account ID, which is also part of the storage path. This hides the content from a casual look and nothing more. What protects the data is [firestore.rules](../firestore.rules).
- **With end-to-end encryption**, a random key encrypts the data. The cloud only stores that key locked with the user's passphrase, using PBKDF2 with 600,000 rounds. The passphrase never leaves the phone and cannot be recovered. Item IDs and times of change stay readable.

```mermaid
flowchart LR
    subgraph phone [Only on the phone]
        pass[Passphrase] -- PBKDF2,<br/>600,000 rounds --> lock[Key that locks]
        key[Random data key]
        items[Events, habits,<br/>folders, reminders]
    end
    subgraph cloud [Firestore]
        lockedKey[(Locked data key)]
        encrypted[(Encrypted items)]
    end
    key -- encrypts,<br/>AES-256-GCM --> encrypted
    items --> encrypted
    lock -- locks --> lockedKey
    key -- is stored<br/>only locked --> lockedKey
```

While the key is on a phone, it takes nothing from the cloud that is not encrypted with it, as anyone with the password of the account could have written that. `_isUnprotected` decides. Such an item stays in the cloud and is counted, a phone that has it uploads it again with the key, and otherwise the user is asked. Only a phone that is itself turning encryption on or off still reads the old form, until everything is converted.

Turning encryption off leaves a proof in the cloud that only a device with the key can write. A phone that learns of it keeps its key until it has read what an older version left behind. If the key is gone without that proof, sync pauses and the user decides. Never upload readable data because something is missing.

The constants for the default key must never change, or existing backups could no longer be read.

## Looks

A look changes how the app is drawn, not what it can do. All five share the pages in `lib/features/looks/pages`, and each implements `LookViews` from [look_views.dart](../lib/features/looks/look_views.dart). Colours, fonts and shapes are in its `LookStyle`, from which the theme of the whole app is made, the settings and dialogs included. The members of `LookViews` that have a default are for a look that wants to draw more itself. What the main screen says about the events and habits comes from [insights_provider.dart](../lib/features/events/providers/insights_provider.dart) for all looks. What it lists, in which order and layout, is worked out in [look_board.dart](../lib/features/looks/look_board.dart), see [The main screen](#the-main-screen); the views only draw it.

All looks extend `QuietViews` from [quiet_views.dart](../lib/features/looks/views/quiet_views.dart), whose comment lists what a look can override. The rule for all of them: the event and its number are the largest things on the screen, and little stands above the list. The pictures are painted by [scene_art.dart](../lib/features/looks/views/scene_art.dart), and those of Classic, which stand around the number, by [scene_around.dart](../lib/features/looks/views/scene_around.dart).

The user can choose an accent, a background, true black and stronger text on top of a look. [look_colours.dart](../lib/features/looks/look_colours.dart) keeps these choices, and `styleWith` turns them into a `LookStyle` that can always be read. An accent also decides the colours of events, folders, habits and pictures: [colour_scheme.dart](../lib/features/looks/colour_scheme.dart) maps the stored colours, which never change, so views must draw them through `lookColour` or `shapeColor` and never use `event.color` itself.

To add one, implement `LookViews` in `lib/features/looks/views` and add it to `AppLook` in [look.dart](../lib/features/looks/look.dart). Text needs a contrast of at least 4.5 to 1. To see all pages of a look as pictures, run `flutter test test/look_shots.dart --dart-define=LOOK=classic --dart-define=OUT=<folder>`.

### The app icon

On Android, the icon can follow the look and accent. That is off until the user switches it on, as many home screens delete the shortcut of the app when its icon changes. `iconFor` in [app_icon.dart](../lib/features/looks/app_icon.dart) chooses one; the drawing and colours are in [app_icon_art.dart](../lib/features/looks/app_icon_art.dart), from which `tool/app_icons.dart` writes the files for Android.

Each icon is an alias of `AppActivity` in the manifest, and exactly one is on. `AppIcons.kt` changes it when the user leaves the app: it turns on the new one before it turns off the old one, and a start of the app, a restart of the phone or an update finishes a change that was interrupted. Three rules:

- Never remove or rename an alias that was released. A phone that shows it would lose the icon until Android tells the app about the update.
- `.MainActivity` is the alias of Classic, as home screens of older versions point to it.
- Open the app through `AppActivity`, never through an alias, which may be off. `getLaunchIntentForPackage` does so too, because of the category `INFO` in the manifest.

## The main screen

Events, their next milestones, reminders and the dates from Spendlight are kept apart and only come together here. `lookDataOf` in [look_views.dart](../lib/features/looks/look_views.dart) sorts events and milestones, and `LookData.groups` puts the others between them by date.

```mermaid
flowchart LR
    events[Events] --> card[Large card]
    milestones[Next milestones] --> card
    events --> list[Lists by date:<br/>This week, Later,<br/>Coming up]
    milestones --> list
    reminders[Reminders] --> isDue{Due or late?}
    isDue -- yes --> due[Above the events,<br/>with Done]
    isDue -- no --> seldom{Weekly or<br/>less often?}
    seldom -- yes --> list
    seldom -- no --> page[Only on the page<br/>of all reminders]
    money[Dates from Spendlight] --> list
```

- **Never saved:** a milestone, the next time of a reminder and a date from Spendlight are turned into an `EventModel` only to be drawn. Their IDs contain `#milestone:`, `#care:` or `#money:`, and `openEvent` in `look_home.dart` opens what they stand for. Never pass one on to be saved.
- **Large card:** it is for events and their milestones. A bill must not take their place. Reminders and Spendlight dates are not in widgets or folders as events either.
- **Headings:** "Later" takes the place of "Coming up" when there is something in the next 7 days. Pinned events and days since have groups of their own.
- **Category and order:** with a category chosen, reminders are left out of the lists, and dates from Spendlight count as Finance. In any order but the usual one, only events are listed.

## Folders

A folder holds events. What is in one is not stored in the folder but worked out by [folder_index.dart](../lib/features/folders/folder_index.dart): an event is in the folder the user chose for it, or else in the one that collects its category. `EventModel.folderId` therefore has three meanings: an ID is a choice, `EventModel.noFolder` keeps the event out of every folder, and null follows the category. When the user takes out an event that its category put there, save `noFolder`, or it would be back at once.

```mermaid
flowchart LR
    event([An event]) --> id{folderId?}
    id -- an ID --> exists{Is there such<br/>a folder?}
    exists -- yes --> chosen[In the folder<br/>the user chose]
    exists -- no --> none
    id -- noFolder --> none[In no folder]
    id -- null --> collects{Does a folder collect<br/>its category?}
    collects -- yes --> byCategory[In that folder]
    collects -- no --> none
```

All events stay on the main screen, whether they are in a folder or not. The folders there come from `folderSummariesProvider`; they do not follow the category or order chosen above the events. Each look draws them with `folderRow` and the top of their page with `folderHeader`. The pages themselves, `folder_page.dart` and those next to it, are the same for all looks and use `eventGroups` of the look for the events.

An offer such as "3 birthdays. Put them in a folder?" is one of the insights, at most one at a time, and never comes back once it is refused. Without folders and offers, "New folder" is in the menu for the layout and in the form of an event. A folder that a newer version has changed can be opened but not edited, see `Folder.canEdit`.

## Care tasks

A care task is something to do again and again, such as taking a medicine. It is neither an event nor a habit: older versions would destroy a rhythm they do not know. [care_task.dart](../lib/features/care/models/care_task.dart) holds what is saved, [care_status.dart](../lib/features/care/care_status.dart) works out from it when the task is due.

- **Slots:** each time at which something is due has a name that is the same on every phone, such as `202612280800`. Nothing but these names may be used to say which time was ticked. When a task is due next, and what was missed, is worked out and never saved, as two phones could disagree.
- **Ticks:** done, skipped and undone are entries in a log, each with its own ID. Two versions of a task are combined by taking the entries of both; the newest 400 are kept. The last entry of a slot counts.
- **Edits:** `editedAt` is the time of the last change to anything but the log. The title, rhythm and so on come from the version that was edited last, so a later tick on another phone does not undo an edit.
- **Rhythm:** change it only through `withRhythm`, so that new times do not count as missed.
- **Newer versions:** a task whose rhythm this version does not understand counts as paused. Keep what cannot be read in `other`, and never guess a time.
- **Time zones:** times are what the clock says, and days are counted as days, never as 24 hours. All conversions are in `CareZone`.

A task in a folder that was deleted keeps the ID and is shown as being in no folder.

The user only ever reads "reminders". All words for a rhythm and for when something is due come from [care_words.dart](../lib/features/care/care_words.dart), and what the form suggests from [care_suggestions.dart](../lib/features/care/care_suggestions.dart). The pages, `care_page.dart` and those next to it in `looks/pages`, and the row with "Done" are the same for all looks. Above the events, the main screen lists only what is due or late, three at most. The next time of those that come weekly or less often is in Coming up, see [The main screen](#the-main-screen). `CareListPage` lists all, also those in no folder.

Tick through `tickCare`: it names the slot the user saw, ignores a second tap within a second, which would tick the time after that one, and offers to undo it. The form shows the next time with `withRhythm` and `careStatus` themselves, so it cannot differ from what is saved.

## Reminders

[notification_service.dart](../lib/features/notifications/notification_service.dart) compares the reminders that should exist with those already scheduled, and changes only what differs. Event reminders come at 9:00. Phones limit how many can be scheduled, so only the soonest are, and later ones follow when the app runs. All notifications of events show a date and not a number of days, as nothing updates them while the app is closed. The daily one for habits is only scheduled while there are any, and `EventReminders.skip` moves it to the next day once all are checked. The one that stays visible is gone after a restart of the phone until the app is opened. On Android, a [live notification](#live-notifications) takes its place on the day of the event.

`EventReminders.kt` takes the place of the plugin's receiver for restarts and updates. Before the plugin sets its alarms again, it corrects the list the plugin keeps: times follow the clock to another time zone, what is about a day that has passed is dropped, and alarms are exact only if that is allowed. It reads the payload, which begins with the day of the event or is `daily`; keep both sides the same. The correction itself, `ScheduledList`, has no Android code and is tested.

### Care reminders

These do not use the plugin: medicine must not fall silent if the app is not opened for weeks, and "Done" has to work without starting Flutter. The app works out in advance what to show when, and the Kotlin code delivers it, as with the widgets.

```mermaid
sequenceDiagram
    actor You
    participant App as App (Dart)
    participant Android as Android (Kotlin)
    Note over App,Android: When the app starts or returns,<br/>on a new day and after a change
    App->>Android: What is in the inbox?
    Android-->>App: What was ticked in notifications
    App->>App: Save it
    App->>Android: Saved, the inbox can be emptied
    App->>Android: The new plan
    Android->>Android: Set the alarm for the next reminder
    Note over You,Android: From here on, the app can stay closed
    Android->>You: Notification
    You->>Android: Done
    Android->>Android: Put it in the inbox, set the next alarm
```

- [care_reminders.dart](../lib/features/care/services/care_reminders.dart) hands over the plan and reads the inbox, which holds what was ticked in notifications. The inbox must be read, saved and confirmed before a new plan is sent.
- [care_reminder_plan.dart](../lib/features/care/care_reminder_plan.dart) works out the plan, and [care_reminder_sync.dart](../lib/features/care/services/care_reminder_sync.dart) alone does these steps, one round at a time. `careReminderSyncProvider` starts a round at the start of the app, on its return to the front, on a new day and after a change. If a step fails, Android keeps the old plan and the next round begins with the inbox again.
- `CarePlan.kt` alone owns the files of both and decides what is due. It has no Android code, so `./gradlew :app:testDebugUnitTest` can test it.
- `CareReceiver.kt` has one alarm, for the next reminder, and sets it again after a restart, an update and changes of time, time zone or the permission for exact alarms. A second, inexact one 15 minutes later only matters if the user takes back that permission, as Android then drops exact alarms without telling the app.
- `CareNotifications.kt` draws them.

A reminder that is more than 12 hours late is left out only if another one of the same task follows within 12 hours. If something was planned or ticked while the clock was more than a day ahead, only the app can put it right, so Android asks the user to open it.

For a task that counts from the day it was done, Kotlin works out the next date itself. [care_reminders.json](../test/features/care/care_reminders.json) has examples that both sides are tested with. The same goes for when a course is over: the app calls it finished when the time after its last one would have come, and the notification of the last one goes then. A notification names the day and never says "today", as it can stay on the screen for days.

### Live notifications

What is today can be kept in view: "Keep it in view" on the page of an event starts a notification that names the next item of the checklist and ticks it without opening the app. From Android 16 on it is also at the top of the screen, and before that it is an ordinary one that stays. An event with "Keep in my notifications" starts it by itself on its day, but not on that of a milestone. [Android's rules](https://developer.android.com/develop/ui/views/notifications/live-update) allow this only for what is going on now, so never use it for a day that is still to come.

```mermaid
flowchart LR
    start([Keep it in view]) --> shown
    day([Its day begins]) -- if the event asks for it --> shown[Shown]
    shown -- Done --> open{Something left?}
    open -- yes --> shown
    open -- no --> all[All done]
    all -- 10 minutes --> ended([Ended for this day])
    shown -- midnight, End,<br/>swiped away, event<br/>moved or deleted --> ended
```

It works like the care reminders: the app hands over what to show, Kotlin shows it, and ticks wait in an inbox until the app has saved them. Both share [inbox_sync.dart](../lib/features/notifications/inbox_sync.dart).

- [live_cards.dart](../lib/features/live/live_cards.dart) works out the cards: those of today, and of the coming days of events that start by themselves. [live_provider.dart](../lib/features/live/live_provider.dart) sends them after every change and saves the ticks.
- `LivePlan.kt` alone decides what is shown until when, and remembers what was ended. It has no Android code and is tested. `LiveReceiver.kt` has the alarm and the buttons. `LiveFace.kt` has all the words, `LiveCardViews.kt` draws the coloured card and `LiveNotifications.kt` posts it.
- **What Android allows:** up to Android 11 the card fills the whole notification and has its own buttons. From Android 12 on, Android puts it into its own frame, with the icon and the name of the app and with its own buttons, and leaves it 48 dp when folded. `setColorized` would colour the frame, but only for calls, media and foreground services. From Android 16 on, a notification can only be at the top of the screen if Android draws all of it (`ProgressStyle`, no own layout, not colorized): there only the colour, the pictures and the bar are ours. If the user has switched that off, the card is used there as well.
- **Never back by itself:** once the user has ended it or swiped it away, of which Android tells, it stays away that day. If it is missing for another reason, such as a forced stop or a restart of the phone, it is shown again.
- **The ordinary notification** ("Keep in my notifications") has the same card with the days left, and gives way on the day itself. The app hands over its next dates (`LiveKeep`), and Kotlin counts at every midnight, also if the app is not opened. Android 14 and later let the user swipe it away: then it stays away until its day is over, or until it is switched off and on again. On other phones than Android the app shows a plain one itself.
- **Ticks:** items are told apart by their text, as in the app. One that was ticked, renamed or removed meanwhile is ignored. It is saved with the time of the tick, so what another phone changed or deleted later wins. A tick has an ID, so that it counts once if the app is closed before it is confirmed. Other phones get it once the app has run on this one.
- **App lock:** while it is on, neither names nor the checklist, the picture, the colour or the kind of day are handed over, and there is nothing to tick or share.
- **Only one for an event:** `NotificationService.liveDays` tells the ordinary notifications which events have a live one today.

## Home-screen widgets

Widgets exist on Android only. There is one for an event in two sizes, one for the habits of today, and one for a new event. The [other kinds](#other-kinds) share one way of working.

### Events

[home_widget_service.dart](../lib/features/events/services/home_widget_service.dart) saves the coming events with their first date and repetition, and the Kotlin code in `android/app/src/main/kotlin` works out the next one and counts to it, by the same rules as the app. This keeps the number right even if the app is not opened for a long time. [widget_counts.json](../test/features/events/widget_counts.json) has examples that both sides are tested with.

The app also sends the colour and picture of each card, see [widget_card.dart](../lib/features/widgets/widget_card.dart), and `WaveCard.kt` draws it. A widget that follows the next or a pinned event and was given a colour of its own in an old version keeps that.

Each widget keeps its settings under its number. On a new phone Android gives it another one, and `WidgetMove.kt` moves the settings there.

While the app lock is on, the list of events to choose from is not shared with the home screen, and widgets only know the name of the event they show, not of those that follow.

A tap opens the event. `AppActivity` keeps its ID until the app asks for it, as with the notification of a care task, and `LookHome` opens the page once the app is unlocked and past the sign-in. A widget that shows no event only opens the app.

### What is coming up

Small, the widget is the card of an event. Made larger, the next events, milestones and reminders are below it, or beside it if it is wide and low. "Coming up" in its settings leaves out the card. A widget that was placed before there was a list looks as before until it is made larger, for which it keeps the size it had (`list_from`).

[coming_rows.dart](../lib/features/widgets/coming_rows.dart) sends what is ahead with first dates, repetitions and the order within a day, and of each event the next three milestones. `ComingUp.kt` works out from it what to list on a day and how much fits. It has no Android code and is tested, and `ComingUpViews.kt` draws. The words of a row are those of the app, from [row_words.dart](../lib/features/looks/row_words.dart). Dates from Spendlight are missing here, as they [must not be stored](#why-nothing-is-stored). While the app is locked, only the days are sent.

Views in a widget are only drawn when the app says so, but the home screen can change to its dark colours at any time. So use colour resources, and where a colour comes from the app, two views of which `dimens.xml` gives only one a width.

### Habits and new events

These work without the app. It hands over a plan with the habits, and what is done in a widget waits in an inbox, in the same order as with the care reminders.

```mermaid
sequenceDiagram
    actor You
    participant Widget as Widget (Kotlin)
    participant Sheet as Small sheet
    participant App as App (Dart)
    App->>Widget: Habits with their last days, and colours
    You->>Widget: Tick a habit
    Widget->>Widget: Put it in the inbox, draw it again
    You->>Sheet: mum's birthday 5 jan
    Sheet->>Widget: Put the event in the inbox
    Note over Widget,App: When the app starts or returns,<br/>or at once if it is open
    App->>Widget: What is in the inbox?
    App->>App: Save it, which also syncs it
    App->>Widget: Saved, and the new plan
```

- `WidgetPlan.kt` owns both files and has the rules. It has no Android code and is tested. `WidgetReceiver.kt` takes the taps. It has an alarm for reminders of new events, and one for the new day that does not wake the phone. Until the widget is drawn again, a tap on the day before changes nothing. [widget_sync.dart](../lib/features/widgets/widget_sync.dart) is the side of the app.
- **A tick of a habit** says for which day, whether it is done, and when that was. It is combined with the habit as one from another phone would be, by its `dayLog`. So it counts once however often it comes, and never undoes something later.
- **App lock:** while it is on, neither names nor pictures of habits are handed over. The widget only says how many are done. A new event can be added, as the sheet shows nothing that is stored.
- **The sheet**, `QuickEventActivity.kt`, is native, so that one can type at once. Behind it, [quick_event_main.dart](../lib/features/widgets/quick_event_main.dart) starts without a screen and reads the line with [quick_event.dart](../lib/features/events/utils/quick_event.dart), by the same rules as the form. It must never open a Hive box: the app may have them open in the same process. If it does not start or answer, the sheet offers the form of the app with the text.
- **Until the app has run**, the widget with the next event counts the new one, and `WidgetReceiver` reminds of it. These reminders have the numbers that the app will give them, so none comes twice.

### Other kinds

The kinds in [widget_kinds.dart](../lib/features/widgets/widget_kinds.dart) and `WidgetKinds.kt`, such as the Moon tonight, each have a file in `kinds` that works out what to show on all days ahead, a board, and one in Kotlin that draws it.

- **Only for what is there:** the app asks Android which widgets are on the home screen, and works out boards for those. A kind that is quick to work out and says nothing about the user can be sent always, so that a new widget is right at once. The boards go with the plan for habits, and `WidgetBoard.kt` stores each in a file.
- **Every day:** Android takes the entry for the day. After the last one, the widget says "Open Event Counter". One alarm that does not wake the phone draws them after midnight, together with the habits.
- **Choices:** `WidgetChoiceActivity.kt` lets the user choose an event, a folder or a great day from lists that the app has sent, see [widget_choices.dart](../lib/features/widgets/widget_choices.dart). The choice is kept under the number of the widget and moves with it to a new phone.
- **Events:** the widgets with one event, three events or a folder get the dates and not the days left, and `WidgetEvent.kt` counts. So they stay right for as long as the app is not opened. Only the line of milestones is worked out for 400 days ahead, or fewer if there are many events. The lists to choose from have the same dates, so that a new widget has something to show before the app has run.
- **Days:** what the user waits for, the month and something special today begin with yesterday, which it still can be further west. `WaitWidget.kt` and `MonthWidget.kt` count and place the days themselves. By itself, the first takes only what is rare or has the highest weight among the facts. The fact of a day follows the choice of the user under "What makes a day special", and on the day of a death or a hard time it is only about the Moon. Both are sent for a few days before there is such a widget.
- **Reminders that are due** come with their times ahead, also those that do not ring. `DueWidget.kt` works out what is due and what follows a tick with the same code as the notifications, `CarePlan.kt`, and a tick goes into the same inbox. For six seconds another tap takes it back: `CareFiles` keeps what the plan was before, and the app gets both the tick and "undo", as it may have saved the tick already. Android notes in the board what the app has saved until a new one comes.
- **Habits in a row and the line for a new event** need no board. The first takes the plan of the larger widget with habits, and its taps go the same way. If there is no room for all, habits that are done give their place to others.
- **A photo of the user** is kept as a small copy in a folder of its widget, outside of every backup. It goes with the widget, and on the day after its event was deleted, as that can be undone.
- **App lock:** while it is on, boards must have no names, and Android never shows one that was sent before. The lists for choosing are without the user's own then.
- **Taps:** `WidgetPlace.kt` makes them. Events and reminders open as from the older widgets, all else by a name in [widget_pages.dart](../lib/features/widgets/widget_pages.dart).
- **Names stay:** the key of a kind and the class of its provider must never change, as home screens keep them.

## Spendlight

[Spendlight](https://github.com/mvrk33/spendlight) is a money planner by the same developer. If both apps are on one Android phone, Event Counter can open a form there that is filled in already, and list the dates that Spendlight shares. Without Spendlight, nothing of this is shown. Nothing goes over the internet.

![Animated: tapping "Plan the money" for a trip to Goa sends its name and day to Spendlight, which checks the app that asks, asks for its PIN and shows a budget that is filled in. Once the user has switched it on in Spendlight, Event Counter shows that the rent is due in 3 days, and with a second switch how much of the budget is spent.](diagrams/two-apps.svg)

Event Counter always starts, and Spendlight never contacts it. [SpendlightLink.kt](../android/app/src/main/kotlin/com/mvrk/event_counter/SpendlightLink.kt) calls the one content provider of Spendlight, `AppActivity.kt` passes the answer on, and [money_link.dart](../lib/features/money/money_link.dart) reads it.

```mermaid
sequenceDiagram
    actor You
    participant EC as Event Counter
    participant SL as Spendlight
    Note over EC,SL: When Event Counter starts or returns
    EC->>EC: Is it the real Spendlight?
    EC->>SL: hello
    SL->>SL: Is it the real Event Counter?
    SL-->>EC: Version, and whether dates are shared
    opt Dates are shared
        EC->>SL: dates
        SL-->>EC: Dates, budgets of events,<br/>amounts only if allowed
    end
    Note over You,SL: When you want to plan something
    You->>EC: Plan the money
    EC->>SL: ask, with name and day
    SL-->>EC: ok, kept in memory for 60 seconds
    EC->>SL: Open, as its icon does
    SL->>You: PIN, if one is set
    SL->>You: The form, filled in
    You->>SL: Amount and Save
```

Both checks are done again for every call.

### Who checks whom

Each side checks the package name of the other and the SHA-256 of its signing certificate. It has to be the certificate of the releases, or the same one as its own, so that two builds signed with the same debug key work together. Spendlight takes the caller from Android (`Binder.getCallingUid()`), never from what is in the call, and refuses everyone else. Event Counter checks before it calls, as another app could have taken the name.

What arrives counts as untrusted all the same. Spendlight shortens the texts and ignores a day or kind it does not know. Event Counter leaves out rows it cannot read.

### What is shared

| What | When | Where it shows |
| --- | --- | --- |
| Name, day, kind and ID of an event, or the name of a reminder | Only when you tap one of the buttons below | In a form in Spendlight |
| Name and day of bills, ends of loans and goals | "Share dates" is on in Spendlight | Coming up |
| That an event has a budget | "Share dates" is on | "Open the budget" on the page of the event |
| Amounts of bills and goals, and what is planned and spent | "With amounts" is on as well | Coming up, and the page of the event |

Both switches are off at first. The buttons need neither, because they only fill in a form, and nothing is saved until the user does so there:

- **Plan the money**, on the page of an event that is not over. If it has a budget already, Spendlight opens that one. An event that repeats has a budget for each time, so its ID is sent with the day, see `moneyIdOf`.
- **Save for a gift**, for a birthday or an anniversary. Starts a goal.
- **Add the expense**, for some seconds after ticking off a reminder that comes weekly or less often. The menu of every reminder has "Add an expense" too.

Spendlight asks for its PIN, if one is set, before it opens anything. Shared dates and amounts do not need it: Event Counter can show them without the PIN of Spendlight, which says so where they are switched on.

### Why nothing is stored

`moneyProvider` keeps the answer in memory only and asks again when the app starts or returns. So nothing remains here after sharing is switched off, and what belongs to Spendlight cannot end up in the sync, in a backup file or on another phone. Only the switch for listing the dates is saved, in `settings_box`. Do not add a cache, and do not log what comes back.

### Changing the contract

The two apps are updated separately, so any version of one can meet any version of the other.

- Add fields and kinds freely. Readers ignore those they do not know, and nothing may depend on a new one being there.
- Never change what a method, a field or an ID means, and never remove one. Add a new one beside it. `hello` gives the version number of the contract, now 1, and Event Counter 1.8.0 goes on with any number from 1 up. So a higher number tells a new reader what it can use, but does not stop an old one.
- A `what` that Spendlight does not know gives `ok = false`, and the app says that Spendlight could not be opened. Look at the version in `hello` before offering something new.
- Something new that is shared needs a switch that is off at first, or has to be covered by what an existing switch says.
- A new signing certificate has to be known to the other app before it is used.
- Change both sides and their tests together. `MoneyState.fromPhone` is tested in [money_test.dart](../test/features/money/money_test.dart).

## Updates

[update_service.dart](../lib/features/updates/update_service.dart) asks GitHub for the latest release, compares its version with the installed one, and downloads the APK. It only takes files of this repository and checks size and checksum. If the connection breaks, the next try goes on from what has come, and a finished file stays until it is installed or put off. Android then installs the file, and refuses one with another signature. So a release needs a tag like `v1.4.0`, a higher build number and these assets:

```mermaid
flowchart TD
    ask[Read latest.json,<br/>or ask GitHub's API] --> newer{Newer than<br/>this version?}
    newer -- no --> nothing([Nothing to do])
    newer -- yes --> offer[Offer it with<br/>its notes] --> load[Download the file<br/>for this processor]
    load --> check{Size and<br/>checksum right?}
    check -- no --> away[Throw it away]
    check -- yes --> android{Android: same<br/>signature?}
    android -- no --> refused[Refused]
    android -- yes --> installed([Installed,<br/>data is kept])
```

| Asset | For |
|---|---|
| `event-counter-1.4.3.apk` | all phones, about 32 MB |
| `event-counter-arm64-1.4.3.apk` | phones from recent years, about 14 MB |
| `event-counter-arm32-1.4.3.apk` | older phones |
| `event-counter-x86_64-1.4.3.apk` | emulators and some Chromebooks |
| `latest.json` | the app, see below |

The app takes the file for its processor, or else the one for all phones. Keep these names: versions up to 1.4.2 take the first APK, GitHub sorts them by name, and only the one for all phones works everywhere.

```bash
flutter build apk --release
cd android
./gradlew :app:splitApk -Papk=../build/app/outputs/flutter-apk/app-release.apk -Pout=<folder> -Prelease=1.4.3
```

The code in the APK is compressed (`useLegacyPackaging`), which halves the download; Android unpacks it when it installs the app. `splitApk` leaves out the code for other processors and signs the result. Do not use `--split-per-abi`: it changes the version code, and Android would then refuse an APK for all phones as older.

The app reads the latest release from its asset `latest.json`, because GitHub's API answers only 60 questions an hour from one address, which many phones of a mobile network can share. If a release lacks the file or it is damaged, the app asks the API. Add it after publishing:

```bash
gh api repos/mvrk33/EventCounter/releases/tags/v1.4.3 --jq '{tag_name, draft, prerelease, body, assets: [.assets[] | select(.name | endswith(".apk")) | {browser_download_url, size, digest}]}' > latest.json
gh release upload v1.4.3 latest.json
```

The button in the README downloads one file of one version. Raise the version in its links after every release.

The body of the release is what users read in the app, in [release_notes.dart](../lib/features/updates/release_notes.dart): headings, lists, paragraphs, bold text and code. It leaves out a section "Which file", a sentence that begins "If you have 1.4.0", and a last paragraph about installing the APK, so these can stay for readers of the page.

An offer never comes up by itself more than once a day, unless the app ended while the user was installing it. "Skip this version" means not again for this version; it waits on the page "Updates" in the settings, where the daily check is switched on or off as well. "Not now" means from tomorrow on. That page and the card share one [UpdateFlow](../lib/features/updates/update_flow.dart), so a download goes on when the page is left. The notes are saved when an update is offered, so the first start of the new version can show them once without asking GitHub.

Google Play does not allow apps to update themselves. For a version there, remove `REQUEST_INSTALL_PACKAGES` from the manifest.

## Damaged files

If a Hive file cannot be read completely, `openHiveBox` in [hive_boxes.dart](../lib/core/hive_boxes.dart) keeps a copy before it opens the rest, and the user is told. Nothing is erased without asking.
