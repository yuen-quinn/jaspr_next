import '../dialect/postgres_dialect.dart';
import '../dialect/sql_ddl_dialect.dart';
import '../driver/sql_executor.dart';
import '../metadata/db_table.dart';
import '../metadata/index_spec.dart';
import '../query/query.dart';
import '../runtime/errors.dart';
import '../types/sql_type.dart';
import '../types/vector.dart';
import 'schema.dart';

/// A versioned schema/data migration.
abstract class Migration {
  const Migration(this.version, {this.name = ''});
  final int version;
  final String name;

  /// Stable fingerprint stored in the migration history table.
  String get checksum {
    final source = '$runtimeType|$version|$name';
    var hash = 2166136261;
    for (final code in source.codeUnits) {
      hash = ((hash ^ code) * 16777619) & 0xffffffff;
    }
    return hash.toRadixString(16).padLeft(8, '0');
  }

  Future<void> up(MigrationContext ctx);
  Future<void> down(MigrationContext ctx);
}

/// Typed migration operations. Application code never writes SQL strings.
final class MigrationContext {
  MigrationContext.internal(
    this._executor, [
    this.dialect = const PostgresDialect(),
  ]) : allowDestructive = false;

  MigrationContext._(this._executor, this.dialect, this.allowDestructive);

  factory MigrationContext.internalWithOptions(
    SqlExecutor executor, {
    SqlDdlDialect dialect = const PostgresDialect(),
    bool allowDestructive = false,
  }) => MigrationContext._(executor, dialect, allowDestructive);

  final SqlExecutor _executor;
  final SqlDdlDialect dialect;

  /// Whether destructive DDL (drop table/column, alter type) is permitted.
  final bool allowDestructive;

  void _requireDestructive(String operation) {
    if (!allowDestructive) {
      throw StateError(
        'Migration would $operation, which is destructive. '
        'Pass --allow-destructive (or allowDestructive: true) to permit it.',
      );
    }
  }

  void _requireVector() {
    if (!dialect.supportsVector) {
      throw OrmUnsupportedFeature(
        '${dialect.name} does not support pgvector columns or indexes.',
      );
    }
  }

  /// Typed query entry point for data migrations. Terminal calls resolve the
  /// current migration session from the Zone.
  Query<T, C, Cols> query<T, C extends DbTable<T, C, Cols>, Cols>(
    DbTable<T, C, Cols> table,
  ) => table.all();

  Future<void> createEnumType(NativeEnumType type) async {
    if (!dialect.supportsNativeEnums) return;
    await ensureEnumType(_executor, type, dialect);
  }

  Future<void> dropEnumType(NativeEnumType type) async {
    if (!dialect.supportsNativeEnums) return;
    _requireDestructive('drop enum type "$type"');
    await _executor.execute(dialect.dropEnumTypeSql(type));
  }

  /// Enables pgvector (`CREATE EXTENSION IF NOT EXISTS vector`).
  Future<void> ensureVectorExtension() {
    _requireVector();
    return ensureVectorExtensionOn(_executor);
  }

  Future<void> createTable(TableSchema table) async {
    if (dialect.supportsNativeEnums) {
      for (final type in table.enumTypes) {
        await ensureEnumType(_executor, type, dialect);
      }
    }
    if (table.requiresVectorExtension) {
      await ensureVectorExtension();
    }
    await _executor.execute(dialect.createTableSql(table));
    for (final index in table.indexes) {
      final dimensions = _indexDimensions(table, index);
      await _executor.execute(
        dialect.createVectorIndexSql(
          table: table.name,
          schema: table.schema,
          index: index,
          dimension: dimensions,
        ),
      );
    }
  }

  Future<void> dropTable(
    String name, {
    String? schema,
    List<NativeEnumType> enumTypes = const [],
  }) async {
    _requireDestructive('drop table "$name"');
    await _executor.execute(
      dialect.dropTableSql(name, schema: schema ?? 'public'),
    );
    if (dialect.supportsNativeEnums) {
      for (final type in enumTypes) {
        await dropEnumTypeIfUnused(_executor, type, dialect);
      }
    }
  }

