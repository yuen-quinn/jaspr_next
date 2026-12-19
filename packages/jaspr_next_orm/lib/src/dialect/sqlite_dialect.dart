import '../driver/sql_executor.dart';
import '../metadata/index_spec.dart';
import '../metadata/table_metadata.dart';
import '../runtime/errors.dart';
import '../schema/schema.dart';
import '../types/sql_type.dart';
import 'identifier.dart';
import 'sql_ddl_dialect.dart';

final Map<String, String> _quoteCache = {};

/// SQLite SQL rendering and DDL rules.
///
/// SQLite has no schemas, no native enum types, no range types and no pgvector.
/// Types are mapped onto SQLite storage classes; see `_columnType`.
final class SqliteDialect implements SqlDdlDialect {
  const SqliteDialect({this.tablePrefix = ''});

  /// Prefix applied to physical table and index names.
  final String tablePrefix;

  @override
  String get name => 'SQLite';

  @override
  String quote(String identifier) =>
      _quoteCache[identifier] ??= quoteSqlIdentifier(identifier);

  @override
  String placeholder(int index) => '?';

  @override
  String physicalTableName(String name) => '$tablePrefix$name';

  @override
  String physicalIndexName(String name) => '$tablePrefix$name';

  @override
  String qualifiedName(String name, String? schema) => quote(name);

  @override
  String qualifiedTable(String name, String? schema) =>
      quote(physicalTableName(name));

  @override
  String qualifiedIndex(String name, String? schema) =>
      quote(physicalIndexName(name));

  @override
  bool get supportsSchemas => false;

  @override
  bool get supportsVector => false;

  @override
  bool get supportsNativeEnums => false;

  @override
  bool get supportsRowLocks => false;

  @override
  bool get supportsAlterColumn => false;

  @override
  bool get supportsAddColumnIfNotExists => false;

  @override
  bool get supportsDropTableCascade => false;

  @override
  int get parameterBudget => 32000;

  @override
  String get ilikeOperator => 'LIKE';

  @override
  bool get lowerIlikeOperands => true;

  @override
  String get likeEscapeClause => " ESCAPE '\\'";

  @override
  String projectColumn(String sql, SqlType<dynamic> type) => sql;

  @override
  String explainSql(String sql, {required bool analyze}) {
    if (analyze) {
      throw const OrmUnsupportedFeature(
        'SQLite does not support EXPLAIN ANALYZE; use explain() without '
        'analyze or EXPLAIN QUERY PLAN.',
      );
    }
    return 'EXPLAIN QUERY PLAN $sql';
  }

  @override
  String explainRowText(Map<String, Object?> row) => '${row['detail'] ?? ''}';

  @override
  void validateTable(TableMetadata table) {
    final schema = table.schema;
    if (schema != null &&
        schema.isNotEmpty &&
        schema != 'public' &&
        schema != 'main') {
      throw OrmUnsupportedFeature(
        'SQLite does not support schema "$schema" on table "${table.name}". '
        'Use the default schema or PostgreSQL.',
      );
    }
    if (table.indexes.isNotEmpty) {
      throw OrmUnsupportedFeature(
        'SQLite does not support vector indexes '
        '(${table.indexes.map((index) => index.name).join(', ')}).',
      );
    }
    for (final column in table.columns) {
      final sqlName = column.sqlType.sqlName.toLowerCase();
      if (column.sqlType.vectorDimension != null ||
          sqlName.startsWith('vector')) {
        throw OrmUnsupportedFeature(
          'SQLite does not support the pgvector column '
          '"${table.name}"."${column.name}". Use PostgreSQL or remove the '
          '@Column.vector/@VectorIndex declaration.',
        );
      }
      if (sqlName == 'int4range' || sqlName == 'tstzrange') {
        throw OrmUnsupportedFeature(
          'SQLite does not support the range column '
          '"${table.name}"."${column.name}" ($sqlName). Use PostgreSQL.',
        );
      }
      if (column.autoIncrement) {
        if (!column.primaryKey ||
            table.primaryKey.length != 1 ||
            !_isIntegerType(sqlName)) {
          throw OrmUnsupportedFeature(
            'SQLite only supports AUTOINCREMENT on a single-column INTEGER '
            'primary key ("${table.name}"."${column.name}").',
          );
        }
      }
    }
  }

  @override
  Future<Set<String>> existingColumns(
    SqlExecutor executor,
    String table, {
    String? schema,
  }) async {
    final physical = physicalTableName(table);
    final rows = await executor.query('PRAGMA table_info(${quote(physical)})');
    return {for (final row in rows) row['name'] as String};
  }

  @override
  String createTableSql(TableSchema table) {
    final inlinePrimaryKey = table.primaryKey.length == 1;
    final definitions = [
      for (final column in table.columns)
        columnDdl(column, inlinePrimaryKey: inlinePrimaryKey),
      if (table.primaryKey.length > 1)
        'PRIMARY KEY (${table.primaryKey.map(quote).join(', ')})',
    ];
    return 'CREATE TABLE IF NOT EXISTS '
        '${qualifiedTable(table.name, table.schema)} '
        '(\n  ${definitions.join(',\n  ')}\n)';
  }

