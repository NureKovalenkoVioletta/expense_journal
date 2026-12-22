import 'dart:convert';
import 'dart:io';

import 'package:args/command_runner.dart';
import 'package:expense_journal/expense_journal.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:path/path.dart' as p;
import 'package:shelf/shelf.dart';
import 'package:test/test.dart';

const double doubleTolerance = 1e-9;

final Expense groceries = Expense.fromCsv(
  '2026-10-01;Продукти;845.30;UAH;cash;Тижневі покупки',
);
final Expense course = Expense.fromCsv(
  '2026-10-10;Навчання;25.00;USD;cash;Онлайн-курс',
);
final Expense coffee = Expense.fromCsv('2026-10-12;Кафе;95.50;UAH;cash;Кава');
final Expense lunch = Expense.fromCsv(
  '2026-10-15;Кафе;200.00;UAH;card:4111111111111111;Обід',
);

NbuRatesClient ratesClient(String body, {int status = HttpStatus.ok}) =>
    NbuRatesClient(
      MockClient((_) async => http.Response.bytes(utf8.encode(body), status)),
    );

void main() {
  late Directory directory;
  late JsonExpenseStorage storage;

  setUp(() async {
    directory = await Directory.systemTemp.createTemp('expense_journal_');
    storage = JsonExpenseStorage(p.join(directory.path, 'data', 'test.json'));
  });

  tearDown(() => directory.delete(recursive: true));

  group('Серіалізація', () {
    test('витрата не змінюється після запису в JSON і читання', () {
      final Object? decoded = jsonDecode(jsonEncode(groceries.toJson()));
      expect(Expense.fromJson(decoded as Map<String, Object?>), groceries);
    });

    test('fromJson відхиляє поле неправильного типу', () {
      final json = {...groceries.toJson(), 'amount': '845.30'};
      expect(() => Expense.fromJson(json), throwsFormatException);
    });

    test('fromJson відхиляє запис без обов’язкового поля', () {
      final json = groceries.toJson()..remove('category');
      expect(() => Expense.fromJson(json), throwsFormatException);
    });
  });

  group('Обробка витрат', () {
    test('validateExpense повертає всі порушення', () {
      final invalid = Expense.fromCsv('2026-10-12;;-5;GBP;card:123;Помилка');
      expect(validateExpense(coffee), isEmpty);
      expect(validateExpense(invalid), [
        'сума не додатна',
        'непідтримувана валюта GBP',
        'порожня категорія',
        'некоректний спосіб оплати card:123',
      ]);
    });

    test('сума у валюті перераховується в гривні', () {
      expect(course.amountInUah, closeTo(1126.25, doubleTolerance));
    });

    test('номер картки й рахунку маскується', () {
      const iban = 'transfer:UA213223130000026007233566001';
      expect(lunch.paymentMethod?.masked, '**** **** **** 1111');
      expect(Payment.tryParse(iban)?.masked, 'UA** **** **** 6001');
      expect(Payment.tryParse('card:123'), isNull);
    });
  });

  group('Сховище JSON', () {
    test('load повертає порожній список, якщо файлу немає', () async {
      expect(await storage.load(), isEmpty);
    });

    test('save створює каталог, а load повертає збережене', () async {
      await storage.save([groceries, course]);
      expect(await storage.load(), [groceries, course]);
    });

    test('load відхиляє файл, у якому не список', () async {
      await storage.save([]);
      await File(storage.path).writeAsString('{}');
      await expectLater(storage.load(), throwsFormatException);
    });
  });

  group('Аргументи командного рядка', () {
    Future<String?> run(List<String> arguments) =>
        buildRunner().run(['--file', storage.path, ...arguments]);

    test('list сортує за сумою та обмежує кількість', () async {
      await storage.save([coffee, groceries, course]);
      final output = await run(['list', '-s', 'amount', '-d', '-n', '2']);
      expect(output, '$course\n$groceries');
    });

    test('report рахує суми за категоріями', () async {
      await storage.save([groceries, coffee, lunch]);
      expect(
        await run(['report']),
        'Продукти: 845.30 UAH\nКафе: 295.50 UAH\nРазом: 1140.80 UAH',
      );
    });

    test('report рахує суми за способами оплати', () async {
      await storage.save([groceries, coffee, lunch]);
      expect(
        await run(['report', '--by', 'payment']),
        'готівка: 940.80 UAH\nкартка: 200.00 UAH\nРазом: 1140.80 UAH',
      );
    });

    test('add зберігає витрату з опцій', () async {
      await run([
        'add',
        ...['--category', 'Кафе', '--amount', '95.50'],
        ...['--date', '2026-10-12', '--note', 'Кава'],
      ]);
      expect(await storage.load(), [coffee]);
    });

    test('add без суми завершується помилкою використання', () async {
      await expectLater(
        run(['add', '-c', 'Кафе']),
        throwsA(isA<UsageException>()),
      );
      expect(await storage.load(), isEmpty);
    });

    test('import додає коректні рядки та рахує пропущені', () async {
      final csv = File(p.join(directory.path, 'import.csv'));
      await csv.writeAsString(
        '2026-10-12;Кафе;95.50;UAH;cash;Кава\n'
        '2026-10-13;Кафе;сто;UAH;cash;Обід\n',
      );
      expect(await run(['import', csv.path]), 'Імпортовано: 1, пропущено: 1');
      expect(await storage.load(), [coffee]);
    });
  });

  group('HTTP-сервіс', () {
    Future<Response> send(String method, String path, {String? body}) async =>
        buildHandler(storage)(
          Request(method, Uri.parse('http://localhost$path'), body: body),
        );

    setUp(() => storage.save([groceries, course]));

    test('GET /items фільтрує витрати за валютою', () async {
      final response = await send('GET', '/items?currency=USD');
      expect(response.statusCode, HttpStatus.ok);
      expect(
        response.headers[HttpHeaders.contentTypeHeader],
        'application/json; charset=utf-8',
      );
      expect(jsonDecode(await response.readAsString()), [
        {'id': course.id, ...course.toJson()},
      ]);
    });

    test('GET /items/<id> повертає витрату', () async {
      final response = await send('GET', '/items/${groceries.id}');
      expect(response.statusCode, HttpStatus.ok);
      expect(jsonDecode(await response.readAsString()), {
        'id': groceries.id,
        ...groceries.toJson(),
      });
    });

    test('GET /items/<id> відповідає 404 для відсутньої витрати', () async {
      final response = await send('GET', '/items/${coffee.id}');
      expect(response.statusCode, HttpStatus.notFound);
    });

    test('POST /items створює витрату, а повтор дає 409', () async {
      final body = jsonEncode(coffee.toJson());
      final created = await send('POST', '/items', body: body);
      final repeated = await send('POST', '/items', body: body);
      expect(created.statusCode, HttpStatus.created);
      expect(repeated.statusCode, HttpStatus.conflict);
      expect(await storage.load(), [groceries, course, coffee]);
    });

    test('POST /items відповідає 400 на некоректне тіло', () async {
      final invalid = jsonEncode({...coffee.toJson(), 'amount': -5});
      for (final body in ['abc', '[]', '{}', invalid]) {
        final response = await send('POST', '/items', body: body);
        expect(response.statusCode, HttpStatus.badRequest, reason: body);
      }
      expect(await storage.load(), [groceries, course]);
    });
  });

  group('Клієнт НБУ з підміненою мережею', () {
    test('fetchRates перетворює відповідь на курси', () async {
      final client = ratesClient(
        '[{"cc":"USD","rate":45.2247,"exchangedate":"21.12.2026"}]',
      );
      final rate = (await client.fetchRates()).single;
      expect(rate.code, 'USD');
      expect(rate.uahRate, closeTo(45.2247, doubleTolerance));
      expect(rate.date, '21.12.2026');
    });

    test('fetchRates кидає HttpException для коду 500', () async {
      final client = ratesClient('', status: HttpStatus.internalServerError);
      await expectLater(client.fetchRates(), throwsA(isA<HttpException>()));
    });

    test('fetchRates кидає FormatException для некоректного тіла', () async {
      await expectLater(
        ratesClient('<html>').fetchRates(),
        throwsFormatException,
      );
    });
  });
}
