# LifeOS

LifeOS is a Flutter mobile application for organizing personal finance, tasks,
education, goals, subscriptions, people, reminders, and other everyday records
in one calm, connected experience.

This repository is being implemented from the product specification in
`LifeOS - Complete Product Specification.pdf`.

## What works today

The interface is a monochrome glass design with day and night modes. It has a
floating glass tab bar, iPhone-style transitions and swipe-back, bouncing
scroll, haptics, a custom icon and an animated splash screen. Lists have
search, filters and sort; rows support swipe actions and tap-to-copy.


All of the following work offline on the device:

- **Home:** a dashboard plus a reminder center built from your records.
- **Finance:** multiple accounts (cash, bank, wallet, savings, card) with
  derived balances. Transfers record both sides atomically, with optional fee
  expenses. Also budgets with 50/75/90/100% thresholds, money lent and
  borrowed with partial repayments, reports, deletion, and CSV/JSON export.
- **Subscriptions:** renewals keep their billing day through short months.
  You can record a payment (duplicates are impossible), skip, change the date,
  pause, cancel or reactivate, and every action is kept in a history.
- **Tasks and academic items:** with deletion.
- **Education:** subjects, attendance by the institution's rules (including
  how many classes you can miss or must attend), weighted marks, a target-grade
  calculator, and a GPA on a grading scale you enter.
- **Goals:** progress logging. **People:** birthdays, plus debts linked to
  each person.
- **Habits:** yes/no and counted habits. Streaks skip rest days. Routines
  record a session for each run.
- **Notes:** autosave, pinning, tags, search, a restorable trash, and lines
  that become tasks. **Journal:** optional mood labels and prompts.
- **Focus:** a timer computed from timestamps, so it survives restarts. Manual
  sessions are checked for overlaps.
- **Calendar:** a unified month view that projects tasks, renewals, birthdays,
  goals, repayments and assessments.
- **Search** across modules, **Settings** for theme and default currency, and
  optional **device reminders** for renewals, deadlines, birthdays and
  repayments.
- **Alarms:** exact alarm-clock alarms that repeat on chosen weekdays, with
  the alarm sound, a full-screen alert and an iOS-style time wheel. An alarm
  can be stopped with a tap, by solving maths questions (easy to extreme, with
  a chosen number of questions and operations), or by scanning a QR code or
  barcode registered somewhere away from the bed. On Android, alarms ring
  from LifeOS's own foreground service with a lock-screen ring screen;
  swiping the notification away does not silence them.
- **Sample data:** Settings > Your data > Fill with sample data loads six
  months of realistic records in every module and removes only those again.
  A build with `--dart-define=LIFEOS_DEMO=true` loads them on first launch.
- **Vault:** an AES-256 encrypted, passcode-locked store for ID cards,
  passports, bank accounts, cards, passwords and Wi-Fi. Every field can be
  copied with a tap, and the clipboard clears itself.
- **Accounts:** optional Firebase sign-in (email/password, Google, verification,
  reset). Records stay on the device; see ADR-006.

Still blocked on decisions, setup or real devices (see the implementation
plan): cloud sync, Google Calendar, activity and health data, location reminders, voice and photo
attachments, PDF export, and account deletion.

## Project principles

- No demo records are inserted into a user's personal data.
- Scheduled or projected money is never counted as an actual transaction.
- Money is stored in integer minor units with an explicit currency code.
- A record has one authoritative source and may be projected into connected
  views without duplication.
- Permissions are requested only when the relevant feature is used.
- Sensitive and native features fail honestly and provide a useful fallback.

See [the implementation plan](docs/IMPLEMENTATION_PLAN.md) and
[decision log](docs/DECISIONS.md) for the staged delivery approach.

## Run and verify

```powershell
flutter pub get
flutter run
flutter analyze
flutter test
```

On the current Windows workstation the SDK is installed at
`C:\Users\Hp\develop\flutter`. If a new terminal cannot find `flutter`, invoke
`C:\Users\Hp\develop\flutter\bin\flutter.bat` directly or add its `bin`
directory to `PATH`.

The verified Android debug package is written to
`output/android/lifeos-debug.apk`. The `output` directory is intentionally
ignored by Git because compiled binaries can always be reproduced from source.


## Firebase configuration

Firebase was configured with the FlutterFire CLI. Configure it again after
adding a platform or a signing key:

```powershell
npm install -g firebase-tools
dart pub global activate flutterfire_cli
firebase login
flutterfire configure --project=lifeos-4a55a --platforms=android,ios,web `
  --android-package-name=com.lifeos.lifeos --ios-bundle-id=com.lifeos.lifeos
```

The configure command produces `lib/firebase_options.dart`,
`android/app/google-services.json` and `firebase.json`. They contain client
identifiers, not secrets. Restrict the API keys in Google Cloud before
release.

Google sign-in on Android requires each signing key's SHA-1 and SHA-256
fingerprints to be registered with the Android app:
`firebase apps:android:sha:create <appId> <fingerprint>`. The local debug key
is registered. Add the release and Play App Signing keys before
distribution. On iOS, `ios/Runner/Info.plist` declares the encoded app ID URL
scheme that Firebase uses to return from Google sign-in.
