import 'package:args/command_runner.dart';

import 'expense.dart';
import 'expense_processing.dart';

const String _categoryOption = 'category';
const String _sortOption = 'sort';
const String _limitOption = 'limit';
const String _descendingFlag = 'descending';
const String _byOption = 'by';

const String _sortByDate = 'date';
const String _sortByAmount = 'amount';
const String _byCategory = 'category';
const String _byPayment = 'payment';

/// Команда `list`: виводить витрати з фільтром, сортуванням і обмеженням кількості
class ListCommand extends Command<String> {
  final List<Expense> _expenses;

  /// Створює команду для перегляду [_expenses]
  ListCommand(this._expenses) {
    argParser
      ..addOption(_categoryOption, abbr: 'c', help: 'Лише витрати категорії')
      ..addOption(
        _sortOption,
        abbr: 's',
        help: 'Поле сортування',
        allowed: [_sortByDate, _sortByAmount],
        defaultsTo: _sortByDate,
      )
      ..addOption(_limitOption, abbr: 'n', help: 'Найбільша кількість витрат')
      ..addFlag(
        _descendingFlag,
        abbr: 'd',
        help: 'Сортувати за спаданням',
        negatable: false,
      );
  }

  @override
  String get name => 'list';

  @override
  String get description => 'Показати витрати';

  @override
  String run() {
    final category = argResults?.option(_categoryOption);
    final descending = argResults?.flag(_descendingFlag) ?? false;
    final filtered = category == null
        ? _expenses
        : _expenses.where(isInCategory(category));
    final sorted = argResults?.option(_sortOption) == _sortByAmount
        ? sortByAmount(filtered, descending: descending)
        : sortByDate(filtered, descending: descending);
    final selected = sorted.take(_parseLimit() ?? sorted.length);
    return selected.isEmpty ? 'Витрат не знайдено' : selected.join('\n');
  }

  int? _parseLimit() {
    final text = argResults?.option(_limitOption);
    if (text == null) return null;
    final limit = int.tryParse(text);
    if (limit == null || limit <= 0) {
      usageException('Опція --$_limitOption має бути додатним цілим числом');
    }
    return limit;
  }
}

/// Команда `report`: виводить суми витрат у гривнях за групами
class ReportCommand extends Command<String> {
  final List<Expense> _expenses;

  /// Створює команду для звіту за [_expenses]
  ReportCommand(this._expenses) {
    argParser.addOption(
      _byOption,
      abbr: 'b',
      help: 'Ознака групування',
      allowed: [_byCategory, _byPayment],
      defaultsTo: _byCategory,
    );
  }

  @override
  String get name => 'report';

  @override
  String get description => 'Показати суми за групами';

  @override
  String run() {
    final groups = argResults?.option(_byOption) == _byPayment
        ? groupByPaymentKind(_expenses)
        : groupByCategory(_expenses);
    final totals = totalByGroupUah(groups).entries.map(
      (group) =>
          '${group.key}: ${group.value.toStringAsFixed(amountFractionDigits)} UAH',
    );
    final total = _expenses.totalUah.toStringAsFixed(amountFractionDigits);
    return [...totals, 'Разом: $total UAH'].join('\n');
  }
}
