# Day One Budget

Day One Budget is an offline-first household money planner for Android and iOS, built with Flutter. One household shares one ledger, and every earner has their own salary cycle that runs from one salary date to the next.

The app is a record keeper. It stores decisions such as approving a request, confirming a salary, or scheduling a purchase. It never moves money, places orders, or files taxes.

| | |
|---|---|
| Version | `1.0.0+1` |
| Dart package | `day_one_budget` |
| Android application ID / iOS bundle ID | `com.dayonebudget.app` |
| Database schema | 7 |
| Languages | English, Urdu |
| Tests | 296 unit and widget tests, plus 1 on-device SQLCipher test |

## Features

### Accounts and households

- Sign up, sign in, email verification, and password reset, all stored on the device.
- Create a household or join one with an invite code.
- Each member unlocks their own profile with a 4-digit PIN. Switching member closes only the member session; signing out closes the account as well.
- Two roles: **Earner** and **Household member**. What a person can do comes from their permissions.

### Permissions

- Per-member flags for viewing and editing the salary plan, managing recurring defaults, approving requests, viewing and submitting requests, Smart Scan, viewing and managing inventory, scheduling purchases, managing expenses and other income, and managing member permissions.
- Approving, deferring, or rejecting a request needs an Earner who also holds the approval flag.
- Confirming a salary needs an Earner who can edit the salary plan.
- Every write is checked in the repository layer, so hiding a button is never the only guard.
- Bottom navigation adapts to the signed-in member: Home, up to three more tabs, and More.

### Salary cycles

- Each earner has their own expected amount, currency, and cycle: monthly (salary day 1–31), weekly, or biweekly.
- A monthly salary day of 31 falls on the last day of shorter months.
- Earners in one household can be paid on different dates.
- Salary settings, a per-earner cycle view, and a planner with timeline, chart, and request breakdown.

### Salary payments and frozen cycles

- An earner confirms a received salary with amount, date, and method (bank transfer, cash, or other).
- Status per cycle: not received, partial, received, or above expected.
- Expected salary stays separate from confirmed cash until a payment is confirmed.
- Duplicate payments are detected, and a payment in a different currency from the household currency is rejected.
- A closed cycle is frozen with a snapshot of its recurring expenses, so later template changes leave past cycles as they were.
- Payment history screen.

### Household ledger and dashboard

- One cash-flow view for the household over a date range: confirmed income, cash out, outstanding reservations, unpaid commitments, closing balance, and available money.
- Household cash is calculated once for the whole household.
- An opening balance that has not been set shows as unknown.

### Expenses

- Record actual expenses with category, date, and currency.
- Link an expense to an approved allocation or a scheduled purchase so the reserved amount goes down by what was spent.
- Expense history, add, and edit screens.

### Recurring expenses

- Templates that create an occurrence for each cycle.
- Pay, cancel, or flag an occurrence for review. A paid occurrence links to its expense and is counted once.
- Template revisions keep history, and a reconciliation pass runs at startup.
- Current-cycle amounts can be changed on their own; updating the future default is a separate, permissioned choice.

### Savings and other income

- Record savings for the current cycle. Savings count as cash out in the household currency.
- Record other income as expected or received. Only received income enters confirmed cash.

### Requests and approvals

- Any permitted member submits a request with product name, category, estimated price, priority, needed-by date, and note.
- An authorized earner approves, defers (with a reason and a later cycle), or rejects (with a reason).
- Approval creates a hold at the estimated price. The earner then allocates it to the current cycle, and the amount is locked.
- Approval inbox with a pending badge, request detail with a status timeline, and a full decision history.

### Purchase schedule

- Plan a purchase with name, estimated amount, planned date, and note.
- A purchase dated inside the current cycle is reserved in the plan.
- Purchase history and detail screens.

### Smart Scan

- Capture one product from the camera or gallery, review and edit the suggested fields, then submit it as a pending request.
- Nothing is submitted before the member reviews it.
- While mock data is on, the scan result comes from a local stand-in and no vision model is called.

### Inventory

- Household items with name, quantity, unit, category, and a low-stock flag.
- Separate permissions for viewing and managing stock.

### Notifications and reminders

- In-app notifications for submitted, approved, deferred, and rejected requests, with unread count on Home.
- Local device reminders for bills that are due soon or overdue.
- Each member chooses their own preferences for due soon, overdue, and request updates.

### Reports and activity

- Reports for a chosen range: cycle budgets, spending by category, and salary received per earner.
- Activity screen listing recent household activity.

### Assistant

- Answers questions about balance, scanning, and deferring in English, Urdu, or Roman Urdu.
- The current assistant uses local scripted replies. It never buys or pays for anything.

### Backup and restore

- Export the household database to a file and restore it later.
- When the database is encrypted, the backup is wrapped in a passphrase-protected envelope.
- Restore validates the file first and keeps a safety copy, so a failed restore leaves the live data unchanged.

### Settings

- English and Urdu app language.
- Light and dark theme.
- Open-source licenses, including the SQLCipher notice.

## How household money is calculated

```text
confirmed income  = confirmed salary payments + received other income
closing balance   = opening balance + confirmed income − actual expenses − savings
available money   = closing balance − outstanding reservations − unpaid commitments
```

- Only records in the household currency are counted. The app does not convert currencies.
- Expected salary and expected income stay outside confirmed cash.
- A reservation counts only for its unused part: the estimate minus linked expenses.
- When the opening balance is unknown, closing balance and available money are unknown too.