  @override
  String columnDdl(ColumnSchema column, {required bool inlinePrimaryKey}) {
    final type = _columnType(column);
    final parts = <String>[quote(column.name), type];
    if (column.autoIncrement) {
      if (!column.primaryKey || !inlinePrimaryKey) {
        throw OrmUnsupportedFeature(
          'SQLite only supports AUTOINCREMENT on a single-column primary key '
          '("${column.name}").',
        );
      }
      if (type != 'INTEGER') {
        throw OrmUnsupportedFeature(
          'SQLite AUTOINCREMENT requires an INTEGER primary key '
          '("${column.name}" is $type).',
        );
      }
      parts.add('PRIMARY KEY AUTOINCREMENT');
    } else {
      if (column.primaryKey && inlinePrimaryKey) parts.add('PRIMARY KEY');
      if (!column.nullable) parts.add('NOT NULL');
    }
    if (column.unique && !column.primaryKey) parts.add('UNIQUE');
    if (column.defaultValue != null) {
      parts.add('DEFAULT ${_literal(column.defaultValue)}');
    }
    final check = _checkConstraint(column);
    if (check != null) parts.add(check);
    return parts.join(' ');
  }

  @override
  String addColumnSql(String table, ColumnSchema column, {String? schema}) {
    if (column.primaryKey || column.autoIncrement) {
      throw OrmUnsupportedFeature(
        'SQLite cannot add a PRIMARY KEY/AUTOINCREMENT column '
        '("${column.name}") to an existing table; rebuild the table instead.',
      );
    }
    if (column.unique) {
      throw OrmUnsupportedFeature(
        'SQLite cannot add a UNIQUE column ("${column.name}") to an existing '
        'table; rebuild the table instead.',
      );
    }
    return 'ALTER TABLE ${qualifiedTable(table, schema ?? 'public')} '
        'ADD COLUMN ${columnDdl(column, inlinePrimaryKey: false)}';
  }

  @override
  String dropColumnSql(String table, String column, {String? schema}) =>
      'ALTER TABLE ${qualifiedTable(table, schema ?? 'public')} '
      'DROP COLUMN ${quote(column)}';

  @override
  String dropTableSql(String table, {String? schema}) =>
      'DROP TABLE IF EXISTS ${qualifiedTable(table, schema ?? 'public')}';

  @override
  String createVectorIndexSql({
    required String table,
    String? schema,
    required IndexSpec index,
    int? dimension,
  }) {
    throw OrmUnsupportedFeature(
      'SQLite does not support pgvector indexes ("${index.name}").',
    );
  }

  @override
  String dropIndexSql(String name, {String? schema}) =>
      'DROP INDEX IF EXISTS ${qualifiedIndex(name, schema ?? 'public')}';

  @override
  String createEnumTypeSql(NativeEnumType type) {
    throw OrmUnsupportedFeature(
      'SQLite does not support native enum types (${type.sqlName}); '
      'enum columns are stored as TEXT with a CHECK constraint.',
    );
  }

  @override
  String dropEnumTypeSql(NativeEnumType type) {
    throw OrmUnsupportedFeature(
      'SQLite does not support native enum types (${type.sqlName}).',
    );
  }

  @override
  String migrationTableDdl(String qualifiedTable) =>
      'CREATE TABLE IF NOT EXISTS $qualifiedTable ('
      '"version" INTEGER PRIMARY KEY, '
      '"name" TEXT NOT NULL DEFAULT \'\', '
      '"checksum" TEXT NOT NULL DEFAULT \'\', '
      '"applied_at" INTEGER NOT NULL DEFAULT '
      "(CAST(strftime('%s','now') AS INTEGER) * 1000))";

  @override
  String addMigrationChecksumDdl(String qualifiedTable) =>
      'ALTER TABLE $qualifiedTable '
      'ADD COLUMN "checksum" TEXT NOT NULL DEFAULT \'\'';

  String _columnType(ColumnSchema column) {
    if (column.enumType != null) return 'TEXT';
    final type = column.sqlType.toLowerCase();
    if (type.startsWith('vector')) {
      throw OrmUnsupportedFeature(
        'SQLite does not support vector columns (${column.name}: '
        '${column.sqlType}).',
      );
    }
    if (type == 'int4range' || type == 'tstzrange') {
      throw OrmUnsupportedFeature(
        'SQLite does not support range columns (${column.name}: '
        '${column.sqlType}).',
      );
    }
    if (type.startsWith('varchar')) return 'TEXT';
    if (type == 'bigint' ||
        type == 'integer' ||
        type == 'boolean' ||
        type == 'timestamptz' ||
        type == 'date') {
      return 'INTEGER';
    }
    if (type == 'double precision') return 'REAL';
    if (type == 'bytea') return 'BLOB';
    if (type == 'numeric' || type.startsWith('numeric(')) return 'NUMERIC';
    if (type == 'text' ||
        type == 'uuid' ||
        type == 'inet' ||
        type == 'jsonb' ||
        type.endsWith('[]')) {
      return 'TEXT';
    }
    return column.sqlType;
  }

  String? _checkConstraint(ColumnSchema column) {
    final enumType = column.enumType;
    if (enumType != null && enumType.values.isNotEmpty) {
      final values = enumType.values.map(_literal).join(', ');
      return 'CHECK (${quote(column.name)} IN ($values))';
    }
    final match = RegExp(r'^varchar\((\d+)\)$').firstMatch(column.sqlType);
    if (match != null) {
      final length = int.parse(match.group(1)!);
      return 'CHECK (length(${quote(column.name)}) <= $length)';
    }
    return null;
  }

  bool _isIntegerType(String sqlName) =>
      sqlName == 'bigint' || sqlName == 'integer';
}

String _literal(Object? value) {
  if (value == null) return 'NULL';
  if (value is bool) return value ? '1' : '0';
  if (value is num) return value.toString();
  return "'${value.toString().replaceAll("'", "''")}'";
}
