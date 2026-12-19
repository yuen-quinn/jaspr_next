import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:path/path.dart' as p;
import 'package:postgres/postgres.dart' show Type;
import 'package:sqlite3/sqlite3.dart';

import '../runtime/database.dart';
import '../runtime/errors.dart';
import 'database_driver.dart';
import 'sql_executor.dart';

/// SQLite driver using a single connection.
///
/// SQLite has a single-writer model, so transactions are serialized. Queries
/// issued from other Zones while a transaction is active wait for it to finish,
/// which prevents them from accidentally joining the transaction.
final class SqliteDriver implements DatabaseDriver {
  SqliteDriver(this.database);

  final SqliteDatabase database;

  Database? _db;
  bool _inTransaction = false;
  Completer<void>? _transactionDone;
  Future<void> _transactionQueue = Future<void>.value();
  int _savepointId = 0;

  Database get _database =>
      _db ??
      (throw StateError('SqliteDriver is not open. Call Orm.open() first.'));

  @override
  Future<void> open() async {
    if (_db != null) return;
    final path = database.path;
    try {
      if (!database.isMemory &&
          database.createDirectory &&
          !database.readOnly) {
        final directory = Directory(p.dirname(path));
        if (!directory.existsSync()) {
          directory.createSync(recursive: true);
        }
      }
      final db = database.readOnly
          ? sqlite3.open(path, mode: OpenMode.readOnly)
          : sqlite3.open(path);
      final version = sqlite3.version.versionNumber;
      if (version < 3039000) {
        db.close();
        throw OrmConnectionError(
          'SQLite 3.39 or newer is required; found '
          '${sqlite3.version.libVersion}.',
        );
      }
      _db = db;
      db.execute(
        'PRAGMA busy_timeout = ${database.busyTimeout.inMilliseconds}',
      );
      if (!database.isMemory && !database.readOnly) {
        db.select('PRAGMA journal_mode = ${database.journalMode.name}');
      }
      db.execute('PRAGMA synchronous = ${database.synchronous.name}');
      db.execute(
        'PRAGMA foreign_keys = ${database.foreignKeys ? 'ON' : 'OFF'}',
      );
      db.execute(
        'PRAGMA case_sensitive_like = '
        '${database.caseSensitiveLike ? 'ON' : 'OFF'}',
      );
    } on SqliteException catch (error) {
      final db = _db;
      _db = null;
      db?.close();
      throw mapSqliteError(error);
    } on FileSystemException catch (error) {
      final db = _db;
      _db = null;
      db?.close();
      throw OrmConnectionError(
        'Could not open the SQLite database at "$path".',
        cause: error,
      );
    }
  }

  @override
  Future<void> close() async {
    if (_inTransaction) {
      throw StateError(
        'Cannot close the SQLite database while a transaction is active.',
      );
    }
    await _transactionQueue;
    final db = _db;
    _db = null;
    db?.close();
  }

  @override
  Future<List<Map<String, Object?>>> query(
    String sql, [
    List<Object?> parameters = const [],
    List<Type?>? parameterTypes,
  ]) async {
    await _waitForTransaction();
    return _queryDirect(sql, parameters);
  }

  @override
  Future<int> execute(
    String sql, [
    List<Object?> parameters = const [],
    List<Type?>? parameterTypes,
  ]) async {
    await _waitForTransaction();
    return _executeDirect(sql, parameters);
  }

  Future<List<Map<String, Object?>>> _queryDirect(
    String sql,
    List<Object?> parameters,
  ) async {
    try {
      final result = _database.select(sql, [
        for (final parameter in parameters) _bind(parameter),
      ]);
      return _rows(result);
    } on SqliteException catch (error) {
      throw mapSqliteError(error);
    }
  }

  Future<int> _executeDirect(String sql, List<Object?> parameters) async {
    try {
      final db = _database;
      db.execute(sql, [for (final parameter in parameters) _bind(parameter)]);
      return db.updatedRows;
    } on SqliteException catch (error) {
      throw mapSqliteError(error);
    }
  }

  @override
  Future<T> transaction<T>(
    Future<T> Function(SqlExecutor tx) action, {
    Isolation? isolation,
    bool readOnly = false,
  }) => _enqueue(() => _runExclusive((tx) => action(tx), immediate: !readOnly));

  @override
  Future<T> withMigrationLock<T>(
    Future<T> Function(SqlTransactionExecutor conn) body,
  ) => _enqueue(() async {
    final lock = await _acquireMigrationLock();
    try {
      return await body(_SqliteTransactionExecutor(this));
    } finally {
      await lock?.release();
    }
  });

  Future<_FileLockHandle?> _acquireMigrationLock() async {
    if (database.isMemory) return null;
    final RandomAccessFile handle;
    try {
      handle = await File('${database.path}.migrate.lock')
          .open(mode: FileMode.append);
    } on FileSystemException catch (error) {
      throw OrmConnectionError(
        'Could not open the SQLite migration lock file for '
        '"${database.path}".',
        cause: error,
      );
    }
    try {
      await handle.lock(FileLock.exclusive);
      return _FileLockHandle(handle);
    } catch (_) {
      await handle.close();
      rethrow;
    }
  }

