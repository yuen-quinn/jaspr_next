import '../dialect/postgres_dialect.dart';
import '../metadata/column_ref.dart';
import '../metadata/db_table.dart';
import '../metadata/table_metadata.dart';
import '../runtime/session.dart';
import 'expression.dart';
import 'query_spec.dart';
import 'select_query.dart';
import 'sql_builder.dart';

/// Join kind.
enum JoinType { inner, left, right, full, cross }

String _joinKeyword(JoinType type) => switch (type) {
  JoinType.inner => 'INNER JOIN',
  JoinType.left => 'LEFT JOIN',
  JoinType.right => 'RIGHT JOIN',
  JoinType.full => 'FULL JOIN',
  JoinType.cross => 'CROSS JOIN',
};

String _aliasOf(DbTable<dynamic, dynamic, dynamic> table, int index) =>
    table.alias ?? 't$index';

Map<String, String> _joinAliases(List<(String, String?, String)> tables) {
  final map = <String, String>{};
  final unaliasedNames = <String>{};
  final usedAliases = <String>{};
  for (final (name, alias, positional) in tables) {
    final effective = alias ?? positional;
    if (!usedAliases.add(effective)) {
      throw StateError('Duplicate table alias "$effective" in join.');
    }
    if (alias == null) {
      if (!unaliasedNames.add(name)) {
        throw StateError(
          'Self-joins require an alias: use $name.as("...") for one side.',
        );
      }
      map[name] = effective;
    }
  }
  return map;
}

void _writeJoinTail(
  SelectQuery<dynamic> query,
  SqlWriter writer,
  PostgresDialect dialect, {
  required List<DbTable<dynamic, dynamic, dynamic>> tables,
  required List<String> aliases,
  required List<JoinType> joinTypes,
  required List<Expr<bool> Function()> joins,
}) {
  writer.write(
    ' FROM ${dialect.qualifiedTable(tables.first.name, tables.first.schema)} AS ${dialect.quote(aliases.first)}',
  );
  for (var i = 1; i < tables.length; i++) {
    final type = joinTypes[i - 1];
    writer.write(
      ' ${_joinKeyword(type)} '
      '${dialect.qualifiedTable(tables[i].name, tables[i].schema)} AS ${dialect.quote(aliases[i])}',
    );
    if (type != JoinType.cross) {
      writer.write(' ON ');
      joins[i - 1]().writeSql(writer);
    }
  }
}

void _writeJoinWhere(
  SqlWriter writer,
  PostgresDialect dialect, {
  required SelectQuery<dynamic> query,
  required List<DbTable<dynamic, dynamic, dynamic>> tables,
  required List<String> aliases,
}) {
  final conditions = <void Function(SqlWriter)>[
    if (query.whereExpr != null) (w) => query.whereExpr!.writeSql(w),
    for (var i = 0; i < tables.length; i++)
      if (!query.includeDeleted && tables[i].hasSoftDelete)
        (w) => writeSoftDeleteCondition(
          w,
          dialect,
          tables[i],
          aliases[i],
          includeDeleted: query.includeDeleted,
          onlyDeleted: query.onlyDeleted,
        ),
  ];
  writeWhereClause(writer, conditions);
}

/// A typed two-table query.
final class Query2<
  R,
  A,
  CA extends DbTable<A, CA, ColsA>,
  ColsA,
  B,
  CB extends DbTable<B, CB, ColsB>,
  ColsB
