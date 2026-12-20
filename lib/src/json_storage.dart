import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;

import 'expense.dart';

/// Шлях до файлу з витратами за замовчуванням
final String defaultDataPath = p.join('data', 'expenses.json');

/// Сховище витрат у файлі формату JSON
class JsonExpenseStorage {
  /// Шлях до файлу з витратами
  final String path;

  /// Створює сховище у файлі [path]
  const JsonExpenseStorage(this.path);

  /// Завантажує витрати з файлу; якщо файлу ще немає, повертає порожній список
  Future<List<Expense>> load() async {
    final file = File(path);
    if (!await file.exists()) return [];
    final Object? decoded = jsonDecode(await file.readAsString());
    if (decoded is! List<Object?>) {
      throw const FormatException('Файл витрат має містити список');
    }
    return [
      for (final item in decoded)
        if (item is Map<String, Object?>)
          Expense.fromJson(item)
        else
          throw const FormatException('Запис витрати має бути об’єктом'),
    ];
  }

  /// Зберігає [expenses] у файл, створюючи каталог за потреби
  Future<void> save(List<Expense> expenses) async {
    final file = File(path);
    await file.parent.create(recursive: true);
    const encoder = JsonEncoder.withIndent('  ');
    final items = expenses.map((expense) => expense.toJson()).toList();
    await file.writeAsString('${encoder.convert(items)}\n');
  }
}