  Future<void> addColumn(
    String table,
    ColumnSchema column, {
    String? schema,
  }) async {
    if (column.enumType != null && dialect.supportsNativeEnums) {
      await ensureEnumType(_executor, column.enumType!, dialect);
    }
    if (column.vectorDimensions != null) {
      await ensureVectorExtension();
    }
    await _executor.execute(
      dialect.addColumnSql(table, column, schema: schema ?? 'public'),
    );
  }

  Future<void> dropColumn(String table, String column, {String? schema}) {
    _requireDestructive('drop column "$table"."$column"');
    return _executor.execute(
      dialect.dropColumnSql(table, column, schema: schema ?? 'public'),
    );
  }

  Future<void> alterColumn(
    String table,
    ColumnSchema column, {
    String? schema,
  }) async {
    _requireDestructive('alter column "$table"."${column.name}"');
    if (!dialect.supportsAlterColumn) {
      throw OrmUnsupportedFeature(
        '${dialect.name} cannot alter column "$table"."${column.name}". '
        'Add a new column, backfill it, and drop the old one in a handwritten '
        'migration, or use PostgreSQL.',
      );
    }
    if (column.enumType != null) {
      await ensureEnumType(_executor, column.enumType!, dialect);
    }
    if (column.vectorDimensions != null) {
      await ensureVectorExtension();
    }
    final targetSchema = schema ?? 'public';
    final current = await _executor.query(
      'SELECT format_type(a.atttypid, a.atttypmod) AS type '
      'FROM pg_attribute a '
      'JOIN pg_class c ON c.oid = a.attrelid '
      'JOIN pg_namespace n ON n.oid = c.relnamespace '
      'WHERE n.nspname = \$1 AND c.relname = \$2 AND a.attname = \$3 '
      'AND a.attnum > 0 AND NOT a.attisdropped',
      [targetSchema, dialect.physicalTableName(table), column.name],
    );
    if (current.isNotEmpty) {
      final oldType = current.first['type'] as String?;
      final oldDimensions = oldType == null
          ? null
          : parseVectorDimensions(oldType);
      final newDimensions = column.vectorDimensions;
      if (oldDimensions != null &&
          newDimensions != null &&
          oldDimensions != newDimensions) {
        throw StateError(
          'Cannot alter vector column "$table"."${column.name}" from '
          'vector($oldDimensions) to vector($newDimensions): PostgreSQL cannot '
          'cast between vector dimensions. Add a new column, backfill it, and '
          'drop the old column in a handwritten migration.',
        );
      }
    }
    final target = dialect.qualifiedTable(table, targetSchema);
    final name = dialect.quote(column.name);
    await _executor.execute(
      'ALTER TABLE $target ALTER COLUMN $name TYPE ${column.sqlType} USING $name::${column.sqlType}',
    );
    await _executor.execute(
      'ALTER TABLE $target ALTER COLUMN $name ${column.nullable ? 'DROP NOT NULL' : 'SET NOT NULL'}',
    );
  }

  /// Creates a pgvector index on [table].
  Future<void> createIndex(
    IndexSpec index, {
    required String table,
    String? schema,
    int? dimensions,
  }) async {
    await ensureVectorExtension();
    await _executor.execute(
      dialect.createVectorIndexSql(
        table: table,
        schema: schema,
        index: index,
        dimension: dimensions,
      ),
    );
  }

  Future<void> dropIndex(String name, {String? schema}) {
    _requireDestructive('drop index "$name"');
    return _executor.execute(
      dialect.dropIndexSql(name, schema: schema ?? 'public'),
    );
  }

  int? _indexDimensions(TableSchema table, IndexSpec index) {
    final column = table.columns
        .where((column) => column.name == index.column)
        .firstOrNull;
    if (column == null) {
      throw StateError(
        'Index "${index.name}" references missing column '
        '"${table.name}"."${index.column}".',
      );
    }
    final dimensions = column.vectorDimensions;
    if (dimensions == null) {
      throw StateError(
        'Index "${index.name}" references non-vector column '
        '"${table.name}"."${index.column}".',
      );
    }
    return dimensions;
  }
}

