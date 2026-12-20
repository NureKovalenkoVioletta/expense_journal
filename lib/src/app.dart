import 'expense.dart';
import 'expense_data.dart';
import 'expense_processing.dart';

/// Запускає застосунок: виводить звіт за коректними витратами журналу
void runApp() {
  final expenses = rawExpenses
      .map(Expense.tryParse)
      .nonNulls
      .where((expense) => validateExpense(expense).isEmpty)
      .toList();
  print(buildReport(expenses));
}