  /// Runs [body] with `PRAGMA foreign_keys = OFF`, then restores the setting.
  Future<T> withForeignKeysDisabled<T>(Future<T> Function() body) async {
    if (!database.foreignKeys) return body();
    final db = _database;
    db.execute('PRAGMA foreign_keys = OFF');
    try {
      return await body();
    } finally {
      db.execute('PRAGMA foreign_keys = ON');
    }
  }

  Future<T> _enqueue<T>(Future<T> Function() action) {
    final completer = Completer<void>();
    final previous = _transactionQueue;
    _transactionQueue = completer.future;
    return () async {
      await previous;
      try {
        return await action();
      } finally {
        completer.complete();
      }
    }();
  }

  Future<T> _runExclusive<T>(
    Future<T> Function(_SqliteTransactionExecutor conn) body, {
    required bool immediate,
  }) async {
    final db = _database;
    final tx = _SqliteTransactionExecutor(this);
    if (_inTransaction) {
      final name = 'nj_sp_${_savepointId++}';
      db.execute('SAVEPOINT $name');
      try {
        final result = await body(tx);
        db.execute('RELEASE SAVEPOINT $name');
        return result;
      } catch (error) {
        try {
          db.execute('ROLLBACK TO SAVEPOINT $name');
          db.execute('RELEASE SAVEPOINT $name');
        } catch (_) {}
        if (error is SqliteException) throw mapSqliteError(error);
        rethrow;
      }
    }

    _inTransaction = true;
    final done = Completer<void>();
    _transactionDone = done;
    try {
      db.execute(immediate ? 'BEGIN IMMEDIATE' : 'BEGIN');
      final result = await body(tx);
      db.execute('COMMIT');
      return result;
    } catch (error) {
      try {
        db.execute('ROLLBACK');
      } catch (_) {}
      if (error is SqliteException) throw mapSqliteError(error);
      rethrow;
    } finally {
      _inTransaction = false;
      _transactionDone = null;
      done.complete();
    }
  }

  Future<void> _waitForTransaction() async {
    while (_transactionDone != null) {
      await _transactionDone!.future;
    }
  }

  List<Map<String, Object?>> _rows(ResultSet result) {
    final names = result.columnNames;
    return [
      for (final row in result)
        {for (var i = 0; i < names.length; i++) names[i]: row.columnAt(i)},
    ];
  }

  Object? _bind(Object? value) {
    if (value == null) return null;
    if (value is bool) return value ? 1 : 0;
    if (value is DateTime) return value.toUtc().millisecondsSinceEpoch;
    if (value is Uint8List) return value;
    if (value is List || value is Map) return jsonEncode(value);
    return value;
  }
}

final class _FileLockHandle {
  _FileLockHandle(this._file);

  final RandomAccessFile _file;

  Future<void> release() async {
    try {
      await _file.unlock();
    } finally {
      await _file.close();
    }
  }
}

final class _SqliteTransactionExecutor implements SqlTransactionExecutor {
  _SqliteTransactionExecutor(this._driver);

  final SqliteDriver _driver;

  @override
  Future<List<Map<String, Object?>>> query(
    String sql, [
    List<Object?> parameters = const [],
    List<Type?>? parameterTypes,
  ]) => _driver._queryDirect(sql, parameters);

  @override
  Future<int> execute(
    String sql, [
    List<Object?> parameters = const [],
    List<Type?>? parameterTypes,
  ]) => _driver._executeDirect(sql, parameters);

  @override
  Future<T> transaction<T>(Future<T> Function(SqlExecutor tx) action) =>
      _driver._runExclusive((tx) => action(tx), immediate: true);
}

/// Normalizes SQLite errors into stable ORM exceptions.
OrmException mapSqliteError(Object error) {
  if (error is OrmException) return error;
  if (error is SqliteException) {
    final code = error.extendedResultCode;
    final codeText = '$code';
    if (code == 2067 || code == 1555) {
      return OrmUniqueViolation(
        'A row with the same unique value already exists.',
        cause: error,
        code: codeText,
      );
    }
    if (code == 787) {
      return OrmForeignKeyViolation(
        'The row violates a foreign key constraint.',
        cause: error,
        code: codeText,
      );
    }
    if (code == 1299) {
      return OrmNotNullViolation(
        'A required column was null.',
        cause: error,
        code: codeText,
      );
    }
    if (code == 275) {
      return OrmCheckViolation(
        'A CHECK constraint failed.',
        cause: error,
        code: codeText,
      );
    }
    if (error.resultCode == 5 || error.resultCode == 6) {
      return OrmSerializationFailure(
        'The database is locked; retry the transaction.',
        cause: error,
        code: codeText,
      );
    }
    if (error.resultCode == 9) {
      return OrmTimeout(
        'The statement was interrupted.',
        cause: error,
        code: codeText,
      );
    }
    if (error.resultCode == 8) {
      return OrmConnectionError(
        'The database is read-only.',
        cause: error,
        code: codeText,
      );
    }
    if (error.resultCode == 10 ||
        error.resultCode == 13 ||
        error.resultCode == 14 ||
        error.resultCode == 26) {
      return OrmConnectionError(
        'The database connection failed.',
        cause: error,
        code: codeText,
      );
    }
    if (error.resultCode == 19) {
      return OrmCheckViolation(
        'A database constraint failed.',
        cause: error,
        code: codeText,
      );
    }
    return OrmConnectionError(
      'The database operation failed.',
      cause: error,
      code: codeText,
    );
  }
  return OrmConnectionError('The database operation failed.', cause: error);
}
