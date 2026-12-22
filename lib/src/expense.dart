import 'dart:convert';

import 'currency.dart';
import 'payment.dart';
import 'repository.dart';

/// Дата, відносно якої визначається вік запису
final DateTime referenceDate = DateTime(2026, 11, 1);

/// Кількість знаків після коми у виведених сумах
const int amountFractionDigits = 2;

/// Роздільник полів у вхідному рядку
const String fieldSeparator = ';';

/// Кількість полів у коректному рядку
const int expenseFieldCount = 6;

const int _fnvOffsetBasis = 0x811c9dc5;
const int _fnvPrime = 0x01000193;
const int _uint32Mask = 0xffffffff;
const int _hexRadix = 16;
const int _idLength = 8;

/// Запис про одну витрату
class const Expense({
  /// Дата витрати
  required final DateTime date,

  /// Категорія витрати
  required final String category,

  /// Сума у валюті [currency]
  required final double amount,

  /// Код валюти
  required final String currency,

  /// Спосіб оплати: `cash`, `card:` з номером картки або `transfer:` з IBAN
  required final String payment,

  /// Довільна примітка
  required final String note,
}) implements Identifiable {
  /// Створює витрату із заданими полями
  this;

  /// Створює витрату з рядка журналу [line] або кидає [FormatException], якщо рядок пошкоджений
  factory Expense.fromCsv(String line) =>
      tryParse(line) ??
      (throw FormatException('Пошкоджений рядок журналу', line));

  /// Повертає збережений екземпляр для рядка [line], створюючи його лише під час першого виклику
  factory Expense.cached(String line) =>
      _cache.putIfAbsent(line, () => Expense.fromCsv(line));

  static final Map<String, Expense> _cache = {};

  /// Створює витрату з розібраного JSON або кидає [FormatException], якщо запис некоректний
  factory Expense.fromJson(Map<String, Object?> json) {
    try {
      return Expense(
        date: DateTime.parse(json['date'] as String),
        category: json['category'] as String,
        amount: (json['amount'] as num).toDouble(),
        currency: json['currency'] as String,
        payment: json['payment'] as String,
        note: json['note'] as String,
      );
    } on TypeError {
      throw const FormatException('Некоректне поле в записі витрати');
    }
  }

  /// Перетворює витрату на мапу, придатну для запису в JSON
  Map<String, Object?> toJson() => {
    'date': isoDate,
    'category': category,
    'amount': amount,
    'currency': currency,
    'payment': payment,
    'note': note,
  };

  /// Розбирає рядок журналу [line] або повертає `null`, якщо формат некоректний
  static Expense? tryParse(String line) {
    final parts = line.split(fieldSeparator);
    if (parts.length != expenseFieldCount) return null;

    final date = DateTime.tryParse(parts[0]);
    final amount = double.tryParse(parts[2]);
    if (date == null || amount == null) return null;

    return Expense(
      date: date,
      category: parts[1],
      amount: amount,
      currency: parts[3],
      payment: parts[4],
      note: parts[5],
    );
  }

  /// Сума витрати, перерахована в гривні
  double get amountInUah => knownCurrency?.toUah(amount) ?? amount;

  /// Валюта витрати або `null`, якщо журнал її не підтримує
  Currency? get knownCurrency => Currency.tryParse(currency);

  /// Вік витрати в днях відносно [referenceDate]
  int get ageInDays => referenceDate.difference(date).inDays;

  /// Розпізнаний спосіб оплати або `null`, якщо формат невідомий
  Payment? get paymentMethod => Payment.tryParse(payment);

  /// Чи оплачено витрату карткою
  bool get isCardPayment => paymentMethod is CardPayment;

  @override
  bool operator ==(Object other) =>
      other is Expense &&
      date == other.date &&
      category == other.category &&
      amount == other.amount &&
      currency == other.currency &&
      payment == other.payment &&
      note == other.note;

  @override
  int get hashCode =>
      Object.hash(date, category, amount, currency, payment, note);

  /// Дата витрати у форматі РРРР-ММ-ДД
  String get isoDate => date.toIso8601String().split('T').first;

  /// Короткий код витрати – хеш FNV-1a усіх її полів
  @override
  String get id => utf8
      .encode(jsonEncode(toJson()))
      .fold(
        _fnvOffsetBasis,
        (hash, byte) => ((hash ^ byte) * _fnvPrime) & _uint32Mask,
      )
      .toRadixString(_hexRadix)
      .padLeft(_idLength, '0');

  @override
  String toString() =>
      '$isoDate $category: '
      '${amountInUah.toStringAsFixed(amountFractionDigits)} UAH';
}

/// Підсумкові обчислення для колекції витрат
extension ExpenseTotals on Iterable<Expense> {
  /// Загальна сума витрат у гривнях
  double get totalUah =>
      map((expense) => expense.amountInUah)
          .fold(0, (sum, amount) => sum + amount);
}
