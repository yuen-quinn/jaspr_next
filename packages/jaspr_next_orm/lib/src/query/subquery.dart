import '../metadata/column_ref.dart';
import 'expression.dart';
import 'query_spec.dart';

/// `column IN (subquery)` / `column NOT IN (subquery)`.
final class InSubqueryExpr<T> extends BaseExpr<bool> {
  const InSubqueryExpr(this.column, this.subquery, {required this.negated});
  final ColumnRef<T> column;
  final QuerySpec<dynamic> subquery;
  final bool negated;

  @override
  void writeSql(SqlWriter writer) {
    column.writeSql(writer);
    writer.write(negated ? ' NOT IN (' : ' IN (');
    final child = SqlWriter.fork(writer, tableAliases: subquery.tableAliases);
    subquery.writeSelectSql(child, child.dialect);
    writer.write('${child.toString()})');
  }
}

/// `EXISTS (subquery)` / `NOT EXISTS (subquery)`.
final class ExistsExpr extends BaseExpr<bool> {
  const ExistsExpr(this.subquery, {required this.negated});
  final QuerySpec<dynamic> subquery;
  final bool negated;

  @override
  void writeSql(SqlWriter writer) {
    writer.write(negated ? 'NOT EXISTS (' : 'EXISTS (');
    final child = SqlWriter.fork(writer, tableAliases: subquery.tableAliases);
    subquery.writeSelectSql(child, child.dialect);
    writer.write('${child.toString()})');
  }
}

extension ColumnSubquery<T> on ColumnRef<T> {
  Expr<bool> inSubquery(QuerySpec<dynamic> subquery) =>
      InSubqueryExpr<T>(this, subquery, negated: false);
  Expr<bool> notInSubquery(QuerySpec<dynamic> subquery) =>
      InSubqueryExpr<T>(this, subquery, negated: true);
}

Expr<bool> exists(QuerySpec<dynamic> subquery) =>
    ExistsExpr(subquery, negated: false);
Expr<bool> notExists(QuerySpec<dynamic> subquery) =>
    ExistsExpr(subquery, negated: true);
