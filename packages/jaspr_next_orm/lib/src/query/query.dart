import '../dialect/postgres_dialect.dart';
import '../metadata/db_table.dart';
import '../metadata/relation.dart';
import '../runtime/session.dart';
import 'expression.dart';
import 'select_query.dart';
import 'sql_builder.dart';

/// A typed SELECT query over one table.
final class Query<R, C extends DbTable<dynamic, dynamic, Cols>, Cols>
    extends SelectQuery<R> {
  Query(this.table, this.cols);

  Query.projected(
    this.table,
    this.cols,
    List<Expr<dynamic>>? projections,
    R Function(List<Object?> values)? mapper,
  ) {
    projectionExpressions = projections;
    projectionMapper = mapper;
  }

  final C table;
  final Cols cols;

  bool get hasProjection => projectionExpressions != null;

  /// Attaches related entities (supports nested includes).
  Query<R, C, Cols> include(
    List<RelationSelectionLike> Function(Cols cols) build,
  ) {
    includes.addAll(build(cols).map((selection) => selection.asSelection()));
    return this;
  }

  Query<R, C, Cols> where(Expr<bool> Function(Cols cols) build) {
    final expression = build(cols);
    whereExpr = combineAnd(whereExpr, expression);
    return this;
  }

  Query<R, C, Cols> orderBy(Order Function(Cols cols) build) {
    orders.add(build(cols));
    return this;
  }

  Query<R, C, Cols> groupBy(List<Expr<dynamic>> Function(Cols cols) build) {
    groupByExpressions.addAll(build(cols));
    return this;
  }

  Query<R, C, Cols> having(Expr<bool> Function(Cols cols) build) {
    final expression = build(cols);
    havingExpr = combineAnd(havingExpr, expression);
    return this;
  }

  /// Adds a version predicate and throws [OrmOptimisticLockException] when the
  /// update matches no row.
  Query<R, C, Cols> expectVersion(int version) {
    final column = table.versionColumn;
    if (column == null) {
      throw StateError('Table "${table.name}" has no @Version column.');
    }
    expectedVersion = version;
    final predicate = column.eq(version);
    whereExpr = combineAnd(whereExpr, predicate);
    return this;
  }

  /// Cursor pagination by the single primary key (typically Snowflake).
  Future<CursorPage<R>> cursorPage({
    required int limit,
    Object? after,
    bool ascending = true,
    OrmSession? session,
  }) async {
    if (limit <= 0) throw ArgumentError.value(limit, 'limit');
    if (projectionExpressions != null) {
      throw StateError('cursorPage requires a full-entity query.');
    }
    if (table.hasCompositePrimaryKey) {
      throw StateError(
        'cursorPage does not support composite primary keys yet.',
      );
    }
    if (orders.isNotEmpty) {
      throw StateError(
        'cursorPage currently supports primary-key ordering only. '
        'Remove orderBy(...) or use offset pagination.',
      );
    }
    final pk = table.columnByName(table.primaryKey.single.name)!;
    final copy = _copy()..limitCount = limit + 1;
    copy.orders.add(Order(pk, ascending: ascending));
    if (after != null) {
      final predicate = ascending ? pk.gt(after) : pk.lt(after);
      copy.whereExpr = combineAnd(copy.whereExpr, predicate);
    }
    final rows = await (session ?? OrmSession.current).fetchRows(copy);
    final hasMore = rows.length > limit;
    final visible = hasMore ? rows.sublist(0, limit) : rows;
    return CursorPage<R>(
      items: [for (final row in visible) copy.mapRow(row)],
      nextCursor: hasMore ? visible.last[pk.name] : null,
      hasMore: hasMore,
    );
  }

  Query<R2, C, Cols> _selectWith<R2>(
    List<Expr<dynamic>> expressions,
    R2 Function(List<Object?>) mapper,
  ) {
    final q = Query<R2, C, Cols>.projected(table, cols, expressions, mapper);
    q.copyStateFrom(this);
    q
      ..projectionExpressions = expressions
      ..projectionMapper = mapper
      .._copyQueryState(this);
    return q;
  }

  Query<R2, C, Cols> select<R2>(Expr<R2> Function(Cols cols) build) =>
      _selectWith([build(cols)], (v) => v[0] as R2);

  Query<(A, B), C, Cols> select2<A, B>(
    (Expr<A>, Expr<B>) Function(Cols cols) build,
  ) {
    final (a, b) = build(cols);
    return _selectWith([a, b], (v) => (v[0] as A, v[1] as B));
  }

  Query<(A, B, D), C, Cols> select3<A, B, D>(
    (Expr<A>, Expr<B>, Expr<D>) Function(Cols cols) build,
  ) {
    final (a, b, d) = build(cols);
    return _selectWith([a, b, d], (v) => (v[0] as A, v[1] as B, v[2] as D));
  }

  Query<(A, B, D, E), C, Cols> select4<A, B, D, E>(
    (Expr<A>, Expr<B>, Expr<D>, Expr<E>) Function(Cols cols) build,
  ) {
    final (a, b, d, e) = build(cols);
    return _selectWith([
      a,
      b,
      d,
      e,
    ], (v) => (v[0] as A, v[1] as B, v[2] as D, v[3] as E));
  }

  Future<R> first({OrmSession? session}) async {
    final row = await firstOrNull(session: session);
    if (row == null) {
      throw StateError('Expected at least one row from table "${table.name}".');
    }
    return row;
  }

  Future<bool> exists({OrmSession? session}) async =>
      (await super.count(session: session)) > 0;

  Future<int> update(PatchDto<dynamic> values, {OrmSession? session}) =>
      (session ?? OrmSession.current).updateQuery<R, C, Cols>(this, values);

  Future<int> delete({OrmSession? session}) =>
      (session ?? OrmSession.current).deleteQuery<R, C, Cols>(this);

  @override
  Map<String, String> get tableAliases => {table.name: _alias};

  String get _alias => table.alias ?? 't0';
  String get rootAlias => _alias;

  @override
  void writeSelectSql(SqlWriter writer, PostgresDialect dialect) {
    writeProjectionList(
      writer,
      dialect,
      entityColumns: table.columns,
      projections: projectionExpressions,
      distinct: distinct,
    );
    writer.write(
      ' FROM ${dialect.qualifiedTable(table.name, table.schema)} AS ${dialect.quote(_alias)}',
    );
    writeWhereSql(writer, dialect);
    writeTail(writer);
  }

  @override
  void writeCountSql(SqlWriter writer, PostgresDialect dialect) {
    writer.write('SELECT COUNT(*) AS "c"');
    writer.write(
      ' FROM ${dialect.qualifiedTable(table.name, table.schema)} AS ${dialect.quote(_alias)}',
    );
    writeWhereSql(writer, dialect);
  }

  @override
  void writeWhereSql(SqlWriter writer, PostgresDialect dialect) {
    final conditions = <void Function(SqlWriter)>[
      if (whereExpr != null) (w) => whereExpr!.writeSql(w),
      if (table.hasSoftDelete && !includeDeleted && !hardDeleteMode)
        (w) => writeSoftDeleteCondition(
          w,
          dialect,
          table,
          _alias,
          includeDeleted: includeDeleted,
          onlyDeleted: onlyDeleted,
        ),
    ];
    writeWhereClause(writer, conditions);
  }

  @override
  R mapRow(Map<String, Object?> row) {
    final projections = projectionExpressions;
    if (projections == null) return table.fromRow(row) as R;
    return projectionMapper!([
      for (var i = 0; i < projections.length; i++)
        projections[i].decodeValue(row['v$i']),
    ]);
  }

  Query<R, C, Cols> _copy() {
    final copy =
        Query<R, C, Cols>.projected(
            table,
            cols,
            projectionExpressions,
            projectionMapper,
          )
          ..copyStateFrom(this)
          .._copyQueryState(this);
    return copy;
  }

  void _copyQueryState(Query other) {}
}

