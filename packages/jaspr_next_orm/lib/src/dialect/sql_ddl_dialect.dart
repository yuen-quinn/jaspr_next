import '../driver/sql_executor.dart';
import '../metadata/index_spec.dart';
import '../metadata/table_metadata.dart';
import '../schema/schema.dart';
import '../types/sql_type.dart';
import 'sql_dialect.dart';

/// DDL, schema introspection and migration-table rules for one engine.
abstract interface class SqlDdlDialect implements SqlDialect {
  /// Throws when [table] uses a feature this engine cannot represent.
  void validateTable(TableMetadata table);

  /// Returns the physical column names of [table] (logical name, prefixed here).
  Future<Set<String>> existingColumns(
    SqlExecutor executor,
    String table, {
    String? schema,
  });

  String createTableSql(TableSchema table);

  String columnDdl(ColumnSchema column, {required bool inlinePrimaryKey});

  String addColumnSql(String table, ColumnSchema column, {String? schema});

  String dropColumnSql(String table, String column, {String? schema});

  String dropTableSql(String table, {String? schema});

  /// Builds a pgvector index statement. Engines without vector support throw.
  String createVectorIndexSql({
    required String table,
    String? schema,
    required IndexSpec index,
    int? dimension,
  });

  String dropIndexSql(String name, {String? schema});

  String createEnumTypeSql(NativeEnumType type);

  String dropEnumTypeSql(NativeEnumType type);

  /// The `CREATE TABLE` statement for the migration history table.
  String migrationTableDdl(String qualifiedTable);

  /// The statement adding the `checksum` column to an older history table.
  String addMigrationChecksumDdl(String qualifiedTable);
}
