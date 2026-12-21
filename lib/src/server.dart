import 'dart:convert';
import 'dart:io';

import 'package:shelf/shelf.dart';
import 'package:shelf/shelf_io.dart' as shelf_io;
import 'package:shelf_router/shelf_router.dart';

import 'expense.dart';
import 'expense_processing.dart';
import 'json_storage.dart';

/// Порт HTTP-сервісу за замовчуванням
const int defaultPort = 8080;

const String _categoryParameter = 'category';
const String _currencyParameter = 'currency';

const Map<String, String> _jsonHeaders = {
  HttpHeaders.contentTypeHeader: 'application/json; charset=utf-8',
};

/// Створює обробник HTTP-запитів до витрат у сховищі [storage]
Handler buildHandler(JsonExpenseStorage storage) {
  final router =
      Router(
          notFoundHandler: (_) =>
              _error(HttpStatus.notFound, 'Маршрут не знайдено'),
        )
        ..get('/items', (Request request) => _listItems(storage, request))
        ..get('/items/<id>', (Request _, String id) => _getItem(storage, id))
        ..post('/items', (Request request) => _createItem(storage, request));
  return router.call;
}

/// Запускає HTTP-сервіс на локальній адресі та порту [port]
Future<void> runServer({int port = defaultPort}) async {
  final handler = const Pipeline()
      .addMiddleware(logRequests())
      .addHandler(buildHandler(JsonExpenseStorage(defaultDataPath)));
  final server = await shelf_io.serve(
    handler,
    InternetAddress.loopbackIPv4,
    port,
  );
  print('Сервіс працює: http://${server.address.host}:${server.port}/items');
}

Future<Response> _listItems(JsonExpenseStorage storage, Request request) async {
  final parameters = request.url.queryParameters;
  final category = parameters[_categoryParameter];
  final currency = parameters[_currencyParameter];
  final expenses = await storage.load();
  return _json(HttpStatus.ok, [
    for (final expense in expenses)
      if ((category == null || expense.category == category) &&
          (currency == null || expense.currency == currency))
        _toItem(expense),
  ]);
}

Future<Response> _getItem(JsonExpenseStorage storage, String id) async {
  final expenses = await storage.load();
  final expense = expenses.where((item) => item.id == id).firstOrNull;
  return expense == null
      ? _error(HttpStatus.notFound, 'Витрату $id не знайдено')
      : _json(HttpStatus.ok, _toItem(expense));
}

Future<Response> _createItem(
  JsonExpenseStorage storage,
  Request request,
) async {
  final Expense expense;
  try {
    final Object? body = jsonDecode(await request.readAsString());
    if (body is! Map<String, Object?>) {
      return _error(HttpStatus.badRequest, 'Тіло має бути об’єктом JSON');
    }
    expense = Expense.fromJson(body);
  } on FormatException catch (error) {
    return _error(HttpStatus.badRequest, error.message);
  }
  final violations = validateExpense(expense);
  if (violations.isNotEmpty) {
    return _error(HttpStatus.badRequest, violations.join(', '));
  }
  final expenses = await storage.load();
  if (expenses.any((item) => item.id == expense.id)) {
    return _error(HttpStatus.conflict, 'Така витрата вже є');
  }
  await storage.save([...expenses, expense]);
  return _json(HttpStatus.created, _toItem(expense));
}

Map<String, Object?> _toItem(Expense expense) => {
  'id': expense.id,
  ...expense.toJson(),
};

Response _json(int status, Object body) =>
    Response(status, body: jsonEncode(body), headers: _jsonHeaders);

Response _error(int status, String message) =>
    _json(status, {'error': message});
