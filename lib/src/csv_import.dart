import 'dart:convert';
import 'dart:io';

import 'expense.dart';
import 'expense_processing.dart';

/// Читає файл CSV [path] порядково; для некоректного рядка потік видає `null`
Stream<Expense?> readCsvExpenses(String path) =>
    File(path)
        .openRead()
        .transform(utf8.decoder)
        .transform(const LineSplitter())
        .map(_parseValid);

Expense? _parseValid(String line) {
  final expense = Expense.tryParse(line);
  return expense != null && validateExpense(expense).isEmpty ? expense : null;
}
