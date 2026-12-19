import '../runtime/database.dart';
import 'sql_executor.dart';

/// A database driver: owns connections and implements transaction semantics.
abstract interface class DatabaseDriver implements SqlExecutor {
  Future<void> open();

  Future<void> close();

  Future<T> transaction<T>(
    Future<T> Function(SqlExecutor tx) action, {
    Isolation? isolation,
    bool readOnly = false,
  });

  /// Runs [body] while holding a cross-process migration lock.
  ///
  /// PostgreSQL uses advisory locks; SQLite uses `BEGIN IMMEDIATE`.
  Future<T> withMigrationLock<T>(
    Future<T> Function(SqlTransactionExecutor conn) body,
  );
}