>
    extends SelectQuery<R>
    implements JoinMutableQuery {
  Query2(
    this.left,
    this.leftCols,
    this.right,
    this.rightCols, {
    required this.joinType,
    required this.on,
  });

  final CA left;
  final ColsA leftCols;
  final CB right;
  final ColsB rightCols;
  final JoinType joinType;
  final Expr<bool> Function(ColsA left, ColsB right) on;

  String get leftAlias => _aliasOf(left, 0);
  String get rightAlias => _aliasOf(right, 1);

  @override
  TableMetadata get targetTable => left;

  @override
  Map<String, String> get tableAliases => _joinAliases([
    (left.name, left.alias, 't0'),
    (right.name, right.alias, 't1'),
  ]);

  Query2<R, A, CA, ColsA, B, CB, ColsB> where(
    Expr<bool> Function(ColsA left, ColsB right) build,
  ) {
    final expression = build(leftCols, rightCols);
    whereExpr = combineAnd(whereExpr, expression);
    return this;
  }

  Query2<R, A, CA, ColsA, B, CB, ColsB> orderBy(
    Order Function(ColsA left, ColsB right) build,
  ) {
    orders.add(build(leftCols, rightCols));
    return this;
  }

  Query2<R, A, CA, ColsA, B, CB, ColsB> groupBy(
    List<Expr<dynamic>> Function(ColsA left, ColsB right) build,
  ) {
    groupByExpressions.addAll(build(leftCols, rightCols));
    return this;
  }

  Query2<R, A, CA, ColsA, B, CB, ColsB> having(
    Expr<bool> Function(ColsA left, ColsB right) build,
  ) {
    final expression = build(leftCols, rightCols);
    havingExpr = combineAnd(havingExpr, expression);
    return this;
  }

  Query2<R, A, CA, ColsA, B, CB, ColsB> expectVersion(int version) {
    final column = left.versionColumn;
    if (column == null) {
      throw StateError('Table "${left.name}" has no @Version column.');
    }
    expectedVersion = version;
    whereExpr = combineAnd(whereExpr, column.eq(version));
    return this;
  }

  /// Adds a third table joined on a predicate that can reference all three.
  Query3<R, A, CA, ColsA, B, CB, ColsB, D, CD, ColsD>
  join<D, CD extends DbTable<D, CD, ColsD>, ColsD>(
    DbTable<D, CD, ColsD> third, {
    required Expr<bool> Function(ColsA left, ColsB middle, ColsD right) on,
    JoinType type = JoinType.inner,
  }) => Query3(
    left,
    leftCols,
    right,
    rightCols,
    third as CD,
    third.cols,
    joinType: joinType,
    on: this.on,
    secondJoinType: type,
    secondOn: on,
  );

  Query3<R, A, CA, ColsA, B, CB, ColsB, D, CD, ColsD>
  leftJoin<D, CD extends DbTable<D, CD, ColsD>, ColsD>(
    DbTable<D, CD, ColsD> third, {
    required Expr<bool> Function(ColsA left, ColsB middle, ColsD right) on,
  }) => join<D, CD, ColsD>(third, on: on, type: JoinType.left);

  Query3<R, A, CA, ColsA, B, CB, ColsB, D, CD, ColsD>
  rightJoin<D, CD extends DbTable<D, CD, ColsD>, ColsD>(
    DbTable<D, CD, ColsD> third, {
    required Expr<bool> Function(ColsA left, ColsB middle, ColsD right) on,
  }) => join<D, CD, ColsD>(third, on: on, type: JoinType.right);

  Query3<R, A, CA, ColsA, B, CB, ColsB, D, CD, ColsD>
  fullJoin<D, CD extends DbTable<D, CD, ColsD>, ColsD>(
    DbTable<D, CD, ColsD> third, {
    required Expr<bool> Function(ColsA left, ColsB middle, ColsD right) on,
  }) => join<D, CD, ColsD>(third, on: on, type: JoinType.full);

  Query3<R, A, CA, ColsA, B, CB, ColsB, D, CD, ColsD> crossJoin<
    D,
    CD extends DbTable<D, CD, ColsD>,
    ColsD
  >(DbTable<D, CD, ColsD> third) => join<D, CD, ColsD>(
    third,
    on: (_, _, _) => const TruthExpr(),
    type: JoinType.cross,
  );

  Query2<R2, A, CA, ColsA, B, CB, ColsB> _toProjection<R2>(
    List<Expr<dynamic>> projections,
    R2 Function(List<Object?> values) mapper,
  ) {
    final query = Query2<R2, A, CA, ColsA, B, CB, ColsB>(
      left,
      leftCols,
      right,
      rightCols,
      joinType: joinType,
      on: on,
    );
    query.copyStateFrom(this);
    query
      ..projectionExpressions = projections
      ..projectionMapper = mapper;
    return query;
  }

  Query2<R2, A, CA, ColsA, B, CB, ColsB> select<R2>(
    Expr<R2> Function(ColsA left, ColsB right) build,
  ) => _toProjection([build(leftCols, rightCols)], (v) => v[0] as R2);

  Query2<(A1, B1), A, CA, ColsA, B, CB, ColsB> select2<A1, B1>(
    (Expr<A1>, Expr<B1>) Function(ColsA left, ColsB right) build,
  ) {
    final (a, b) = build(leftCols, rightCols);
    return _toProjection([a, b], (v) => (v[0] as A1, v[1] as B1));
  }

  Query2<(A1, B1, D1), A, CA, ColsA, B, CB, ColsB> select3<A1, B1, D1>(
    (Expr<A1>, Expr<B1>, Expr<D1>) Function(ColsA left, ColsB right) build,
  ) {
    final (a, b, d) = build(leftCols, rightCols);
    return _toProjection([
      a,
      b,
      d,
    ], (v) => (v[0] as A1, v[1] as B1, v[2] as D1));
  }

  Query2<(A1, B1, D1, E1), A, CA, ColsA, B, CB, ColsB> select4<A1, B1, D1, E1>(
    (Expr<A1>, Expr<B1>, Expr<D1>, Expr<E1>) Function(ColsA left, ColsB right)
    build,
  ) {
    final (a, b, d, e) = build(leftCols, rightCols);
    return _toProjection([
      a,
      b,
      d,
      e,
    ], (v) => (v[0] as A1, v[1] as B1, v[2] as D1, v[3] as E1));
  }

  @override
  void writeSelectSql(SqlWriter writer, PostgresDialect dialect) {
    writeProjectionList(
      writer,
      dialect,
      entityColumns: left.columns,
      projections: projectionExpressions,
      distinct: distinct,
    );
    _writeJoinFrom(writer, dialect);
    writeWhereSql(writer, dialect);
    writeTail(writer);
  }

  @override
  void writeCountSql(SqlWriter writer, PostgresDialect dialect) {
    writer.write('SELECT COUNT(*) AS "c"');
    _writeJoinFrom(writer, dialect);
    writeWhereSql(writer, dialect);
  }

  void _writeJoinFrom(SqlWriter writer, PostgresDialect dialect) {
    writer.write(
      ' FROM ${dialect.qualifiedTable(left.name, left.schema)} AS ${dialect.quote(leftAlias)}'
      ' ${_joinKeyword(joinType)} '
      '${dialect.qualifiedTable(right.name, right.schema)} AS ${dialect.quote(rightAlias)}',
    );
    if (joinType != JoinType.cross) {
      writer.write(' ON ');
      on(leftCols, rightCols).writeSql(writer);
    }
  }

  @override
  void writeWhereSql(SqlWriter writer, PostgresDialect dialect) {
    final conditions = <void Function(SqlWriter)>[
      if (whereExpr != null) (w) => whereExpr!.writeSql(w),
      if (!includeDeleted && left.hasSoftDelete)
        (w) => writeSoftDeleteCondition(
          w,
          dialect,
          left,
          leftAlias,
          includeDeleted: false,
          onlyDeleted: onlyDeleted,
        ),
      if (!includeDeleted && right.hasSoftDelete)
        (w) => writeSoftDeleteCondition(
          w,
          dialect,
          right,
          rightAlias,
          includeDeleted: false,
          onlyDeleted: onlyDeleted,
        ),
    ];
    writeWhereClause(writer, conditions);
  }

  @override
  void writeKeySelectSql(
    SqlWriter writer,
    PostgresDialect dialect,
    List<ColumnRef<dynamic>> keyColumns,
  ) {
    writer.write('SELECT ');
    for (var i = 0; i < keyColumns.length; i++) {
      if (i > 0) writer.write(', ');
      keyColumns[i].writeSql(writer);
    }
    _writeJoinFrom(writer, dialect);
    writeWhereSql(writer, dialect);
  }

  @override
  R mapRow(Map<String, Object?> row) {
    final projections = projectionExpressions;
    if (projections == null) return left.fromRow(row) as R;
    return projectionMapper!([
      for (var i = 0; i < projections.length; i++)
        projections[i].decodeValue(row['v$i']),
    ]);
  }

  Future<int> update(PatchDto<A> values, {OrmSession? session}) =>
      (session ?? OrmSession.current).updateJoinQuery(this, values);

  Future<int> delete({OrmSession? session}) =>
      (session ?? OrmSession.current).deleteJoinQuery(this);
}

