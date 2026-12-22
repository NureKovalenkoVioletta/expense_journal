import 'dart:async';

import 'expense.dart';

/// Вид зміни в журналі витрат
enum ExpenseChange {
  /// Витрату додано до журналу
  added('додано'),

  /// Витрату видалено з журналу
  removed('видалено');

  /// Назва зміни для виведення
  final String label;

  const ExpenseChange(this.label);
}

/// Подія журналу витрат
class const ExpenseEvent(
  /// Що сталося з витратою
  final ExpenseChange change,

  /// Витрата, якої стосується подія
  final Expense expense,
) {
  /// Створює подію [change] для витрати [expense]
  this;

  @override
  String toString() => '${change.label}: $expense';
}

/// Джерело подій журналу витрат на основі [StreamController]
class ExpenseEventSource {
  final StreamController<ExpenseEvent> _controller = StreamController();

  /// Потік подій журналу
  Stream<ExpenseEvent> get events => _controller.stream;

  /// Повідомляє, що витрату [expense] додано
  void emitAdded(Expense expense) =>
      _controller.add(ExpenseEvent(ExpenseChange.added, expense));

  /// Повідомляє, що витрату [expense] видалено
  void emitRemoved(Expense expense) =>
      _controller.add(ExpenseEvent(ExpenseChange.removed, expense));

  /// Передає в потік помилку [error] замість чергової події
  void emitError(Object error) => _controller.addError(error);

  /// Закриває потік: після цього нових подій не буде
  Future<void> close() => _controller.close();
}
