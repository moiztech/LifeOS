# LifeOS implementation plan

## Product translation

The product specification proposes React Native as one possible shared mobile
stack. The requested implementation uses Flutter, so the same domain boundaries,
security requirements, and mobile behavior are translated to Flutter and Dart.

## Architecture

The application is organized by domain rather than by screen type:

```text
lib/
  app/                  app shell, routing, theming
  core/                 database, formatting, shared UI, date/money rules
  features/
    home/
    finance/
    tasks/
    education/
    goals/
    people/
    subscriptions/
    more/
```

Each feature owns its models, repository contract, business rules, and UI.
SQLite is the initial offline source of truth. Repository interfaces keep the
UI independent from storage and leave a clean seam for authenticated Firebase
synchronization. Financial writes use stable operation IDs so later remote
retries can become idempotent without changing the local record model.

## Phase A - foundation and useful local slice

- Flutter application shell with stable tab state and contextual quick add.
- Premium minimal design system, light/dark themes, responsive phone layout.
- SQLite schema and migrations for settings, accounts, transactions, tasks,
  academic items, goals, people, and subscriptions.
- Dashboard derived from saved records, including honest empty/loading/error
  states.
- Create and list flows for expenses, income, tasks, academic items, goals,
  people, and subscriptions.
- Finance summaries that distinguish assets, liabilities, spending, income,
  transfers, and projected payments.
- Unit and widget tests for money, recurrence, persistence, navigation, and
  important accessibility behavior.

## Phase B - cloud foundation and finance integrity

- Firebase development/test/production project configuration.
- Firebase Authentication with email verification and Google sign-in.
  **Done:** email/password, verification, password reset, Google, restored
  sessions, sign-out, optional accounts, and the record-ownership policy
  (ADR-006). Remaining: account linking UI, reauthentication, account deletion,
  Apple sign-in for iOS review.
- Owner-scoped Firestore and Storage rules with emulator tests.
- Operation outbox, pending/synced/failed states, and server validation.
- Complete accounts/cards, transfers, repayments, refunds, budgets, savings,
  people associations, explicit splits, and reports.

## Phase C - recurring payments, education, and goals

- Stable recurrence rules and occurrence IDs, including month-end and leap-year
  behavior.
- Subscription confirmation/skip/pause/cancel flows and notification scheduling.
- Semesters, subjects, timetable exceptions, attendance, marks, and GPA policy.
- Goal roadmaps, milestones, linked tasks, progress entries, habits, routines,
  and focus sessions.

## Phase D - integrations and protected organization

- Unified calendar and explicitly authorized Google Calendar connection.
- Device-local reminder scheduling and primary-device behavior.
- Vault threat model, reviewed client-side encryption, key provisioning,
  recovery, biometric/PIN unlock, encrypted offline files, and deletion tests.
- Native alarm feasibility prototypes and accessible challenge fallbacks.
- HealthKit/Health Connect evaluation with explicit consent and no default cloud
  upload of health data.

## Phase E - release readiness

- Search, exports, account deletion, multi-device conflicts, repair tools.
- Performance, accessibility, localization readiness, privacy disclosures, and
  store submission checks.
- Real-device Android/iOS matrix and end-to-end acceptance scenarios from the
  product specification.

## Definition for this first build

The initial build is complete when it can be launched, contains no misleading
sample data, persists user-created records locally, updates connected views from
the same records, passes static analysis and tests, and clearly labels features
that require later cloud/native/security work.


## Status (2026-12-23)

**Built and tested locally (schema v3):** Phase A in full. From Phase B:
authentication, accounts, transfers, budgets, debts and repayments, reports,
and CSV/JSON export. From Phase C: subscription actions with idempotent
payments and month-end anchors, education (attendance policy, weighted marks,
target grade, GPA), goal progress, habits, routines, focus sessions, notes and
journal. From Phase D: the unified calendar, the reminder center and local
device reminders. From Phase E: search.

**Blocked, with what each item needs:**

| Feature | What it needs before it can be built honestly |
|---|---|
| Cloud sync (Firestore) | Create the Firestore database and choose a region (an open decision). Write owner rules and emulator tests. Build the outbox and the ADR-006 assignment prompt. |
| Google Calendar | OAuth consent screen and scopes in Google Cloud, Google's app verification for calendar scopes, and a decision on read-only versus two-way. |
| Vault biometric unlock | The passcode vault is built (ADR-010). Biometric unlock needs Keystore-backed key wrapping and real devices. |
| Alarm challenges | Built (ADR-013): maths in four difficulties with chosen operations and question count, plus a QR/barcode scan challenge. Needs real-device testing of the lock-screen launch and the camera. |
| Activity and health | Health Connect / HealthKit entitlements, consent copy, and real devices. |
| Location reminders | A background-location justification for store review, and devices. |
| Voice, photo and file attachments | Storage design: local files now, Cloud Storage with sync later. |
| PDF reports | Choose a PDF library and print layout. CSV and JSON already work. |
| Account deletion | Cloud data must exist first. It needs re-authentication and a resumable cleanup job. |
| Credit card statements and split tender | Statement-cycle rules and the multi-allocation ledger design (spec 4.7, 4.8). |

## Update (2026-12-23, design pass)

Built in this pass:
- The glass design system (ADR-011), with the icon, native splash and
  animated splash.
- Alarms (ADR-012) and the encrypted Vault (ADR-010).
- Search, filter and sort on Finance, Tasks, Goals, People, Subscriptions,
  Notes, Vault and Search.
- Swipe actions, detail sheets with copy actions, and a quick-add grid.

The app now targets Android only; iOS is out of scope.
