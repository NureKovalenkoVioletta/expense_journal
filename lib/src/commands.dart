import 'package:args/command_runner.dart';
import 'package:http/http.dart' as http;

import 'csv_import.dart';
import 'currency.dart';
import 'expense.dart';
import 'expense_processing.dart';
import 'json_storage.dart';
import 'nbu_client.dart';
import 'payment.dart';

/// Назва глобальної опції зі шляхом до файлу витрат
const String fileOption = 'file';

const String _categoryOption = 'category';
const String _sortOption = 'sort';
const String _limitOption = 'limit';
const String _descendingFlag = 'descending';
const String _byOption = 'by';
const String _amountOption = 'amount';
const String _currencyOption = 'currency';
const String _paymentOption = 'payment';
const String _dateOption = 'date';
const String _noteOption = 'note';
const String _dryRunFlag = 'dry-run';
const String _urlOption = 'url';

const String _sortByDate = 'date';
const String _sortByAmount = 'amount';
const String _byCategory = 'category';
const String _byPayment = 'payment';

/// Базова команда, що працює з файлом витрат
abstract class ExpenseCommand extends Command<String> {
  /// Сховище у файлі, заданому глобальною опцією [fileOption]
  JsonExpenseStorage get storage =>
      JsonExpenseStorage(globalResults?.option(fileOption) ?? defaultDataPath);
}

/// Команда `list`: виводить витрати з фільтром, сортуванням і обмеженням кількості
class ListCommand extends ExpenseCommand {
  /// Створює команду з опціями фільтра, сортування й кількості
  ListCommand() {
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
  Future<String> run() async {
    final limit = _parseLimit();
    final expenses = await storage.load();
    final category = argResults?.option(_categoryOption);
    final descending = argResults?.flag(_descendingFlag) ?? false;
    final filtered = category == null
        ? expenses
        : expenses.where(isInCategory(category));
    final sorted = argResults?.option(_sortOption) == _sortByAmount
        ? sortByAmount(filtered, descending: descending)
        : sortByDate(filtered, descending: descending);
    final selected = sorted.take(limit ?? sorted.length);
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
class ReportCommand extends ExpenseCommand {
  /// Створює команду з опцією ознаки групування
  ReportCommand() {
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
  Future<String> run() async {
    final expenses = await storage.load();
    final groups = argResults?.option(_byOption) == _byPayment
        ? groupByPaymentKind(expenses)
        : groupByCategory(expenses);
    final totals = totalByGroupUah(groups).entries.map(
      (group) =>
          '${group.key}: ${group.value.toStringAsFixed(amountFractionDigits)} UAH',
    );
    final total = expenses.totalUah.toStringAsFixed(amountFractionDigits);
    return [...totals, 'Разом: $total UAH'].join('\n');
  }
}

/// Команда `add`: додає витрату до файлу
class AddCommand extends ExpenseCommand {
  /// Створює команду з опціями полів витрати
  AddCommand() {
    argParser
      ..addOption(_categoryOption, abbr: 'c', help: 'Категорія (обов’язкова)')
      ..addOption(_amountOption, abbr: 'a', help: 'Сума (обов’язкова)')
      ..addOption(
        _currencyOption,
        help: 'Валюта',
        allowed: Currency.values.map((currency) => currency.code),
        defaultsTo: Currency.uah.code,
      )
      ..addOption(
        _paymentOption,
        abbr: 'p',
        help: 'Спосіб оплати: cash, card:<16 цифр> або transfer:<IBAN>',
        defaultsTo: cashPayment,
      )
      ..addOption(_dateOption, help: 'Дата РРРР-ММ-ДД (типово сьогодні)')
      ..addOption(_noteOption, help: 'Примітка', defaultsTo: '');
  }

  @override
  String get name => 'add';

  @override
  String get description => 'Додати витрату';

  @override
  Future<String> run() async {
    final expense = _parseExpense();
    final violations = validateExpense(expense);
    if (violations.isNotEmpty) usageException(violations.join(', '));
    await storage.save([...await storage.load(), expense]);
    return 'Додано: $expense';
  }

  Expense _parseExpense() {
    final amount = double.tryParse(_option(_amountOption));
    if (amount == null || !amount.isFinite) {
      usageException('Сума має бути числом');
    }
    final dateText = argResults?.option(_dateOption);
    final date = dateText == null
        ? DateTime.now()
        : DateTime.tryParse(dateText);
    if (date == null) usageException('Дата має бути у форматі РРРР-ММ-ДД');
    return Expense(
      date: date,
      category: _option(_categoryOption),
      amount: amount,
      currency: _option(_currencyOption),
      payment: _option(_paymentOption),
      note: _option(_noteOption),
    );
  }

  String _option(String name) =>
      argResults?.option(name) ??
      usageException('Не задано обов’язкову опцію --$name');
}

/// Команда `import`: додає до файлу витрати з текстового файлу CSV
class ImportCommand extends ExpenseCommand {
  /// Створює команду з прапорцем перевірки без збереження
  ImportCommand() {
    argParser.addFlag(
      _dryRunFlag,
      help: 'Лише перевірити файл, нічого не зберігаючи',
      negatable: false,
    );
  }

  @override
  String get name => 'import';

  @override
  String get description => 'Додати витрати з файлу CSV';

  @override
  String get invocation => 'expense_journal import <файл.csv>';

  @override
  Future<String> run() async {
    final paths = argResults?.rest ?? const [];
    if (paths.length != 1) usageException('Потрібно вказати один файл CSV');
    final isDryRun = argResults?.flag(_dryRunFlag) ?? false;
    final imported = <Expense>[];
    var accepted = 0;
    var skipped = 0;
    await for (final expense in readCsvExpenses(paths.single)) {
      if (expense == null) {
        skipped++;
        continue;
      }
      accepted++;
      if (!isDryRun) imported.add(expense);
    }
    if (!isDryRun) await storage.save([...await storage.load(), ...imported]);
    return '${isDryRun ? 'Коректних' : 'Імпортовано'}: $accepted, '
        'пропущено: $skipped';
  }
}

/// Команда `rates`: порівнює офіційні курси НБУ з курсами журналу
class RatesCommand extends Command<String> {
  /// Створює команду з опцією адреси API
  RatesCommand() {
    argParser.addOption(
      _urlOption,
      help: 'Адреса API курсів',
      defaultsTo: '$nbuRatesUri',
    );
  }

  @override
  String get name => 'rates';

  @override
  String get description => 'Показати курси НБУ для валют журналу';

  @override
  Future<String> run() async {
    final client = http.Client();
    try {
      final uri = Uri.tryParse(argResults?.option(_urlOption) ?? '');
      if (uri == null) usageException('Некоректна адреса API');
      final rates = await NbuRatesClient(client, uri: uri).fetchRates();
      return [
        for (final rate in rates)
          if (Currency.tryParse(rate.code) case final currency?)
            '${rate.code}: НБУ ${rate.uahRate} на ${rate.date}, '
                'у журналі ${currency.uahRate}',
      ].join('\n');
    } finally {
      client.close();
    }
  }
}
