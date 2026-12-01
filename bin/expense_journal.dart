import 'dart:async';
import 'dart:isolate';

import 'package:expense_journal/expense_data.dart';
import 'package:expense_journal/expense_journal.dart';

const String _sectionLine = '----------------------------------------';

const int _previewCount = 3;

const String _foodCategory = 'Продукти';

const String _pharmacyCategory = 'Аптека';

const String _travelCategory = 'Подорожі';

const String _missingId = '2026-12-31/Подорожі';

const String _unsupportedCode = 'GBP';

const Duration _tickInterval = Duration(milliseconds: 10);

var _processedRecords = 0;

const String _syncErrorMessage = 'Не вдалося синхронізувати журнал';

const List<String> _codesWithUnsupported = ['USD', _unsupportedCode, 'EUR'];

void _printSection(String title) {
  print('');
  print(title);
  print(_sectionLine);
}

Stream<Expense> _tracedWatch(AsyncRepository<Expense> storage) async* {
  print('Тіло генератора почало виконання');
  yield* storage.watchAll();
}

ExpenseEventSource _sourceWithError(List<Expense> items) {
  final source = ExpenseEventSource()
    ..emitAdded(items[0])
    ..emitError(StateError(_syncErrorMessage))
    ..emitAdded(items[1]);
  unawaited(source.close());
  return source;
}