The full rule list is in [docs/FINANCIAL_BUSINESS_RULES.md](docs/FINANCIAL_BUSINESS_RULES.md).

## Security and data

- **Offline-first.** All household data lives in a local SQLite database. The running configuration makes no network calls.
- **Database encryption.** SQLCipher is available on Android, iOS, and macOS. The device key is kept in platform secure storage. An encrypted database that cannot be opened is never replaced with an empty one.
- **Encrypted backups.** PBKDF2-HMAC-SHA256 with 600,000 iterations and AES-256-GCM.
- **Passwords.** Argon2id (19 MiB memory, 2 iterations, parallelism 1) with a unique 16-byte salt and stored parameters. Accounts with an older hash keep signing in and move to Argon2id on the next successful sign-in.
- **PINs.** HMAC-SHA256 with a unique salt per member.
- **Sessions.** A random session token is held in platform secure storage. The database stores only a digest.

Details and verification status are in [docs/SECURITY_AND_DATA_ARCHITECTURE.md](docs/SECURITY_AND_DATA_ARCHITECTURE.md).

## Tech stack

| Area | Choice |
|---|---|
| Framework | Flutter (developed on Flutter 3.50.2, Dart 3.14.2) |
| State | Riverpod |
| Navigation | GoRouter |
| Storage | `sqflite`, `sqflite_sqlcipher`, `sqflite_common_ffi` |
| Secrets | `flutter_secure_storage` |
| Cryptography | `cryptography`, `cryptography_flutter` |
| Charts | `fl_chart` |
| Notifications | `flutter_local_notifications`, `timezone` |
| Files and images | `file_picker`, `image_picker`, `image` |
| Networking (future API) | `dio` |

## Project structure

```text
lib/
  main.dart                 Entry point
  app/                      Bootstrap, providers, router, theme, persistent store
  core/                     Config, domain types, storage, l10n, widgets, mock store
  features/
    auth/                   Accounts, password and PIN hashing
    session/                Member session and PIN unlock
    family_permissions/     Roles and permission flags
    home/                   Household dashboard
    salary_planner/         Cycles, payments, expenses, recurring, savings, income
    household_requests/     Member requests
    approvals/              Approval inbox and history
    purchase_scheduler/     Planned purchases
    smart_scan/             Scan to request
    household_inventory/    Stock list
    notifications/          In-app and device reminders
    reports/                Reports
    ai_assistant/           Assistant
    backup/                 Backup and restore
    language_settings/      App language
    legal/                  Licenses
    shell/                  Bottom navigation and More
test/                       Unit and widget tests
integration_test/           On-device SQLCipher test
docs/                       Product, rules, security, status, roadmap
```

## Getting started

Requirements: Flutter SDK with Dart 3.5 or newer, and Android Studio or Xcode for the target platform.

```bash
git clone https://github.com/AsharAzam/DayOneBudget.git
cd DayOneBudget
flutter pub get
flutter run
```

A fresh install includes a demo household, North House, so the app can be explored straight away:

| | |
|---|---|
| Email | `amina@northhouse.app` |
| Password | `Family#2026` |
| Member PINs | Amina `2580`, Omar `1470`, Hira `3690`, Zayn `8021` |
| Invite code | `NORTH7` |

These are sample values for the local demo data only.

### Tests

```bash
flutter analyze
flutter test
```

The SQLCipher test needs a real device or emulator:

```bash
flutter test integration_test/sqlcipher_device_test.dart -d <device-id>
```

## Platform status

| Platform | Status |
|---|---|
| Android | Runs on a physical phone (Samsung SM A366B, Android 17). SQLCipher verified on that device on 9 December 2026 |
| iOS | Project is configured. Not yet built or verified on a device |
| macOS | SQLCipher is supported in code. Not yet verified |
| Windows, Linux | Used for tests only, with plain SQLite |

## Known limitations

- Accounts, invites, and joining a household work on one device. There is no server or cloud sync yet.
- The assistant and Smart Scan use local stand-ins; no AI model is called.
- A 4-digit PIN has no attempt limit and can be searched from a copied database file.
- Savings goals and progress tracking are not built yet.
- Release builds are still signed with the debug key. A release keystore is needed before publishing.

## Planned

- Financial runway: how much money is available until the next salary, with a salary-delay simulator.
- Savings goals.
- Cloud sync and multi-device accounts.
- Remote push notifications.
- Model-backed assistant and scan.

See [docs/PRODUCT_ROADMAP.md](docs/PRODUCT_ROADMAP.md).

## Documentation

| Document | Contents |
|---|---|
| [PRODUCT_MASTER_DOCUMENT.md](docs/PRODUCT_MASTER_DOCUMENT.md) | Product vision and overview |
| [PROJECT_CURRENT_STATUS.md](docs/PROJECT_CURRENT_STATUS.md) | What the repository implements today |
| [FINANCIAL_BUSINESS_RULES.md](docs/FINANCIAL_BUSINESS_RULES.md) | Household money rules |
| [SECURITY_AND_DATA_ARCHITECTURE.md](docs/SECURITY_AND_DATA_ARCHITECTURE.md) | Encryption, backups, and verification status |
| [PRODUCT_ROADMAP.md](docs/PRODUCT_ROADMAP.md) | Milestones and acceptance criteria |
| [Day-One-Budget-Features.txt](Day-One-Budget-Features.txt) | Feature walkthrough in Roman Urdu |
