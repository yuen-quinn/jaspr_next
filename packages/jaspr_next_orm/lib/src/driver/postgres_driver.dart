import 'package:postgres/postgres.dart';

import '../runtime/config.dart';
import '../runtime/errors.dart';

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

abstract class _PgExecutor implements SqlExecutor {
  Future<Result> run(
    Object sql,
    List<Object?> parameters, {
    bool ignoreRows = false,
  });

  @override
  Future<List<Map<String, Object?>>> query(
    String sql, [
    List<Object?> parameters = const [],
    List<Type?>? parameterTypes,
  ]) async {
    try {
      final result = await run(_withTypes(sql, parameterTypes), parameters);
      return [for (final row in result) row.toColumnMap()];
    } catch (error) {
      throw mapPostgresError(error);
    }
  }

  @override
  Future<int> execute(
    String sql, [
    List<Object?> parameters = const [],
    List<Type?>? parameterTypes,
  ]) async {
    try {
      final result = await run(
        _withTypes(sql, parameterTypes),
        parameters,
        ignoreRows: true,
      );
      return result.affectedRows;
    } catch (error) {
      throw mapPostgresError(error);
    }
  }
}

/// PostgreSQL driver backed by `package:postgres`'s pool.
final class PostgresDriver extends _PgExecutor {
  PostgresDriver(this.database);
  final PostgresDatabase database;
  Pool<dynamic>? _pool;

  Pool<dynamic> get pool =>
      _pool ??
      (throw StateError('PostgresDriver is not open. Call Orm.open() first.'));

  @override
  Future<Result> run(
    Object sql,
    List<Object?> parameters, {
    bool ignoreRows = false,
  }) => pool.execute(sql, parameters: parameters, ignoreRows: ignoreRows);

  Future<void> open() async {
    if (_pool != null) return;
    final created = Pool.withUrl(database.url);
    _pool = created;
    try {
      await created.execute('SELECT 1');
    } catch (_) {
      _pool = null;
      await created.close();
      rethrow;
    }
  }

  Future<void> close() async {
    final current = _pool;
    _pool = null;
    await current?.close();
  }

  /// Borrows a single pooled connection for [action] (e.g. advisory locks).
  Future<T> withConnection<T>(
    Future<T> Function(PostgresConnection conn) action,
  ) => pool.withConnection((connection) async {
    try {
      return await action(PostgresConnection(connection));
    } catch (error) {
      if (error is PgException) throw mapPostgresError(error);
      rethrow;
    }
  });

  Future<T> transaction<T>(
    Future<T> Function(SqlExecutor tx) action, {
    Isolation? isolation,
    bool readOnly = false,
  }) async {
    final settings = isolation == null && !readOnly
        ? null
        : TransactionSettings(
            isolationLevel: switch (isolation) {
              Isolation.readCommitted => IsolationLevel.readCommitted,
              Isolation.repeatableRead => IsolationLevel.repeatableRead,
              Isolation.serializable => IsolationLevel.serializable,
              Isolation.readUncommitted => IsolationLevel.readUncommitted,
              null => null,
            },
            accessMode: readOnly ? AccessMode.readOnly : null,
          );
    try {
      return await pool.runTx(
        (session) => action(_TransactionExecutor(session)),
        settings: settings,
      );
    } catch (error) {
      if (error is PgException) throw mapPostgresError(error);
      rethrow;
    }
  }
}

/// A single pooled connection, usable for advisory locks and transactions.
final class PostgresConnection extends _PgExecutor {
  PostgresConnection(this.connection);
  final Connection connection;

  @override
  Future<Result> run(
    Object sql,
    List<Object?> parameters, {
    bool ignoreRows = false,
  }) => connection.execute(sql, parameters: parameters, ignoreRows: ignoreRows);

  Future<T> transaction<T>(Future<T> Function(SqlExecutor tx) action) async {
    try {
      return await connection.runTx(
        (session) => action(_TransactionExecutor(session)),
      );
    } catch (error) {
      if (error is PgException) throw mapPostgresError(error);
      rethrow;
    }
  }
}

final class _TransactionExecutor extends _PgExecutor {
  _TransactionExecutor(this.session);
  final TxSession session;

  @override
  Future<Result> run(
    Object sql,
    List<Object?> parameters, {
    bool ignoreRows = false,
  }) => session.execute(sql, parameters: parameters, ignoreRows: ignoreRows);
}

/// Normalizes PostgreSQL errors into stable ORM exceptions.
OrmException mapPostgresError(Object error) {
  if (error is OrmException) return error;
  if (error is UniqueViolationException) {
    return OrmUniqueViolation(
      'A row with the same unique value already exists.',
      cause: error,
      code: error.code,
    );
  }
  if (error is ForeignKeyViolationException) {
    return OrmForeignKeyViolation(
      'The row violates a foreign key constraint.',
      cause: error,
      code: error.code,
    );
  }
  if (error is ServerException) {
    final code = error.code;
    return switch (code) {
      '23505' => OrmUniqueViolation(
        'A row with the same unique value already exists.',
        cause: error,
        code: code,
      ),
      '23503' => OrmForeignKeyViolation(
        'The row violates a foreign key constraint.',
        cause: error,
        code: code,
      ),
      '23502' => OrmNotNullViolation(
        'A required column was null.',
        cause: error,
        code: code,
      ),
      '23514' => OrmCheckViolation(
        'A CHECK constraint failed.',
        cause: error,
        code: code,
      ),
      '40001' => OrmSerializationFailure(
        'The transaction could not be serialized; retry it.',
        cause: error,
        code: code,
      ),
      '40P01' => OrmDeadlock(
        'The transaction deadlocked; retry it.',
        cause: error,
        code: code,
      ),
      '57014' => OrmTimeout(
        'The statement timed out.',
        cause: error,
        code: code,
      ),
      _ when code?.startsWith('08') ?? false => OrmConnectionError(
        'The database connection failed.',
        cause: error,
        code: code,
      ),
      _ => OrmConnectionError('The database operation failed.', cause: error),
    };
  }
  return OrmConnectionError('The database operation failed.', cause: error);
}

Object _withTypes(String sql, List<Type?>? parameterTypes) {
  if (parameterTypes == null || parameterTypes.every((type) => type == null)) {
    return sql;
  }
  return Sql(
    sql,
    types: [for (final type in parameterTypes) type ?? Type.unspecified],
  );
}