/// A typed three-table query.
final class Query3<
  R,
  A,
  CA extends DbTable<A, CA, ColsA>,
  ColsA,
  B,
  CB extends DbTable<B, CB, ColsB>,
  ColsB,
  C,
  CC extends DbTable<C, CC, ColsC>,
  ColsC
>
    extends SelectQuery<R>
    implements JoinMutableQuery {
  Query3(
    this.left,
    this.leftCols,
    this.middle,
    this.middleCols,
    this.right,
    this.rightCols, {
    required this.joinType,
    required this.on,
    required this.secondJoinType,
    required this.secondOn,
  });

  final CA left;
  final ColsA leftCols;
  final CB middle;
  final ColsB middleCols;
  final CC right;
  final ColsC rightCols;
  final JoinType joinType;
  final Expr<bool> Function(ColsA left, ColsB middle) on;
  final JoinType secondJoinType;
  final Expr<bool> Function(ColsA left, ColsB middle, ColsC right) secondOn;

  String get leftAlias => _aliasOf(left, 0);
  String get middleAlias => _aliasOf(middle, 1);
  String get rightAlias => _aliasOf(right, 2);

  @override
  TableMetadata get targetTable => left;

  @override
  Map<String, String> get tableAliases => _joinAliases([
    (left.name, left.alias, 't0'),
    (middle.name, middle.alias, 't1'),
    (right.name, right.alias, 't2'),
  ]);

  List<DbTable<dynamic, dynamic, dynamic>> get _tables => [left, middle, right];
  List<String> get _aliases => [leftAlias, middleAlias, rightAlias];

  Query3<R, A, CA, ColsA, B, CB, ColsB, C, CC, ColsC> where(
    Expr<bool> Function(ColsA left, ColsB middle, ColsC right) build,
  ) {
    final expression = build(leftCols, middleCols, rightCols);
    whereExpr = combineAnd(whereExpr, expression);
    return this;
  }

  Query3<R, A, CA, ColsA, B, CB, ColsB, C, CC, ColsC> orderBy(
    Order Function(ColsA left, ColsB middle, ColsC right) build,
  ) {
    orders.add(build(leftCols, middleCols, rightCols));
    return this;
  }

  Query3<R, A, CA, ColsA, B, CB, ColsB, C, CC, ColsC> groupBy(
    List<Expr<dynamic>> Function(ColsA left, ColsB middle, ColsC right) build,
  ) {
    groupByExpressions.addAll(build(leftCols, middleCols, rightCols));
    return this;
  }

  Query3<R, A, CA, ColsA, B, CB, ColsB, C, CC, ColsC> having(
    Expr<bool> Function(ColsA left, ColsB middle, ColsC right) build,
  ) {
    final expression = build(leftCols, middleCols, rightCols);
    havingExpr = combineAnd(havingExpr, expression);
    return this;
  }

  Query3<R, A, CA, ColsA, B, CB, ColsB, C, CC, ColsC> expectVersion(
    int version,
  ) {
    final column = left.versionColumn;
    if (column == null) {
      throw StateError('Table "${left.name}" has no @Version column.');
    }
    expectedVersion = version;
    whereExpr = combineAnd(whereExpr, column.eq(version));
    return this;
  }

  /// Adds a fourth table joined on a predicate that can reference all four.
  Query4<R, A, CA, ColsA, B, CB, ColsB, C, CC, ColsC, D, CD, ColsD>
  join<D, CD extends DbTable<D, CD, ColsD>, ColsD>(
    DbTable<D, CD, ColsD> fourth, {
    required Expr<bool> Function(ColsA a, ColsB b, ColsC c, ColsD d) on,
    JoinType type = JoinType.inner,
  }) => Query4(
    left,
    leftCols,
    middle,
    middleCols,
    right,
    rightCols,
    fourth as CD,
    fourth.cols,
    joinTypes: [joinType, secondJoinType, type],
    on1: this.on,
    on2: secondOn,
    on3: on,
  );

  Query4<R, A, CA, ColsA, B, CB, ColsB, C, CC, ColsC, D, CD, ColsD>
  leftJoin<D, CD extends DbTable<D, CD, ColsD>, ColsD>(
    DbTable<D, CD, ColsD> fourth, {
    required Expr<bool> Function(ColsA a, ColsB b, ColsC c, ColsD d) on,
  }) => join<D, CD, ColsD>(fourth, on: on, type: JoinType.left);

  Query4<R, A, CA, ColsA, B, CB, ColsB, C, CC, ColsC, D, CD, ColsD> crossJoin<
    D,
    CD extends DbTable<D, CD, ColsD>,
    ColsD
  >(DbTable<D, CD, ColsD> fourth) => join<D, CD, ColsD>(
    fourth,
    on: (_, _, _, _) => const TruthExpr(),
    type: JoinType.cross,
  );

  Query3<R2, A, CA, ColsA, B, CB, ColsB, C, CC, ColsC> _toProjection<R2>(
    List<Expr<dynamic>> projections,
    R2 Function(List<Object?> values) mapper,
  ) {
    final query = Query3<R2, A, CA, ColsA, B, CB, ColsB, C, CC, ColsC>(
      left,
      leftCols,
      middle,
      middleCols,
      right,
      rightCols,
      joinType: joinType,
      on: on,
      secondJoinType: secondJoinType,
      secondOn: secondOn,
    );
    query.copyStateFrom(this);
    query
      ..projectionExpressions = projections
      ..projectionMapper = mapper;
    return query;
  }

  Query3<R2, A, CA, ColsA, B, CB, ColsB, C, CC, ColsC> select<R2>(
    Expr<R2> Function(ColsA left, ColsB middle, ColsC right) build,
  ) => _toProjection([
    build(leftCols, middleCols, rightCols),
  ], (v) => v[0] as R2);

  Query3<(A1, B1), A, CA, ColsA, B, CB, ColsB, C, CC, ColsC> select2<A1, B1>(
    (Expr<A1>, Expr<B1>) Function(ColsA left, ColsB middle, ColsC right) build,
  ) {
    final (a, b) = build(leftCols, middleCols, rightCols);
    return _toProjection([a, b], (v) => (v[0] as A1, v[1] as B1));
  }

  Query3<(A1, B1, D1), A, CA, ColsA, B, CB, ColsB, C, CC, ColsC>
  select3<A1, B1, D1>(
    (Expr<A1>, Expr<B1>, Expr<D1>) Function(
      ColsA left,
      ColsB middle,
      ColsC right,
    )
    build,
  ) {
    final (a, b, d) = build(leftCols, middleCols, rightCols);
    return _toProjection([
      a,
      b,
      d,
    ], (v) => (v[0] as A1, v[1] as B1, v[2] as D1));
  }

  Query3<(A1, B1, D1, E1), A, CA, ColsA, B, CB, ColsB, C, CC, ColsC>
  select4<A1, B1, D1, E1>(
    (Expr<A1>, Expr<B1>, Expr<D1>, Expr<E1>) Function(
      ColsA left,
      ColsB middle,
      ColsC right,
    )
    build,
  ) {
    final (a, b, d, e) = build(leftCols, middleCols, rightCols);
    return _toProjection([
      a,
      b,
      d,
      e,
    ], (v) => (v[0] as A1, v[1] as B1, v[2] as D1, v[3] as E1));
  }

  void _writeFrom(SqlWriter writer, PostgresDialect dialect) {
    _writeJoinTail(
      this,
      writer,
      dialect,
      tables: _tables,
      aliases: _aliases,
      joinTypes: [joinType, secondJoinType],
      joins: [
        () => on(leftCols, middleCols),
        () => secondOn(leftCols, middleCols, rightCols),
      ],
    );
  }

  @override
  void writeSelectSql(SqlWriter writer, PostgresDialect dialect) {
    writeProjectionList(
      writer,
      dialect,
      entityColumns: left.columns,
      projections: projectionExpressions,
      distinct: distinct,
    );
    _writeFrom(writer, dialect);
    writeWhereSql(writer, dialect);
    writeTail(writer);
  }

  @override
  void writeCountSql(SqlWriter writer, PostgresDialect dialect) {
    writer.write('SELECT COUNT(*) AS "c"');
    _writeFrom(writer, dialect);
    writeWhereSql(writer, dialect);
  }

  @override
  void writeWhereSql(SqlWriter writer, PostgresDialect dialect) {
    _writeJoinWhere(
      writer,
      dialect,
      query: this,
      tables: _tables,
      aliases: _aliases,
    );
  }

  @override
  void writeKeySelectSql(
    SqlWriter writer,
    PostgresDialect dialect,
    List<ColumnRef<dynamic>> keyColumns,
  ) {
    writer.write('SELECT ');
    for (var i = 0; i < keyColumns.length; i++) {
      if (i > 0) writer.write(', ');
      keyColumns[i].writeSql(writer);
    }
    _writeFrom(writer, dialect);
    writeWhereSql(writer, dialect);
  }

  @override
  R mapRow(Map<String, Object?> row) {
    final projections = projectionExpressions;
    if (projections == null) return left.fromRow(row) as R;
    return projectionMapper!([
      for (var i = 0; i < projections.length; i++)
        projections[i].decodeValue(row['v$i']),
    ]);
  }

  Future<int> update(PatchDto<A> values, {OrmSession? session}) =>
      (session ?? OrmSession.current).updateJoinQuery(this, values);

  Future<int> delete({OrmSession? session}) =>
      (session ?? OrmSession.current).deleteJoinQuery(this);
}

