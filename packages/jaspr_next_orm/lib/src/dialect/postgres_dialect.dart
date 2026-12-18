import '../query/expression.dart';

final Map<String, String> _quoteCache = {};

/// PostgreSQL SQL rendering rules.
final class PostgresDialect {
  const PostgresDialect({this.tablePrefix = ''});

  /// Prefix applied to physical table and index names.
  final String tablePrefix;

  String quote(String identifier) =>
      _quoteCache[identifier] ??= quotePostgresIdentifier(identifier);

  String placeholder(int index) => '\$$index';

  /// Prefixes a logical table name with [tablePrefix].
  String physicalTableName(String name) => '$tablePrefix$name';

  /// Prefixes a logical index name with [tablePrefix].
  String physicalIndexName(String name) => '$tablePrefix$name';

  /// Quotes a schema-qualified identifier without applying [tablePrefix].
  String qualifiedName(String name, String? schema) =>
      schema == null || schema.isEmpty
      ? quote(name)
      : '${quote(schema)}.${quote(name)}';

  /// Quotes a schema-qualified physical table name.
  String qualifiedTable(String name, String? schema) =>
      qualifiedName(physicalTableName(name), schema);

  /// Quotes a schema-qualified physical index name.
  String qualifiedIndex(String name, String? schema) =>
      qualifiedName(physicalIndexName(name), schema);
}
