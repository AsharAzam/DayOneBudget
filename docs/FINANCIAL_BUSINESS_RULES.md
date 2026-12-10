# Financial business rules

Last documentation update: 9 December 2026.

These rules are already enforced by `HouseholdCashFlow` and `IndependentSalaryRepository` unless a line says otherwise. Future features, including Financial Runway, must follow them. Schema version stays 7 until a separate migration task changes it.

Source of the household formula: `lib/features/salary_planner/domain/earner_cycle.dart` (`HouseholdCashFlow`) and `cashFlow` in `lib/features/salary_planner/data/independent_salary_repository.dart`.

## Cycles and the household ledger

1. Every earner has an independent salary cycle. Monthly, weekly, and biweekly frequencies exist (`SalaryFrequency`).
2. Earners may be paid on different dates. Monthly cycles use a salary day. Weekly and biweekly cycles use an anchor date.
3. A household expense is one `ActualExpense` on the household ledger. It is not copied onto each earner cycle.
4. Household cash is `HouseholdCashFlow` for a date range. It is not the sum of earner flexible balances.
5. Frozen cycles stay as stored. When `frozenAt` is already set, a later salary confirmation does not replace that cycle row. `cycle_recurring_snapshots` keep the recurring picture that belonged to the cycle. `HouseholdDatabase` does not invent new cycle ids for stored rows.

## Income

6. Confirmed salary income is the sum of `SalaryPayment` rows with status confirmed, inside the range, and in the household currency.
7. A salary payment whose currency differs from the household currency is rejected at confirmation time.
8. Confirmed other income is `OtherIncome` with status received, a received date inside the range, and the household currency.
9. Expected other income is excluded from confirmed cash.
10. Confirmed income = confirmed salary in + confirmed other income in. Expected salary is not added here.

## Commitments and spending

11. An unpaid recurring occurrence counts only when `countsAsCommitment` is true: not paid, not cancelled, and not `needsReview`.
12. A paid occurrence has `paidExpenseId` set. It is not also added as an unpaid commitment. The cash that left is the linked actual expense, once.
13. Allocations and scheduled purchases contribute only the unused estimate: estimated amount minus linked actual expenses. A remainder at or below zero adds nothing.
14. Scheduled-purchase remainders are included when the planned date is inside the range. Allocation remainders are included from the current allocation book without a second date filter in `cashFlow`.
15. Actual expenses in the range and currency are cash out. They are household records, counted once.
16. Savings contributions in the range and household currency are cash out (`savingsOut`). They are not confirmed income. A missing currency code counts as household currency (rule 25).

## Balances

17. Closing balance = opening balance + confirmed income − actual expenses − savings contributions.
18. If opening balance is null, closing balance is null.
19. Zero is a stored opening balance. It is not treated as unknown. `openingConfigured` is true when the value is non-null, including zero.
20. Available money (`availableAfterReservations`) = closing balance − outstanding reservations − unpaid commitments.
21. If closing balance is null, available money is null. The UI must not invent a zero.
22. An opening balance cannot be negative (`setOpeningBalance`).

## Currency

23. Cash flow skips salary payments, other income, actual expenses, and savings contributions whose `currencyCode` is not the household currency. Savings with no stored code are the exception in rule 25.
24. The app does not convert currencies. A mismatched salary cannot be added to the household currency.
25. Savings contributions follow the same household-currency rule as salary, other income, and expenses. A contribution is included only when its `currencyCode` is null or equals the household currency. Null means the row was saved before a currency was stored; `recordSavings` only wrote household-currency amounts. A different code is left unchanged and is not converted or added into the household total. The `savings_contributions` table has no currency column, so a reload still treats stored rows as household currency.

## Reconciliation

26. Recurring history revisions and startup reconciliation must keep existing occurrences and review flags. A failed reconciliation does not wipe the books or block the next launch.
27. Paying, cancelling, or marking an occurrence for review changes whether it counts. It must not create a second household expense for the same occurrence.

## What runway may add later

Financial Runway is not implemented. When it is built:

- Expected salary stays outside confirmed income and outside closing balance.
- Show it as a separate incoming figure.
- Do not add the same bill as both an unpaid occurrence and an actual expense.
- Do not add the same purchase as both a full estimate and the spent portion.
- If opening balance is null, runway totals that depend on available money stay unknown.
- A delay simulator may add commitments that fall due during the extra days. It may not recount commitments already inside the current range.
- Daily spending uses available money only after an optional reserve is subtracted, and only when available money is known.
- Salary figures follow `canViewSalaryPlan`. Expense detail follows `canManageExpenses` or the existing view rules on those screens. A member who cannot see salary must not receive salary amounts through runway.
