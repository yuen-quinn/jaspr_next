import '../dialect/postgres_dialect.dart';
import '../metadata/column_ref.dart';
import '../metadata/table_metadata.dart';
import 'expression.dart';

/// Common surface implemented by single-table and joined SELECT queries.
abstract interface class QuerySpec<R> {
  Map<String, String> get tableAliases;
  void writeSelectSql(SqlWriter writer, PostgresDialect dialect);
  void writeCountSql(SqlWriter writer, PostgresDialect dialect);
  void writeWhereSql(SqlWriter writer, PostgresDialect dialect);
  R mapRow(Map<String, Object?> row);
}


/// Join query surface used by joined UPDATE/DELETE statements.
abstract interface class JoinMutableQuery {
  TableMetadata get targetTable;
  Map<String, String> get tableAliases;
  Expr<bool>? get whereExpr;
  bool get includeDeleted;
  bool get onlyDeleted;
  bool get allowAllMutation;
  bool get hardDeleteMode;
  int? get expectedVersion;

  /// Writes a SELECT of [keyColumns] from the joined query (used as a key
  /// subquery for UPDATE/DELETE on the left table).
  void writeKeySelectSql(
    SqlWriter writer,
    PostgresDialect dialect,
    List<ColumnRef<dynamic>> keyColumns,
  );
}
