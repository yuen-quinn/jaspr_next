import '../metadata/table_metadata.dart';
import '../schema/migration.dart';
import 'snowflake.dart';

/// Supported transaction isolation levels.
enum Isolation { readCommitted, repeatableRead, serializable, readUncommitted }

/// PostgreSQL connection settings.
final class PostgresDatabase {
  const PostgresDatabase(this.url);
  final String url;
}

/// ORM configuration.
final class OrmConfig {
  const OrmConfig({
    required this.database,
    required this.tables,
    this.migrations = const [],
    this.tablePrefix = '',
    this.snowflake = const SnowflakeConfig(),
    this.debug = false,
    this.cacheTags = const {},
  });

  final PostgresDatabase database;
  final List<TableMetadata> tables;
  final List<Migration> migrations;

  /// Prefix prepended to physical table and index names (for example `app_`).
  ///
  /// Generated entity names, SQL DSL table names and schema snapshots keep
  /// using logical names; PostgreSQL sees `<tablePrefix><logicalName>`.
  final String tablePrefix;
  final SnowflakeConfig snowflake;

  /// Enables dev-only behaviour such as non-fatal Snowflake node defaults.
  final bool debug;

  /// Cache tags invalidated after writes commit, keyed by generated table.
  ///
  /// Example: `cacheTags: {Users: {'users'}}`.
  final Map<TableMetadata, Set<String>> cacheTags;

  /// All cache tags configured for [table].
  Set<String> cacheTagsFor(TableMetadata table) {
    if (cacheTags.isEmpty) return const {};
    final result = <String>{};
    final schema = table.schema ?? 'public';
    for (final entry in cacheTags.entries) {
      final other = entry.key;
      if (identical(other, table) ||
          (other.qualifiedName == table.qualifiedName &&
              (other.schema ?? 'public') == schema)) {
        result.addAll(entry.value);
      }
    }
    return result;
  }
}
