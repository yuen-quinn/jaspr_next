import '../types/sql_type.dart';

/// SQL rendering rules and feature capabilities for one database engine.
///
/// This is the query-level surface; DDL and schema introspection live on
/// [SqlDdlDialect] so the query layer does not depend on `schema/`.
abstract interface class SqlDialect {
  /// Human-readable engine name, used in error messages.
  String get name;

  String quote(String identifier);

  /// The placeholder for parameter [index] (1-based).
  String placeholder(int index);

  /// Prefixes a logical table name with the configured table prefix.
  String physicalTableName(String name);

  /// Prefixes a logical index name with the configured table prefix.
  String physicalIndexName(String name);

  /// Quotes a schema-qualified identifier without applying the table prefix.
  String qualifiedName(String name, String? schema);

  /// Quotes a schema-qualified physical table name.
  String qualifiedTable(String name, String? schema);

  /// Quotes a schema-qualified physical index name.
  String qualifiedIndex(String name, String? schema);

  bool get supportsSchemas;

  bool get supportsVector;

  bool get supportsNativeEnums;

  bool get supportsRowLocks;

  bool get supportsAlterColumn;

  bool get supportsAddColumnIfNotExists;

  bool get supportsDropTableCascade;

  /// Number of bind parameters the engine accepts in one statement.
  int get parameterBudget;

  /// The case-insensitive pattern operator (`ILIKE` on PostgreSQL).
  String get ilikeOperator;

  /// Whether `ilike` must wrap both operands in `LOWER(...)`.
  bool get lowerIlikeOperands;

  /// Suffix appended to `LIKE`/`ILIKE` expressions.
  String get likeEscapeClause;

  /// Optionally wraps a projected column (PostgreSQL wraps `inet` in `host`).
  String projectColumn(String sql, SqlType<dynamic> type);

  /// Builds the statement used by [explainQuery].
  String explainSql(String sql, {required bool analyze});

  /// Converts one explain row into a line of text.
  String explainRowText(Map<String, Object?> row);
}
