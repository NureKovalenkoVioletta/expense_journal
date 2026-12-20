import 'dart:io';

import 'package:args/command_runner.dart';
import 'package:http/http.dart' as http;

import 'commands.dart';
import 'json_storage.dart';

/// Код завершення за неправильних аргументів командного рядка
const int usageExitCode = 64;

/// Код завершення за некоректних даних у файлі чи відповіді сервера
const int dataExitCode = 65;

/// Код завершення, якщо зовнішній сервіс недоступний
const int unavailableExitCode = 69;

/// Код завершення за помилки читання чи запису файлу
const int fileExitCode = 74;

/// Створює розбирач команд застосунку
CommandRunner<String> buildRunner() {
  final runner =
      CommandRunner<String>('expense_journal', 'Журнал особистих витрат')
        ..addCommand(ListCommand())
        ..addCommand(ReportCommand())
        ..addCommand(AddCommand())
        ..addCommand(ImportCommand())
        ..addCommand(RatesCommand());
  runner.argParser.addOption(
    fileOption,
    abbr: 'f',
    help: 'Файл JSON з витратами',
    defaultsTo: defaultDataPath,
  );
  return runner;
}

/// Запускає застосунок з аргументами [arguments]; помилки виводить у stderr із кодом завершення
Future<void> runApp(List<String> arguments) async {
  try {
    final output = await buildRunner().run(arguments);
    if (output != null) print(output);
  } on UsageException catch (error) {
    _fail(usageExitCode, '$error');
  } on http.ClientException catch (error) {
    _fail(unavailableExitCode, 'Немає з’єднання з сервером: ${error.message}');
  } on HttpException catch (error) {
    _fail(unavailableExitCode, 'Помилка сервера: ${error.message}');
  } on FormatException catch (error) {
    _fail(dataExitCode, 'Некоректні дані: ${error.message}');
  } on FileSystemException catch (error) {
    _fail(fileExitCode, 'Помилка файлу ${error.path}: ${error.message}');
  }
}

void _fail(int code, String message) {
  stderr.writeln(message);
  exitCode = code;
}