/// A typed four-table query.
final class Query4<
  R,
  A,
  CA extends DbTable<A, CA, ColsA>,
  ColsA,
  B,
  CB extends DbTable<B, CB, ColsB>,
  ColsB,
  C,
  CC extends DbTable<C, CC, ColsC>,
  ColsC,
  D,
  CD extends DbTable<D, CD, ColsD>,
  ColsD
>
    extends SelectQuery<R>
    implements JoinMutableQuery {
  Query4(
    this.left,
    this.leftCols,
    this.t1,
    this.t1Cols,
    this.t2,
    this.t2Cols,
    this.t3,
    this.t3Cols, {
    required this.joinTypes,
    required this.on1,
    required this.on2,
    required this.on3,
  });

  final CA left;
  final ColsA leftCols;
  final CB t1;
  final ColsB t1Cols;
  final CC t2;
  final ColsC t2Cols;
  final CD t3;
  final ColsD t3Cols;
  final List<JoinType> joinTypes;
  final Expr<bool> Function(ColsA, ColsB) on1;
  final Expr<bool> Function(ColsA, ColsB, ColsC) on2;
  final Expr<bool> Function(ColsA, ColsB, ColsC, ColsD) on3;

  @override
  TableMetadata get targetTable => left;

  @override
  Map<String, String> get tableAliases => _joinAliases([
    (left.name, left.alias, 't0'),
    (t1.name, t1.alias, 't1'),
    (t2.name, t2.alias, 't2'),
    (t3.name, t3.alias, 't3'),
  ]);

  List<DbTable<dynamic, dynamic, dynamic>> get _tables => [left, t1, t2, t3];
  List<String> get _aliases => [
    _aliasOf(left, 0),
    _aliasOf(t1, 1),
    _aliasOf(t2, 2),
    _aliasOf(t3, 3),
  ];

  Query4<R, A, CA, ColsA, B, CB, ColsB, C, CC, ColsC, D, CD, ColsD> where(
    Expr<bool> Function(ColsA a, ColsB b, ColsC c, ColsD d) build,
  ) {
    whereExpr = combineAnd(whereExpr, build(leftCols, t1Cols, t2Cols, t3Cols));
    return this;
  }

  Query4<R, A, CA, ColsA, B, CB, ColsB, C, CC, ColsC, D, CD, ColsD> orderBy(
    Order Function(ColsA a, ColsB b, ColsC c, ColsD d) build,
  ) {
    orders.add(build(leftCols, t1Cols, t2Cols, t3Cols));
    return this;
  }

  Query4<R, A, CA, ColsA, B, CB, ColsB, C, CC, ColsC, D, CD, ColsD> groupBy(
    List<Expr<dynamic>> Function(ColsA a, ColsB b, ColsC c, ColsD d) build,
  ) {
    groupByExpressions.addAll(build(leftCols, t1Cols, t2Cols, t3Cols));
    return this;
  }

  Query4<R, A, CA, ColsA, B, CB, ColsB, C, CC, ColsC, D, CD, ColsD> having(
    Expr<bool> Function(ColsA a, ColsB b, ColsC c, ColsD d) build,
  ) {
    havingExpr = combineAnd(
      havingExpr,
      build(leftCols, t1Cols, t2Cols, t3Cols),
    );
    return this;
  }

  Query4<R, A, CA, ColsA, B, CB, ColsB, C, CC, ColsC, D, CD, ColsD>
  expectVersion(int version) {
    final column = left.versionColumn;
    if (column == null) {
      throw StateError('Table "${left.name}" has no @Version column.');
    }
    expectedVersion = version;
    whereExpr = combineAnd(whereExpr, column.eq(version));
    return this;
  }

  Query4<R2, A, CA, ColsA, B, CB, ColsB, C, CC, ColsC, D, CD, ColsD>
  _toProjection<R2>(
    List<Expr<dynamic>> projections,
    R2 Function(List<Object?>) mapper,
  ) {
    final query =
        Query4<R2, A, CA, ColsA, B, CB, ColsB, C, CC, ColsC, D, CD, ColsD>(
          left,
          leftCols,
          t1,
          t1Cols,
          t2,
          t2Cols,
          t3,
          t3Cols,
          joinTypes: joinTypes,
          on1: on1,
          on2: on2,
          on3: on3,
        );
    query.copyStateFrom(this);
    query
      ..projectionExpressions = projections
      ..projectionMapper = mapper;
    return query;
  }

  Query4<R2, A, CA, ColsA, B, CB, ColsB, C, CC, ColsC, D, CD, ColsD> select<R2>(
    Expr<R2> Function(ColsA a, ColsB b, ColsC c, ColsD d) build,
  ) => _toProjection([
    build(leftCols, t1Cols, t2Cols, t3Cols),
  ], (v) => v[0] as R2);

  Query4<(A1, B1), A, CA, ColsA, B, CB, ColsB, C, CC, ColsC, D, CD, ColsD>
  select2<A1, B1>(
    (Expr<A1>, Expr<B1>) Function(ColsA a, ColsB b, ColsC c, ColsD d) build,
  ) {
    final (a, b) = build(leftCols, t1Cols, t2Cols, t3Cols);
    return _toProjection([a, b], (v) => (v[0] as A1, v[1] as B1));
  }

  Query4<(A1, B1, D1), A, CA, ColsA, B, CB, ColsB, C, CC, ColsC, D, CD, ColsD>
  select3<A1, B1, D1>(
    (Expr<A1>, Expr<B1>, Expr<D1>) Function(ColsA a, ColsB b, ColsC c, ColsD d)
    build,
  ) {
    final (a, b, d) = build(leftCols, t1Cols, t2Cols, t3Cols);
    return _toProjection([
      a,
      b,
      d,
    ], (v) => (v[0] as A1, v[1] as B1, v[2] as D1));
  }

  Query4<
    (A1, B1, D1, E1),
    A,
    CA,
    ColsA,
    B,
    CB,
    ColsB,
    C,
    CC,
    ColsC,
    D,
    CD,
    ColsD
  >
  select4<A1, B1, D1, E1>(
    (Expr<A1>, Expr<B1>, Expr<D1>, Expr<E1>) Function(
      ColsA a,
      ColsB b,
      ColsC c,
      ColsD d,
    )
    build,
  ) {
    final (a, b, d, e) = build(leftCols, t1Cols, t2Cols, t3Cols);
    return _toProjection([
      a,
      b,
      d,
      e,
    ], (v) => (v[0] as A1, v[1] as B1, v[2] as D1, v[3] as E1));
  }

  void _writeFrom(SqlWriter writer, PostgresDialect dialect) {
    _writeJoinTail(
      this,
      writer,
      dialect,
      tables: _tables,
      aliases: _aliases,
      joinTypes: joinTypes,
      joins: [
        () => on1(leftCols, t1Cols),
        () => on2(leftCols, t1Cols, t2Cols),
        () => on3(leftCols, t1Cols, t2Cols, t3Cols),
      ],
    );
  }

  @override
  void writeSelectSql(SqlWriter writer, PostgresDialect dialect) {
    writeProjectionList(
      writer,
      dialect,
      entityColumns: left.columns,
      projections: projectionExpressions,
      distinct: distinct,
    );
    _writeFrom(writer, dialect);
    writeWhereSql(writer, dialect);
    writeTail(writer);
  }

  @override
  void writeCountSql(SqlWriter writer, PostgresDialect dialect) {
    writer.write('SELECT COUNT(*) AS "c"');
    _writeFrom(writer, dialect);
    writeWhereSql(writer, dialect);
  }

  @override
  void writeWhereSql(SqlWriter writer, PostgresDialect dialect) {
    _writeJoinWhere(
      writer,
      dialect,
      query: this,
      tables: _tables,
      aliases: _aliases,
    );
  }

  @override
  void writeKeySelectSql(
    SqlWriter writer,
    PostgresDialect dialect,
    List<ColumnRef<dynamic>> keyColumns,
  ) {
    writer.write('SELECT ');
    for (var i = 0; i < keyColumns.length; i++) {
      if (i > 0) writer.write(', ');
      keyColumns[i].writeSql(writer);
    }
    _writeFrom(writer, dialect);
    writeWhereSql(writer, dialect);
  }

  @override
  R mapRow(Map<String, Object?> row) {
    final projections = projectionExpressions;
    if (projections == null) return left.fromRow(row) as R;
    return projectionMapper!([
      for (var i = 0; i < projections.length; i++)
        projections[i].decodeValue(row['v$i']),
    ]);
  }

  Future<int> update(PatchDto<A> values, {OrmSession? session}) =>
      (session ?? OrmSession.current).updateJoinQuery(this, values);

  Future<int> delete({OrmSession? session}) =>
      (session ?? OrmSession.current).deleteJoinQuery(this);
}
