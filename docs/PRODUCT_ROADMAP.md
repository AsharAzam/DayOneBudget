# Product roadmap

Last documentation update: 9 December 2026.

Status values: completed, in progress, pending, blocked.

Do not treat a pending item as shipped. Current behavior is in [PROJECT_CURRENT_STATUS.md](PROJECT_CURRENT_STATUS.md). Money rules are in [FINANCIAL_BUSINESS_RULES.md](FINANCIAL_BUSINESS_RULES.md).

Suggested order is the milestone order below. Later milestones depend on the household ledger and permissions that Milestone 1 already has.

## Milestone 1 — Offline-first foundation and data security

**Status:** core implementation completed. Device verification of SQLCipher is pending.

| Item | Status | Depends on | Acceptance |
|---|---|---|---|
| App shell, Riverpod, GoRouter, feature folders | Completed | — | Routes in `route_paths.dart` resolve and the guard sends signed-out users to auth |
| Household, members, permissions | Completed | Auth local store | Presets and `PermissionPolicy` match the tests |
| Independent salary cycles and shared ledger | Completed | Household | Cash flow matches the financial rules |
| Recurring expenses, revisions, startup reconciliation | Completed | Ledger | Paid items are not double counted. Reconciliation failure does not wipe data |
| Local notifications | Completed | Recurring data | Preferences persist. Tests in `device_reminder_test.dart` pass |
| Offline SQLite schema 7 | Completed | — | Reopen keeps the household. Schema version stays 7 |
| Local backup, restore, FBA1 | Completed | SQLite | Wrong passphrase and damaged tag do not replace the live file |
| Optional SQLCipher and recovery plan | Completed in code | Secure storage | Windows recovery tests pass. Device probe still required |
| Task 5.2.1 real-device SQLCipher verification | Pending | A device build | `integration_test/sqlcipher_device_test.dart` passes on Android, and on iOS or macOS when those hosts exist |

## Milestone 2 — Security completion

**Status:** password and PIN hashing from Task 5.3 are in the local accounts. A production review of the rest of this milestone is still open.

Task 5.3 replaces `SecretHash` for passwords and PINs. Session tokens still use `SecretHash`.

| Item | Status | Depends on | Acceptance |
|---|---|---|---|
| Password hashing with a slow, standard KDF | Completed | Milestone 1 accounts | Argon2id, 19 MiB, 2 iterations, parallelism 1. The raw password is not stored |
| Migrate existing password and PIN digests | Completed | New hash | A correct old digest signs in and is stored as Argon2id or `pin1`. A failed save keeps the old digest |
| Login and password reset stay compatible | Completed | Migration | Reset writes Argon2id. Unknown email and a wrong password share one error |
| Regression suite | Completed | Above | `test/password_hash_test.dart`. Schema version stays 7 |

## Milestone 3 — Intelligent financial planning

**Status:** pending. None of the runway screens exist.

Task 6.0 is Financial Runway. It answers how much money is available until the next salary. Formulas must follow the financial rules. Expected salary is never added into confirmed cash.

### A. Next salary overview — planned

- Next expected salary date, days remaining, earner name, and expected amount for each earner.
- The next household salary event across earners.
- Hidden when the member lacks `canViewSalaryPlan`.

**Acceptance:** dates come from `EarnerSalaryConfig` and the cycle calculator. Two earners with different pay days both appear. A member without salary permission sees no amounts.

### B. Upcoming commitments — planned

- Recurring bills and unpaid occurrences that `countsAsCommitment`.
- Outstanding one-time obligations from unused allocation and scheduled-purchase remainders.
- Due date, amount, overdue versus upcoming.
- No double count of a paid occurrence or of a partially spent plan.

**Acceptance:** a paid occurrence appears only as cash already spent. A plan with part spent shows only the remainder.

### C. Available versus committed money — planned

- Current household cash from `HouseholdCashFlow`.
- Outstanding reservations and unpaid commitments.
- Available money.
- Projected salary shown beside cash, not inside it.
- Null opening balance stays unknown.

**Acceptance:** the numbers match `closingBalance` and `availableAfterReservations` for the same range and currency.

### D. Daily safe spending — planned

- Discretionary pool = available money, when known.
- Optional emergency reserve, subtracted before the daily figure.
- Daily recommendation = remaining discretionary pool / days until the next relevant salary event, using whole currency units and a documented rounding rule.
- Breakdown lists opening, confirmed income, cash out, reservations, unpaid commitments, reserve, and days.
- If available money is null, the daily figure is withheld.

