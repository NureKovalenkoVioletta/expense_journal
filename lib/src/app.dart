import 'package:args/command_runner.dart';

import 'commands.dart';
import 'json_storage.dart';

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

/// Запускає застосунок з аргументами командного рядка [arguments]
Future<void> runApp(List<String> arguments) async {
  final output = await buildRunner().run(arguments);
  if (output != null) print(output);
}
