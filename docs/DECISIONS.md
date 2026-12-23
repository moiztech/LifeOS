# Architecture decision log

## ADR-001 - Flutter replaces the proposed React Native client

**Status:** Accepted

The direct implementation request specifies Flutter. Flutter and Dart are used
for the shared Android/iOS client while preserving the specification's domain,
privacy, offline, and native-integration requirements.

## ADR-002 - SQLite is the first offline source of truth

**Status:** Accepted for the initial working slice

User-created ordinary records need to survive app restarts before Firebase is
configured. SQLite provides transactions, schema migrations, indexes, and
deterministic queries. Repository boundaries allow later Firebase sync without
coupling widgets to either database.

Shared preferences are reserved for small UI preferences and are not used as a
financial ledger.

## ADR-003 - Financial values use integer minor units

**Status:** Accepted

All stored financial values include a currency code and an integer amount in the
currency's minor unit. Parsing and formatting occur at the UI boundary. This
avoids floating-point errors and matches the product acceptance requirements.

## ADR-004 - No automatic demo data

**Status:** Accepted

New profiles start empty. Screens provide contextual setup actions instead of
transactions, balances, deadlines, or progress that could be mistaken for the
user's real information.

## ADR-005 - Native and sensitive features remain gated until verified

**Status:** Accepted

The vault, native alarms, Google Calendar write access, and activity collection
require security or real-device feasibility work. Early navigation may explain
their planned status, but the app must not imply they are secure or reliable
before their dedicated acceptance tests pass.

## ADR-006 - Local records stay device-owned until the user assigns them

**Status:** Accepted (Firebase Authentication milestone)

Every user-record table (`accounts`, `finance_entries`, `tasks`, `goals`,
`people`, `subscriptions`) has a nullable `owner_uid` column, added by schema
version 2. The migration is additive: rows created before it keep all values
and get `owner_uid = NULL`.

- `owner_uid IS NULL` means the record belongs to this device only. It is never
  uploaded and stays visible whether anyone is signed in or not.
- Signing in, registering, or signing out never changes, uploads or deletes
  local records. New records are also created unowned while cloud sync is off.
- Assignment happens only when the user turns on cloud sync, and only for a
  verified account. LifeOS shows how many device records would move and asks
  for explicit confirmation. Then `assignUnownedRecordsTo(uid)` stamps every
  unowned row in one SQLite transaction. Rows that already have an owner are
  never reassigned, so a second account on the same device cannot take over
  the first account's records.
- Only records whose `owner_uid` matches the signed-in user may enter the
  upload outbox. Firestore rules must enforce the same owner match on the
  server.
- Once records carry owners, views must show unowned records plus the current
  account's records. That filter ships in the same change as sync, before any
  record can be assigned in the app.
- If the user declines assignment, their device records stay local and keep
  working offline.

## ADR-007 - Accounts are optional; local use is never gated

**Status:** Accepted

On first launch, when Firebase is available and no session exists, LifeOS offers
sign-in, account creation, Google sign-in, or **Continue without an account**.
The offline choice is stored in the SQLite `settings` table. Firebase
Authentication persists the session on the device, so a restored session needs
no network. Unverified email accounts see a verification prompt but can still
open their device records for the session. Email verification gates cloud
features, not local use. Password resets always report the same message, so
they do not reveal whether an email is registered. If Firebase cannot start,
for example on an unsupported platform, the app opens directly on local data
and the Account screen explains why accounts are unavailable.

## ADR-008 - Typed ledger, generic document store for smaller modules

**Status:** Accepted (schema version 3)

Money keeps typed SQLite tables with constraints: `finance_entries`, plus a new
`transfers` table that stores both sides of a transfer in one row. Subscription
payments use the operation ID `sub:<id>:<occurrence date>`, so the UNIQUE
constraint rejects a second confirmation of the same renewal. A transfer fee is
a linked expense with the operation ID `fee:<transfer id>`, removed together
with its transfer.

Budgets, debts, subjects, attendance, assessments, the grading scale, habits
and their logs, routines and runs, notes, the journal, focus sessions and
subscription history live in one owner-scoped `documents` table:
`(id, collection, data JSON, created_at, updated_at, owner_uid)`. Each row maps
one-to-one to a future Firestore document, so sync can use one generic outbox.
Typed wrappers (`Budget`, `Debt`, `Subject`, `Habit`, `FocusSession`) and
unit-tested pure functions hold the rules. The whole document set is cached in
memory, which is fine at personal data volumes; add per-collection paging if
that changes.

## ADR-009 - Device reminders are derived, replaceable and optional

**Status:** Accepted

Notifications are planned from records (`planReminders`), never stored as a
second copy of a deadline. Each notification ID is an FNV-1a hash of its
source occurrence and offset. Every sync cancels and reschedules the next 45
days, capped at 60 because iOS keeps 64 pending notifications. Moved or
deleted deadlines therefore never leave stale alerts behind. Permission is
requested only when the user turns on device reminders. Android uses inexact
scheduling, which needs no exact-alarm permission. If permission is denied,
the in-app reminder center still lists every item until it is resolved.
Wake-up alarms, including their challenges, are covered by ADR-012 and
ADR-013.

## ADR-010 - Vault encryption

**Status:** Accepted

Vault items (ID cards, passports, bank accounts, cards, passwords, Wi-Fi,
secure notes) are stored as `vault_items` documents. Each document holds only
one AES-256-GCM blob; titles, types and fields are all inside it. The key is
derived from the user's passcode with PBKDF2-HMAC-SHA256 (120,000 iterations,
16-byte random salt) in a background isolate. Only the salt, the iteration
count and an encrypted check value are kept in settings, never the passcode or
the key.