**Acceptance:** zero opening balance still produces a number. Null opening balance does not. The reserve cannot be larger than available money without an explicit warning.

### E. Salary delay simulator — planned

- Presets of 3, 7, and 15 days, plus a custom delay.
- Commitments that fall due during the extra days are added once.
- Revised projected balance is shown separately from the books. The simulator does not write payments or expenses.

**Acceptance:** delaying does not change SQLite. Extending the window does not recount bills already inside the original range.

### F. Household survival runway — planned

- An essential spending baseline, either configured or taken from a documented historical window of essential categories.
- Estimated days = available money / daily essential baseline, only when both are known and the baseline is greater than zero.
- The screen states the assumption: which categories, which window, and that income during the window is not assumed unless the user includes the next salary explicitly.

**Acceptance:** the estimate is labeled as a model. Missing baseline or missing balance yields no day count.

### G. Permissions — planned

- Salary lines follow `canViewSalaryPlan`.
- Expense lines follow the expense visibility already used by history and reports.
- Approval and edit actions follow `PermissionPolicy`. Runway is read-only in the first version.

### Further planning items — planned

| Item | Status | Depends on | Acceptance |
|---|---|---|---|
| Carry-forward balance | Pending | Opening balance rules | Carry-forward writes a new opening only through `setOpeningBalance` semantics. Zero stays zero |
| Actual versus planned spending | Pending | Expenses and allocations | Planned and actual are separate totals |
| Savings goals | Pending | Savings contributions | A goal is not the same as `savingsOut` |
| Purchase scheduler improvements | Pending | Existing scheduler | Current scheduler remains the source of reservations |
| Emergency expense planning | Pending | Survival runway | An emergency item is a scenario, not a posted expense, until the user records one |

## Milestone 4 — AI financial assistant

**Status:** pending. A local keyword assistant is already on `/assistant` and is not this milestone.

| Item | Status | Depends on | Acceptance |
|---|---|---|---|
| Spending pattern analysis | Pending | Ledger history | Findings cite stored expenses. No invented transactions |
| Budget recommendations | Pending | Runway or ledger | Recommendations respect permissions and currency |
| Overspending prediction | Pending | History | The assumption and the window are visible |
| Household finance conversation | Pending | Above | Replies do not bypass `canViewSalaryPlan` |
| Remote model endpoint | Pending | Milestone 5, or an explicit local-only decision | `RemoteAiRepository` is unused while `useMockData` is true |

`AiReplyComposer` may stay as an offline fallback. It is not the assistant described here.

## Milestone 5 — Backend and cloud synchronization

**Status:** pending. `ApiClient`, `ApiEndpoints`, and remote repository classes are stubs relative to the running app.

| Item | Status | Depends on | Acceptance |
|---|---|---|---|
| Spring Boot API and MySQL | Pending | Product decision on hosting | Auth and household APIs match the local models |
| Authentication APIs | Pending | Milestone 2 hashing decision | Tokens stay in secure storage. The database stores digests only |
| Household APIs | Pending | API | Create, join, and invite work off one device |
| Multi-device sync and conflicts | Pending | APIs and schema map | A conflict does not duplicate a household expense or a salary payment |
| Remote notifications | Pending | Sync | Local reminders still work offline |
| Secure cloud storage | Pending | Security review | Cloud copies do not weaken the device-key or backup-passphrase rules |

`AppConfig.development` stays on mock data until an API is actually available. The comment in `app_config.dart` already says that.

## Milestone 6 — Production readiness

**Status:** pending.

| Item | Status | Depends on | Acceptance |
|---|---|---|---|
| Security audit | Pending | Milestones 1 and 2 | Findings are filed. Unverified platforms stay labeled unverified |
| Performance | Pending | Feature freeze for the release | Scroll and startup stay usable on mid-range Android and iOS |
| Android and iOS device testing | Pending | Release build | Critical flows pass on at least one phone per OS. SQLCipher probe is included if encryption ships on |
| Localization | In progress for English and Urdu copy | — | New runway strings exist in both languages before release |
| Accessibility | Pending | UI freeze | Text scale and contrast checked on home, planner, and runway |
| Store listing and release test | Pending | Above | Version in `pubspec.yaml` matches the build that was tested |

## Positioning reminder

The product is a household planner with independent pay cycles and one ledger. Runway, delay planning, and a real assistant are the next reasons to choose it. They are not in the build yet.
