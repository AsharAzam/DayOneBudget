import 'package:day_one_budget/core/format/format.dart';

enum ExpenseCategory {
  groceries,
  household,
  utilities,
  education,
  health,
  transport,
  rent,
  shopping,
  entertainment,
  other;

  String get englishLabel => switch (this) {
        ExpenseCategory.groceries => 'Groceries',
        ExpenseCategory.household => 'Household',
        ExpenseCategory.utilities => 'Utilities',
        ExpenseCategory.education => 'Education',
        ExpenseCategory.health => 'Health',
        ExpenseCategory.transport => 'Transport',
        ExpenseCategory.rent => 'Rent',
        ExpenseCategory.shopping => 'Shopping',
        ExpenseCategory.entertainment => 'Entertainment',
        ExpenseCategory.other => 'Other',
      };

  String get englishShort => switch (this) {
        ExpenseCategory.groceries => 'Food',
        ExpenseCategory.household => 'Home',
        ExpenseCategory.utilities => 'Utils',
        ExpenseCategory.education => 'Edu',
        ExpenseCategory.health => 'Health',
        ExpenseCategory.transport => 'Trip',
        ExpenseCategory.rent => 'Rent',
        ExpenseCategory.shopping => 'Shop',
        ExpenseCategory.entertainment => 'Fun',
        ExpenseCategory.other => 'Other',
      };

  String toJson() => name;

  static ExpenseCategory fromJson(Object? json) => enumByName(values, json);
}