/// Creates a native PostgreSQL enum type if it does not exist.
Future<void> ensureEnumType(
  SqlExecutor executor,
  NativeEnumType type,
  SqlDdlDialect dialect, {
  bool addMissingValues = false,
}) async {
  if (!dialect.supportsNativeEnums) return;
  final exists = await executor.query(
    'SELECT 1 FROM pg_type t JOIN pg_namespace n ON n.oid = t.typnamespace '
    "WHERE n.nspname = \$1 AND t.typname = \$2 AND t.typtype = 'e'",
    [type.schema, type.name],
  );
  if (exists.isEmpty) {
    await executor.execute(dialect.createEnumTypeSql(type));
    return;
  }
  if (!addMissingValues) return;
  final rows = await executor.query(
    'SELECT e.enumlabel FROM pg_enum e '
    'JOIN pg_type t ON t.oid = e.enumtypid '
    'JOIN pg_namespace n ON n.oid = t.typnamespace '
    'WHERE n.nspname = \$1 AND t.typname = \$2',
    [type.schema, type.name],
  );
  final existing = {for (final row in rows) row['enumlabel'] as String};
  final qualified = dialect.qualifiedName(type.name, type.schema);
  for (final value in type.values) {
    if (existing.contains(value)) continue;
    await executor.execute(
      'ALTER TYPE $qualified ADD VALUE IF NOT EXISTS ${_literal(value)}',
    );
  }
}

String buildCreateEnumTypeSql(NativeEnumType type, PostgresDialect dialect) =>
    dialect.createEnumTypeSql(type);

String buildDropEnumTypeSql(NativeEnumType type, PostgresDialect dialect) =>
    dialect.dropEnumTypeSql(type);

/// Drops [type] only when no remaining column still references it.
Future<void> dropEnumTypeIfUnused(
  SqlExecutor executor,
  NativeEnumType type,
  SqlDdlDialect dialect,
) async {
  if (!dialect.supportsNativeEnums) return;
  final inUse = await executor.query(
    'SELECT 1 FROM pg_attribute a '
    'JOIN pg_type t ON t.oid = a.atttypid '
    'JOIN pg_namespace n ON n.oid = t.typnamespace '
    'WHERE a.attnum > 0 AND NOT a.attisdropped '
    'AND n.nspname = \$1 AND t.typname = \$2 LIMIT 1',
    [type.schema, type.name],
  );
  if (inUse.isNotEmpty) return;
  await executor.execute(dialect.dropEnumTypeSql(type));
}

/// Enables PostgreSQL's pgvector extension, translating driver errors into an
/// actionable [OrmExtensionUnavailable].
Future<void> ensureVectorExtensionOn(SqlExecutor executor) async {
  try {
    await executor.execute('CREATE EXTENSION IF NOT EXISTS vector');
  } on OrmException catch (error) {
    throw OrmExtensionUnavailable(
      'The pgvector extension is required for vector columns and indexes. '
      'Install pgvector in PostgreSQL and ensure the database user can run '
      'CREATE EXTENSION. Original error: ${error.message}',
      cause: error.cause ?? error,
      code: error.code,
    );
  }
}

/// Builds `CREATE INDEX ... USING hnsw|ivfflat` for a pgvector [index].
String buildCreateIndexSql({
  required String table,
  String? schema,
  required IndexSpec index,
  required PostgresDialect dialect,
  int? dimension,
}) => dialect.createVectorIndexSql(
  table: table,
  schema: schema,
  index: index,
  dimension: dimension,
);

String buildCreateTableSql(TableSchema table, PostgresDialect dialect) =>
    dialect.createTableSql(table);

String columnDdl(
  ColumnSchema column,
  PostgresDialect dialect, {
  bool inlinePrimaryKey = true,
}) => dialect.columnDdl(column, inlinePrimaryKey: inlinePrimaryKey);

String _literal(Object? value) {
  if (value == null) return 'NULL';
  if (value is bool) return value ? 'TRUE' : 'FALSE';
  if (value is num) return value.toString();
  return "'${value.toString().replaceAll("'", "''")}'";
}
