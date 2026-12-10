# Day One Budget — Product Master Document

Last documentation update: 9 December 2026.

This is the entry point for product vision, current behavior, and future work. Detailed rules live in the linked documents. Where this file and the code disagree, the code and tests win, and the discrepancy should be recorded in [PROJECT_CURRENT_STATUS.md](PROJECT_CURRENT_STATUS.md).

| Document | What it holds |
|---|---|
| [PROJECT_CURRENT_STATUS.md](PROJECT_CURRENT_STATUS.md) | What the repository actually implements |
| [FINANCIAL_BUSINESS_RULES.md](FINANCIAL_BUSINESS_RULES.md) | Household money rules that must not be broken |
| [SECURITY_AND_DATA_ARCHITECTURE.md](SECURITY_AND_DATA_ARCHITECTURE.md) | Local encryption, backups, and remaining security work |
| [PRODUCT_ROADMAP.md](PRODUCT_ROADMAP.md) | Milestones, status, dependencies, and acceptance criteria |

## Product promise

Help every household understand where its money stands, what is already committed, and how to manage safely until the next salary.

Day One Budget is an offline-first household financial planner. It is not only an expense list. The implemented core is one shared household ledger with independent salary cycles for each earner.

## Who it is for

- One application for the household.
- More than one earner, each with their own salary date, amount, and cycle length.
- Other household members, with configurable permissions.
- Roles are `AppRole.earner` and `AppRole.householdMember` in `lib/features/family_permissions/domain/family_access.dart`. Permissions are not derived from gender.

## Experience the product aims for

| Experience | Status |
|---|---|
| Shared household ledger | Implemented |
| Separate salary cycles per earner | Implemented (monthly, weekly, biweekly) |
| Permissioned salary, expenses, requests, inventory, and scan | Implemented |
| Local sign-in, household create/join, member PIN | Implemented locally. `AppConfig.useMockData` is true, so the running app does not call a server |
| English and Urdu copy | Implemented in `lib/core/l10n/app_strings.dart` |
| Light and dark theme | Implemented |
| Android and iOS as the product targets | Declared in `pubspec.yaml`. Android debug launch on SM A366B was done on 9 December 2026. iOS has not been run in this documentation pass |
| Premium fintech visual system | Partially implemented: Material theme, cards, and charts exist. A full design system is not a separate documented spec |
| Financial runway until the next salary | Planned. See below |
| AI recommendations from a model | Planned. The current assistant is a local scripted reply |
| Cloud sync and multi-device accounts | Planned. API client types exist and are unused while mock data is on |

## Differentiation

These are product positions, not claims that no other app can do them.

1. Independent salary cycles attached to one household ledger.
2. Household cash calculated once, not by adding each earner's leftover balance.
3. A planned financial runway until the next salary, including delay and survival estimates.
4. Offline-first storage, with optional SQLCipher on Android, iOS, and macOS.
5. A future assistant that explains the household books. The current assistant does not call a model.

Competitor comparisons are research notes until they are checked against current products.

## Financial runway (planned)

The next major planning feature is **how much money is available until the next salary**. It is specified in [PRODUCT_ROADMAP.md](PRODUCT_ROADMAP.md) under Milestone 3 and must follow [FINANCIAL_BUSINESS_RULES.md](FINANCIAL_BUSINESS_RULES.md).

It includes, all still planned:

- Next salary overview for each earner and the next household salary event.
- Upcoming and overdue commitments without double counting.
- Available money versus committed money, with expected salary shown separately from confirmed cash.
- A daily spending suggestion when the balance is known.
- A salary-delay simulator (3, 7, 15 days, or a custom delay).
- A household survival estimate with explicit assumptions.

No runway screen, route, or calculator exists in `lib/` today. The dashboard shows the current `HouseholdCashFlow`, which is an input to runway, not the runway itself.

## Current release facts

- Application version: `1.0.0+1` (`pubspec.yaml`, `AppConfig.version`).
- Database schema version: 7 (`HouseholdDatabase.schemaVersion`).
- Last full `flutter test` recorded in this work: 287 passed on 9 December 2026. `integration_test/` is not part of that count.
- Active configuration: `AppConfig.development` with `useMockData: true` and `apiBaseUrl: http://localhost:8080`.

## How to use this documentation

- Before changing money math, read the financial rules.
- Before changing storage or backups, read the security document.
- Before starting a feature, check the roadmap status. Do not treat a roadmap item as shipped.
- After a feature lands, update Current Status and the roadmap in the same change.
