import 'repository.dart';

/// Імітована затримка однієї операції сховища
const Duration storageDelay = Duration(milliseconds: 300);

/// Інтервал між сутностями, які видає потік сховища
const Duration streamInterval = Duration(milliseconds: 100);

/// Асинхронне сховище сутностей; затримка імітує звернення до джерела даних
class AsyncRepository<T extends Identifiable> {
  final Map<String, T> _items = {};

  /// Кількість сутностей у сховищі на цей момент
  int get length => _items.length;

  /// Завантажує сутність з ідентифікатором [id] або повертає `null`, якщо її немає
  Future<T?> load(String id) async {
    await Future<void>.delayed(storageDelay);
    return _items[id];
  }

  /// Зберігає сутність [item] або замінює наявну з тим самим ідентифікатором
  Future<void> save(T item) async {
    await Future<void>.delayed(storageDelay);
    _items[item.id] = item;
  }

  /// Видаляє сутність з ідентифікатором [id]; повертає `true`, якщо вона була у сховищі
  Future<bool> delete(String id) async {
    await Future<void>.delayed(storageDelay);
    return _items.remove(id) != null;
  }

  /// Видає сутності сховища по одній з інтервалом [streamInterval]
  Stream<T> watchAll() async* {
    for (final item in _items.values) {
      await Future<void>.delayed(streamInterval);
      yield item;
    }
  }
}