Future<void> main() async {
  final rejected = rawExpenses.where((line) => Expense.tryParse(line) == null);
  final parsedCount = rawExpenses.length - rejected.length;

  _printSection('Розбір рядків');
  print('Розібрано записів: $parsedCount з ${rawExpenses.length}');
  print('Пошкоджені рядки:');
  rejected.forEach(print);

  _printSection('Валідація записів');
  for (final expense in rawExpenses.map(Expense.tryParse).nonNulls) {
    final violations = validateExpense(expense);
    if (violations.isNotEmpty) {
      print('${expense.note}: ${violations.join(', ')}');
    }
  }

  final expenses = rawExpenses
      .map(Expense.tryParse)
      .nonNulls
      .where((expense) => validateExpense(expense).isEmpty)
      .toList();

  _printSection('Конвеєри обробки');
  print('Коректних записів: ${expenses.length}');
  print(
    'Оплачено карткою: '
    '${totalCardSpendingUah(expenses).toStringAsFixed(amountFractionDigits)} UAH',
  );
  print('Великі витрати (від $largeExpenseThresholdUah UAH):');
  describeLargeExpenses(expenses).forEach(print);
  final (:min, :max, :average) = amountStatsUah(expenses);
  print(
    'Мінімум: ${min.toStringAsFixed(amountFractionDigits)} UAH, '
    'максимум: ${max.toStringAsFixed(amountFractionDigits)} UAH, '
    'середнє: ${average.toStringAsFixed(amountFractionDigits)} UAH',
  );

  _printSection('Групування за категоріями');
  final totals = totalByGroupUah(groupByCategory(expenses));
  totals.forEach(
    (category, total) =>
        print('$category: ${total.toStringAsFixed(amountFractionDigits)} UAH'),
  );

  _printSection('Витрати за видами оплати');
  totalByGroupUah(groupByPaymentKind(expenses)).forEach(
    (kind, total) =>
        print('$kind: ${total.toStringAsFixed(amountFractionDigits)} UAH'),
  );

  _printSection('Валюти');
  for (final currency in Currency.values) {
    final inCurrency = expenses.where(
      (expense) => expense.knownCurrency == currency,
    );
    print(
      '${currency.code} (курс ${currency.uahRate}): '
      '${inCurrency.length} шт., '
      '${inCurrency.totalUah.toStringAsFixed(amountFractionDigits)} UAH',
    );
  }

  _printSection('Класи витрат');
  expenses
      .fold(
        <String, int>{},
        (counts, expense) => counts
          ..update(
            expenseClass(expense),
            (count) => count + 1,
            ifAbsent: () => 1,
          ),
      )
      .forEach((name, count) => print('$name: $count'));

  _printSection('Сортування');
  print('Найбільші за сумою:');
  sortByAmount(expenses, descending: true).take(_previewCount).forEach(print);
  print('Найраніші за датою:');
  sortByDate(expenses).take(_previewCount).forEach(print);

  _printSection('Звіт');
  print(buildReport(expenses));
  print('');
  print(
    buildReport(
      expenses,
      title: 'Найменші витрати',
      topCount: _previewCount,
      descending: false,
      separator: '; ',
    ),
  );

  _printSection('Замикання та пошук');
  final isFood = isInCategory(_foodCategory);
  print('Записів у категорії $_foodCategory: ${expenses.where(isFood).length}');
  for (final category in [_pharmacyCategory, _travelCategory]) {
    final found = expenses.where(isInCategory(category)).firstOrNull;
    print(
      'Перший запис у категорії $category: '
      '${found ?? 'не знайдено'}',
    );
  }

  _printSection('Маскування способів оплати');
  expenses
      .map((expense) => expense.payment)
      .toSet()
      .map(
        (payment) =>
            '$payment -> ${Payment.tryParse(payment)?.masked ?? payment}',
      )
      .forEach(print);

  _printSection('Конструктори');
  final line = rawExpenses.first;
  print(
    'fromCsv двічі – той самий об’єкт: '
    '${identical(Expense.fromCsv(line), Expense.fromCsv(line))}',
  );
  print(
    'cached двічі – той самий об’єкт: '
    '${identical(Expense.cached(line), Expense.cached(line))}',
  );

  _printSection('Порівняння за значенням');
  final first = Expense.fromCsv(line);
  final second = Expense.fromCsv(line);
  print('Однакові поля, той самий об’єкт: ${identical(first, second)}');
  print('Однакові поля, first == second: ${first == second}');
  print('Розмір Set з двох однакових витрат: ${{first, second}.length}');

  _printSection('Сховище');
  final repository = Repository<Expense>();
  expenses.forEach(repository.add);
  final firstId = expenses.first.id;
  print('Записів у сховищі: ${repository.length}');
  print('Пошук за id $firstId: ${repository.findById(firstId)}');
  print('Пошук за id $_missingId: ${repository.findById(_missingId)}');
  print(
    'Оплачено карткою: '
    '${repository.where((expense) => expense.isCardPayment).length} записів',
  );

  _printSection('Асинхронне сховище');
  final storage = AsyncRepository<Expense>();
  for (final expense in expenses.take(_previewCount)) {
    await storage.save(expense);
  }
  print('Збережено записів: ${storage.length}');
  final loaded = await storage.load(firstId);
  print('Завантажено за id $firstId: $loaded');
  print('Видалено $firstId: ${await storage.delete(firstId)}');
  print('Повторне завантаження $firstId: ${await storage.load(firstId)}');
  print('Записів після видалення: ${storage.length}');

  _printSection('Забутий await');
  final withoutAwait = AsyncRepository<Expense>();
  unawaited(withoutAwait.save(expenses.first));
  print('Без await, записів одразу після save: ${withoutAwait.length}');
  final withAwait = AsyncRepository<Expense>();
  await withAwait.save(expenses.first);
  print('З await, записів одразу після save: ${withAwait.length}');

  _printSection('Послідовно й одночасно');
  final codes = Currency.values.map((currency) => currency.code).toList();
  final stopwatch = Stopwatch()..start();
  for (final code in codes) {
    await fetchRate(code);
  }
  print('Послідовно: ${stopwatch.elapsedMilliseconds} мс');
  stopwatch.reset();
  await Future.wait(codes.map(fetchRate));
  print('Одночасно (Future.wait): ${stopwatch.elapsedMilliseconds} мс');

  _printSection('Помилка в групі операцій');
  try {
    await Future.wait(_codesWithUnsupported.map(fetchRate));
  } on UnsupportedError catch (error) {
    print('Future.wait: $error');
  }
  try {
    await _codesWithUnsupported.map(fetchRate).wait;
  } on ParallelWaitError<List<double?>, List<AsyncError?>> catch (error) {
    print('.wait, результати: ${error.values}');
    print(
      '.wait, помилки: '
      '${error.errors.map((asyncError) => asyncError?.error).toList()}',
    );
  }

  _printSection('Неспіймана асинхронна помилка');
  final zoneError = Completer<void>();
  runZonedGuarded(
    () {
      try {
        unawaited(fetchRate(_unsupportedCode));
        print('try завершився без помилки');
      } on UnsupportedError catch (error) {
        print('catch спіймав: $error');
      }
    },
    (error, stackTrace) {
      print('Зона отримала неспійману помилку: $error');
      zoneError.complete();
    },
  );
  await zoneError.future;

  _printSection('Генератор async*');
  await for (final expense in storage.watchAll()) {
    print('Отримано з потоку: $expense');
  }

  _printSection('Лінивість генератора');
  final lazyStream = _tracedWatch(storage);
  print('Потік створено, підписки ще немає');
  await Future<void>.delayed(storageDelay);
  print('Минуло ${storageDelay.inMilliseconds} мс, підписуємося');
  print('Отримано записів: ${await lazyStream.length}');

  _printSection('StreamController');
  final journal = ExpenseEventSource();
  journal.emitAdded(expenses[0]);
  journal.emitAdded(expenses[1]);
  journal.emitRemoved(expenses[0]);
  print('Додано 3 події, підписки ще немає');
  final closed = journal.close();
  await for (final event in journal.events) {
    print('Подія: $event');
  }
  await closed;

  _printSection('Підписка listen');
  final liveJournal = ExpenseEventSource();
  final subscription = liveJournal.events.listen(
    (event) => print('listen отримав: $event'),
  );
  liveJournal.emitAdded(expenses[2]);
  liveJournal.emitRemoved(expenses[2]);
  await Future<void>.delayed(Duration.zero);
  await subscription.cancel();
  print('Підписку скасовано');
  liveJournal.emitAdded(expenses[3]);
  print('Після скасування додано ще одну подію');
  await liveJournal.close();

  _printSection('Помилка посеред потоку');
  try {
    await for (final event in _sourceWithError(expenses).events) {
      print('await for: $event');
    }
  } on StateError catch (error) {
    print('await for зупинився на помилці: $error');
  }
  final listenDone = Completer<void>();
  final errorSubscription = _sourceWithError(expenses).events.listen(
    (event) => print('listen: $event'),
    onError: (Object error) => print('listen отримав помилку: $error'),
    onDone: listenDone.complete,
    cancelOnError: false,
  );
  await listenDone.future;
  await errorSubscription.cancel();

  _printSection('Одноразова й широкомовна підписка');
  final single = ExpenseEventSource();
  final firstListener = single.events.listen(print);
  try {
    single.events.listen(print);
  } on StateError catch (error) {
    print('Друга підписка на звичайний потік: $error');
  }
  await firstListener.cancel();
  await single.close();
  final shared = ExpenseEventSource();
  final broadcast = shared.events.asBroadcastStream();
  final listenerA = broadcast.listen((event) => print('Слухач 1: $event'));
  final listenerB = broadcast.listen((event) => print('Слухач 2: $event'));
  shared.emitAdded(expenses[4]);
  await Future<void>.delayed(Duration.zero);
  await listenerA.cancel();
  await listenerB.cancel();
  await shared.close();

  _printSection('Конвеєр потоку');
  final feed = ExpenseEventSource();
  for (final expense in expenses) {
    feed.emitAdded(expense);
  }
  feed.emitRemoved(expenses.first);
  unawaited(feed.close());
  await for (final line in largeAdditions(feed.events, _previewCount)) {
    print('Велика витрата: $line');
  }

  _printSection('Ізолят');
  var ticks = 0;
  var ticker = Timer.periodic(_tickInterval, (_) => ticks++);
  final heavyStopwatch = Stopwatch()..start();
  final mainTotal = simulatedTotalUah(simulatedExpenseCount);
  final mainMs = heavyStopwatch.elapsedMilliseconds;
  await Future<void>.delayed(Duration.zero);
  ticker.cancel();
  print(
    'У головному ізоляті: $mainMs мс, тіків таймера: $ticks, '
    'сума ${mainTotal.toStringAsFixed(amountFractionDigits)} UAH',
  );
  ticks = 0;
  ticker = Timer.periodic(_tickInterval, (_) => ticks++);
  heavyStopwatch.reset();
  final isolateTotal = await Isolate.run(
    () => simulatedTotalUah(simulatedExpenseCount),
  );
  final isolateMs = heavyStopwatch.elapsedMilliseconds;
  ticker.cancel();
  print(
    'В Isolate.run: $isolateMs мс, тіків таймера: $ticks, '
    'сума ${isolateTotal.toStringAsFixed(amountFractionDigits)} UAH',
  );

  _printSection('Глобальна змінна в ізоляті');
  final insideIsolate = await Isolate.run(() => ++_processedRecords);
  print('Усередині Isolate.run: _processedRecords = $insideIsolate');
  print('У головному ізоляті: _processedRecords = $_processedRecords');

  _printSection('Вік записів');
  final byDate = sortByDate(expenses);
  print(
    'Найстаріший: ${byDate.first}, '
    '${byDate.first.ageInDays} дн.',
  );
  print(
    'Найновіший: ${byDate.last}, '
    '${byDate.last.ageInDays} дн.',
  );
}
