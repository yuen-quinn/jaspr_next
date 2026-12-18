import '../dialect/postgres_dialect.dart';
import '../metadata/column_ref.dart';
import '../metadata/table_metadata.dart';
import 'expression.dart';

void writeWhereClause(
  SqlWriter writer,
  List<void Function(SqlWriter writer)> conditions,
) {
  if (conditions.isEmpty) return;
  writer.write(' WHERE ');
  for (var i = 0; i < conditions.length; i++) {
    if (i > 0) writer.write(' AND ');
    writer.write('(');
    conditions[i](writer);
    writer.write(')');
  }
}

/// Adds the soft-delete predicate for [table] using [alias].
void writeSoftDeleteCondition(
  SqlWriter writer,
  PostgresDialect dialect,
  TableMetadata table,
  String alias, {
  required bool includeDeleted,
  required bool onlyDeleted,
}) {
  if (!table.hasSoftDelete || includeDeleted) return;
  writer.write(
    '${dialect.quote(alias)}.${dialect.quote(table.deletedAtColumn!.name)} '
    '${onlyDeleted ? 'IS NOT NULL' : 'IS NULL'}',
  );
}

/// Writes the SELECT projection list for entity or expression queries.
void writeProjectionList(
  SqlWriter writer,
  PostgresDialect dialect, {
  required List<ColumnRef<dynamic>> entityColumns,
  required List<Expr<dynamic>>? projections,
  bool distinct = false,
}) {
  writer.write('SELECT ${distinct ? 'DISTINCT ' : ''}');
  if (projections == null) {
    for (var i = 0; i < entityColumns.length; i++) {
      if (i > 0) writer.write(', ');
      final column = entityColumns[i];
      column.writeSql(writer);
      writer.write(' AS ${dialect.quote(column.name)}');
    }
  } else {
    for (var i = 0; i < projections.length; i++) {
      if (i > 0) writer.write(', ');
      projections[i].writeSql(writer);
      writer.write(' AS ${dialect.quote('v$i')}');
    }
  }
}
