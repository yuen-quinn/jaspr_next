import '../query/expression.dart';

final Map<String, String> _quoteCache = {};

/// PostgreSQL SQL rendering rules.
final class PostgresDialect {
  const PostgresDialect();

  String quote(String identifier) =>
      _quoteCache[identifier] ??= quotePostgresIdentifier(identifier);

  String placeholder(int index) => '\$$index';

  String qualifiedTable(String name, String? schema) =>
      schema == null || schema.isEmpty
      ? quote(name)
      : '${quote(schema)}.${quote(name)}';
}
