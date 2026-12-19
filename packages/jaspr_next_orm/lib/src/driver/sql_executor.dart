import 'package:postgres/postgres.dart' show Type;

/// A small interface over a pooled connection and a transaction connection.
abstract interface class SqlExecutor {
  Future<List<Map<String, Object?>>> query(
    String sql, [
    List<Object?> parameters = const [],
    List<Type?>? parameterTypes,
  ]);

  Future<int> execute(
    String sql, [
    List<Object?> parameters = const [],
    List<Type?>? parameterTypes,
  ]);
}

/// A transaction-capable executor, used by the migration lock runner.
abstract interface class SqlTransactionExecutor implements SqlExecutor {
  Future<T> transaction<T>(Future<T> Function(SqlExecutor tx) action);
}