/// A cursor page. [nextCursor] is the last primary key value when more rows exist.
final class CursorPage<T> {
  const CursorPage({
    required this.items,
    required this.nextCursor,
    required this.hasMore,
  });
  final List<T> items;
  final Object? nextCursor;
  final bool hasMore;
}

/// Untyped query used internally for relation loading and cascade saves.
final class DynamicQuery extends SelectQuery<dynamic> {
  DynamicQuery(this.table);

  final DbTable<dynamic, dynamic, dynamic> table;

  String get rootAlias => table.alias ?? 't0';

  @override
  Map<String, String> get tableAliases => {table.name: rootAlias};

  @override
  void writeSelectSql(SqlWriter writer, PostgresDialect dialect) {
    writeProjectionList(
      writer,
      dialect,
      entityColumns: table.columns,
      projections: null,
      distinct: distinct,
    );
    writer.write(
      ' FROM ${dialect.qualifiedTable(table.name, table.schema)} AS ${dialect.quote(rootAlias)}',
    );
    writeWhereSql(writer, dialect);
    writeTail(writer);
  }

  @override
  void writeCountSql(SqlWriter writer, PostgresDialect dialect) {
    writer.write('SELECT COUNT(*) AS "c"');
    writer.write(
      ' FROM ${dialect.qualifiedTable(table.name, table.schema)} AS ${dialect.quote(rootAlias)}',
    );
    writeWhereSql(writer, dialect);
  }

  @override
  void writeWhereSql(SqlWriter writer, PostgresDialect dialect) {
    writeWhereClause(writer, [
      if (whereExpr != null) (w) => whereExpr!.writeSql(w),
      if (table.hasSoftDelete && !includeDeleted)
        (w) => writeSoftDeleteCondition(
          w,
          dialect,
          table,
          rootAlias,
          includeDeleted: includeDeleted,
          onlyDeleted: onlyDeleted,
        ),
    ]);
  }

  @override
  dynamic mapRow(Map<String, Object?> row) => table.fromRow(row);
}