The vault locks when the app is hidden or paused, after 3 minutes idle, and
when the screen closes. Copied secrets are cleared from the clipboard after 45
seconds if still present. A forgotten passcode cannot be recovered; the only
way back in is to erase the vault, and setup says so before creating it.

## ADR-011 - Glass design system

**Status:** Accepted

The look is monochrome glass. The light theme sits on soft white, the dark
theme on true black, and only muted semantic tints are used (mint for income,
coral for overdue or destructive, amber for warnings). Inter is bundled under
the OFL so the type is identical everywhere and works offline.

Every page route paints its own opaque ambient background through
`GlassPageTransitionsBuilder`, using Cupertino transitions with the edge
swipe-back gesture. This lets scaffolds stay transparent without pages showing
through each other mid-transition.

Backdrop blur is reserved for floating surfaces (the tab bar), because
blurring every card costs frames and adds nothing over a soft background.
Shared building blocks live in `lib/core/widgets/glass.dart` and
`lifeos_ui.dart`: GlassCard, GroupedCard, IconTile, Monogram, ProgressRing,
ListToolbar (search, filter and sort), and SwipeToDelete.

The launcher icon and splash are generated from one geometry by
`tool/icon/generate_icon.py`, and `LifeOSMark` paints the same mark in the app.

## ADR-012 - Alarms through the notification plugin

**Status:** Accepted

Alarms are `alarms` documents scheduled with `AndroidScheduleMode.alarmClock`.
They use the alarm audio stream and the alarm-sound URI, insistent repetition,
a full-screen intent and a Dismiss action.

Repeating alarms use one scheduled notification per weekday (or a daily
repeat); one-time alarms keep `onceAt` and show as off once it has passed.
Alarms and reminders share one plugin. Each cancels only its own notifications
(by payload prefix), so a reminder resync never removes an alarm.
`USE_EXACT_ALARM` is declared; it is acceptable for a sideloaded build, but Play
policy would require justification before store publication.

## ADR-013 - Alarm challenges

**Status:** Accepted

An alarm can be set to stop with a tap, with maths, or with a scan. The
choice is stored on the alarm document: `challenge`, `mathDifficulty`,
`mathCount` (1 to 10), `mathOps`, `scanCode`, `scanFormat` and `scanPlace`.

- **Ring screen:** a Flutter route pushed through a global navigator key by
  `AlarmRingHost`. It opens from the full-screen intent or a notification tap
  (launch details and the response callback). It also opens when the app is
  resumed while an alarm notification is still active, and from a timer at
  the next ring time while the app is open. Back is blocked with `PopScope`.
- **Stopping:** the screen cancels the notification, which stops the
  insistent sound, then resyncs alarms because cancelling also drops a
  repeating schedule. Challenge alarms have no Dismiss action and no
  timeout, so the notification cannot silence them.
- **Maths:** questions are generated locally. Answers are always whole
  numbers of zero or more, so subtraction never goes negative and division
  is exact; this means the keypad needs digits only. Easy covers single
  digits and sums to 20. Medium uses two-digit numbers. Hard uses three-digit
  sums and two-digit by one-digit products. Extreme chains two operations.
  A wrong answer replaces the question without counting.
- **Scan:** `mobile_scanner` (bundled ML Kit, so it works offline) registers
  any QR code or barcode, and the alarm matches the raw value exactly. If the
  camera cannot start when the alarm rings, the screen switches to extreme
  maths with at least five questions, so a broken camera cannot leave the
  alarm ringing for good.
- **Limits:** bundled ML Kit adds about 16 MB to the universal APK. On
  Android, ADR-014 replaces the notification-based ringing described above.

## ADR-014 - Native alarm service and lock-screen activity (Android)

**Status:** Accepted

On Android, `DeviceReminders.syncAlarms` sends the alarm schedule over the
`lifeos/alarms` channel instead of scheduling notifications. There is one entry
per ring, and each carries the alarm's settings.

- `AlarmStore` keeps the schedule in SharedPreferences and books each entry
  with `AlarmManager.setAlarmClock`. `AlarmReceiver` starts the ringing and
  books the next repeat itself. It also restores alarms after a reboot, an
  app update or a time change, so alarms work without the app being opened.
- `AlarmService` is a `mediaPlayback` foreground service that plays the
  default alarm sound on the alarm stream (looping) and vibrates.
  - Swiping its notification away triggers the delete intent, which posts
    the notification again. The sound never depended on the notification.
  - Plain alarms keep a Stop action and end after 10 minutes. Challenge alarms
    have no Stop action and end after 60 minutes.
- `AlarmActivity` is a separate `FlutterActivity` with the `alarmMain` Dart
  entry point. It shows only the ring screen: above the lock screen, screen
  kept on, out of recents, with back blocked. Only completing the challenge
  calls `stop`. Opening LifeOS while an alarm rings brings the activity back.
- Force-stopping the app in system settings still ends the alarm; no app
  can prevent that.

## Open decisions

- Firebase region, environments, plan limits, and operational budgets.
- Supported Android/iOS versions and real-device test matrix.
- Immutable/reversible finance conflict policy for multi-device edits.
- Vault recovery and device provisioning model.
- Initial Google Calendar scope (read-only is the preferred starting point).
- Health data retention and optional synchronization policy.
- Final logo, brand palette, localization set, and app-store regions.

