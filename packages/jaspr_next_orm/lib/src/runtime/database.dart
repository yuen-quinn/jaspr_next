/// Database connection settings and transaction isolation levels.
library;

/// Supported transaction isolation levels.
enum Isolation { readCommitted, repeatableRead, serializable, readUncommitted }

/// A database connection configuration.
///
/// Only PostgreSQL and SQLite are supported. The concrete type decides which
/// driver and SQL dialect [Orm] uses.
sealed class DatabaseConfig {
  const DatabaseConfig();
}

/// PostgreSQL connection settings.
final class PostgresDatabase extends DatabaseConfig {
  const PostgresDatabase(this.url);

  /// A `postgresql://...` connection URL.
  final String url;
}

/// SQLite journaling mode used for the `journal_mode` pragma.
enum SqliteJournalMode { delete, truncate, persist, memory, wal, off }

/// SQLite `synchronous` pragma levels.
enum SqliteSynchronous { off, normal, full, extra }

/// SQLite database settings.
final class SqliteDatabase extends DatabaseConfig {
  const SqliteDatabase(
    this.path, {
    this.journalMode = SqliteJournalMode.wal,
    this.synchronous = SqliteSynchronous.normal,
    this.foreignKeys = true,
    this.busyTimeout = const Duration(seconds: 5),
    this.caseSensitiveLike = true,
    this.readOnly = false,
    this.createDirectory = true,
  });

  /// An in-memory database, useful for tests.
  const SqliteDatabase.memory({
    this.journalMode = SqliteJournalMode.memory,
    this.synchronous = SqliteSynchronous.normal,
    this.foreignKeys = true,
    this.busyTimeout = const Duration(seconds: 5),
    this.caseSensitiveLike = true,
    this.createDirectory = false,
  }) : path = ':memory:',
       readOnly = false;

  /// File path, or `:memory:`.
  final String path;

  /// Journaling mode applied when the database is opened.
  final SqliteJournalMode journalMode;

  /// Synchronous write level applied when the database is opened.
  final SqliteSynchronous synchronous;

  /// Enables SQLite foreign key enforcement.
  final bool foreignKeys;

  /// How long SQLite waits for a locked database before failing.
  final Duration busyTimeout;

  /// Makes `LIKE` case-sensitive, matching PostgreSQL semantics.
  ///
  /// SQLite's built-in `LOWER()` only folds ASCII, so `ilike(...)` is ASCII
  /// case-insensitive on SQLite unless the library is built with ICU.
  final bool caseSensitiveLike;

  /// Opens the database in read-only mode.
  final bool readOnly;

  /// Creates the parent directory when opening a file database.
  final bool createDirectory;

  /// Whether this is an in-memory database.
  bool get isMemory => path == ':memory:';
}
