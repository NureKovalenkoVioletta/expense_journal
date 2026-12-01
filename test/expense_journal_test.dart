import 'package:expense_journal/expense_data.dart';
import 'package:expense_journal/expense_journal.dart';
import 'package:test/test.dart';

final Expense groceries = Expense.fromCsv(rawExpenses[0]);
final Expense metro = Expense.fromCsv(rawExpenses[1]);
final Expense cafe = Expense.fromCsv(rawExpenses[2]);

Matcher isEvent(ExpenseChange change, Expense expense) => isA<ExpenseEvent>()
    .having((event) => event.change, 'change', change)
    .having((event) => event.expense, 'expense', expense);

void main() {
  group('AsyncRepository', () {
    late AsyncRepository<Expense> repository;

    setUp(() {
      repository = AsyncRepository<Expense>();
    });

    test('load повертає збережену витрату', () async {
      await repository.save(groceries);
      expect(await repository.load(groceries.id), groceries);
    });

    test('load повертає null для відсутнього ідентифікатора', () async {
      expect(await repository.load(groceries.id), isNull);
    });

    test('delete видаляє витрату лише один раз', () async {
      await repository.save(groceries);
      expect(await repository.delete(groceries.id), isTrue);
      expect(await repository.delete(groceries.id), isFalse);
      expect(await repository.load(groceries.id), isNull);
    });

    test('watchAll видає збережені витрати в порядку збереження', () async {
      await repository.save(groceries);
      await repository.save(metro);
      await expectLater(
        repository.watchAll(),
        emitsInOrder([groceries, metro, emitsDone]),
      );
    });
  });

  group('Потоки подій і помилки', () {
    late ExpenseEventSource source;

    setUp(() {
      source = ExpenseEventSource();
    });

    test('fetchRate завершується помилкою для непідтримуваної валюти', () {
      expect(fetchRate('GBP'), throwsA(isA<UnsupportedError>()));
    });

    test('події надходять у порядку додавання', () async {
      source
        ..emitAdded(groceries)
        ..emitAdded(metro)
        ..emitRemoved(groceries);
      final closed = source.close();
      await expectLater(
        source.events,
        emitsInOrder([
          isEvent(ExpenseChange.added, groceries),
          isEvent(ExpenseChange.added, metro),
          isEvent(ExpenseChange.removed, groceries),
          emitsDone,
        ]),
      );
      await closed;
    });

    test('помилка посеред потоку не губить наступні події', () async {
      source
        ..emitAdded(groceries)
        ..emitError(StateError('збій'))
        ..emitAdded(metro);
      final closed = source.close();
      await expectLater(
        source.events,
        emitsInOrder([
          isEvent(ExpenseChange.added, groceries),
          emitsError(isA<StateError>()),
          isEvent(ExpenseChange.added, metro),
          emitsDone,
        ]),
      );
      await closed;
    });

    test('largeAdditions бере лише перші великі додавання', () async {
      source
        ..emitAdded(groceries)
        ..emitAdded(metro)
        ..emitAdded(cafe);
      final closed = source.close();
      await expectLater(
        largeAdditions(source.events, 1),
        emitsInOrder(['$groceries', emitsDone]),
      );
      await closed;
    });
  });
}
