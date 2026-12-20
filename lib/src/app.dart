import 'package:args/command_runner.dart';

import 'commands.dart';
import 'expense.dart';
import 'expense_data.dart';
import 'expense_processing.dart';

/// Створює розбирач команд застосунку для витрат [expenses]
CommandRunner<String> buildRunner(List<Expense> expenses) =>
    CommandRunner('expense_journal', 'Журнал особистих витрат')
      ..addCommand(ListCommand(expenses))
      ..addCommand(ReportCommand(expenses));

/// Запускає застосунок з аргументами командного рядка [arguments]
Future<void> runApp(List<String> arguments) async {
  final expenses = rawExpenses
      .map(Expense.tryParse)
      .nonNulls
      .where((expense) => validateExpense(expense).isEmpty)
      .toList();
  final output = await buildRunner(expenses).run(arguments);
  if (output != null) print(output);
}
