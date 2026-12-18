import '../query/expression.dart';
import '../query/join_query.dart';
import '../query/query.dart';
import '../runtime/session.dart';
import 'column_ref.dart';
import 'index_spec.dart';
import 'relation.dart';
import 'table_metadata.dart';

/// Raw values produced by a generated insert DTO, keyed by column name.
abstract interface class InsertDto<T> {
  Map<String, Object?> toRow();
}

/// Raw values produced by a generated patch DTO, keyed by column name.
abstract interface class PatchDto<T> {
  Map<String, Object?> toRow();
}

/// Base class for generated table gateways.
abstract class DbTable<T, C extends DbTable<T, C, Cols>, Cols>
    implements TableMetadata {
  DbTable({
    required this.name,
    this.schema = 'public',
    this.alias,
    required List<ColumnRef<dynamic>> columns,
  }) : _columns = List.unmodifiable(columns);

  @override
  final String name;
  @override
  final String? schema;
  final String? alias;
  final List<ColumnRef<dynamic>> _columns;

  /// Typed columns for this table (generated).
  Cols get cols;

  @override
  List<ColumnRef<dynamic>> get columns => _columns;

  @override
  String get qualifiedName =>
      schema == null || schema!.isEmpty ? name : '$schema.$name';

  late final Map<String, ColumnRef<dynamic>> _columnMap = {
    for (final column in _columns) column.name: column,
  };

  ColumnRef<dynamic>? columnByName(String name) => _columnMap[name];

  @override
  List<ColumnRef<dynamic>> get primaryKey =>
      _columns.where((c) => c.primaryKey).toList(growable: false);

  ColumnRef<dynamic>? _first(bool Function(ColumnRef<dynamic>) test) =>
      _columns.where(test).firstOrNull;

  @override
  ColumnRef<dynamic>? get versionColumn => _first((c) => c.version);
  @override
  ColumnRef<dynamic>? get createdAtColumn => _first((c) => c.createdAt);
  @override
  ColumnRef<dynamic>? get updatedAtColumn => _first((c) => c.updatedAt);
  @override
  ColumnRef<dynamic>? get deletedAtColumn => _first((c) => c.deletedAt);
  @override
  bool get hasSoftDelete => deletedAtColumn != null;
  bool get hasCompositePrimaryKey => primaryKey.length > 1;

  /// Relations declared on this table (generated).
  List<RelationRef<dynamic, dynamic, dynamic>> get relations => const [];

  /// pgvector indexes declared on this table (generated).
  @override
  List<IndexSpec> get indexes => const [];

  /// Decodes the entity from a database row.
  T fromRow(Map<String, Object?> row);

  /// The concrete table type (the generated class).
  C get self => this as C;

  C get _concrete => this as C;

  /// Returns a typed alias of this table for self-joins.
  C as(String alias);

  Query<T, C, Cols> all() => Query<T, C, Cols>(_concrete, cols);

  /// Untyped query used internally for relation loading and cascade saves.
  DynamicQuery dynamicAll() => DynamicQuery(this);
  Query<T, C, Cols> where(Expr<bool> Function(Cols cols) build) =>
      Query<T, C, Cols>(_concrete, cols).where(build);
  Future<int> count() => all().count();

  Query<R, C, Cols> _projected<R>(
    List<Expr<dynamic>> expressions,
    R Function(List<Object?>) mapper,
  ) => Query<R, C, Cols>.projected(_concrete, cols, expressions, mapper);

  Query<R, C, Cols> select<R>(Expr<R> Function(Cols cols) build) =>
      _projected([build(cols)], (v) => v[0] as R);

  Query<(A, B), C, Cols> select2<A, B>(
    (Expr<A>, Expr<B>) Function(Cols cols) build,
  ) {
    final (a, b) = build(cols);
    return _projected([a, b], (v) => (v[0] as A, v[1] as B));
  }

  Query<(A, B, D), C, Cols> select3<A, B, D>(
    (Expr<A>, Expr<B>, Expr<D>) Function(Cols cols) build,
  ) {
    final (a, b, d) = build(cols);
    return _projected([a, b, d], (v) => (v[0] as A, v[1] as B, v[2] as D));
  }

  Query<(A, B, D, E), C, Cols> select4<A, B, D, E>(
    (Expr<A>, Expr<B>, Expr<D>, Expr<E>) Function(Cols cols) build,
  ) {
    final (a, b, d, e) = build(cols);
    return _projected([
      a,
      b,
      d,
      e,
    ], (v) => (v[0] as A, v[1] as B, v[2] as D, v[3] as E));
  }

  /// Starts a typed join.
  Query2<T, T, C, Cols, B, CB, ColsB>
  join<B, CB extends DbTable<B, CB, ColsB>, ColsB>(
    DbTable<B, CB, ColsB> right, {
    required Expr<bool> Function(Cols left, ColsB right) on,
    JoinType type = JoinType.inner,
  }) => Query2<T, T, C, Cols, B, CB, ColsB>(
    _concrete,
    cols,
    right as CB,
    right.cols,
    joinType: type,
    on: on,
  );

  Query2<T, T, C, Cols, B, CB, ColsB>
  leftJoin<B, CB extends DbTable<B, CB, ColsB>, ColsB>(
    DbTable<B, CB, ColsB> right, {
    required Expr<bool> Function(Cols left, ColsB right) on,
  }) => join<B, CB, ColsB>(right, on: on, type: JoinType.left);

  Query2<T, T, C, Cols, B, CB, ColsB>
  rightJoin<B, CB extends DbTable<B, CB, ColsB>, ColsB>(
    DbTable<B, CB, ColsB> right, {
    required Expr<bool> Function(Cols left, ColsB right) on,
  }) => join<B, CB, ColsB>(right, on: on, type: JoinType.right);

  Query2<T, T, C, Cols, B, CB, ColsB>
  fullJoin<B, CB extends DbTable<B, CB, ColsB>, ColsB>(
    DbTable<B, CB, ColsB> right, {
    required Expr<bool> Function(Cols left, ColsB right) on,
  }) => join<B, CB, ColsB>(right, on: on, type: JoinType.full);

  Query2<T, T, C, Cols, B, CB, ColsB> crossJoin<
    B,
    CB extends DbTable<B, CB, ColsB>,
    ColsB
  >(DbTable<B, CB, ColsB> right) => join<B, CB, ColsB>(
    right,
    on: (_, _) => const TruthExpr(),
    type: JoinType.cross,
  );

  Future<T> insert(InsertDto<T> values, {OrmSession? session}) =>
      (session ?? OrmSession.current).insert(this, values);

  Future<List<T>> insertAll(
    List<InsertDto<T>> values, {
    int batchSize = 500,
    OrmSession? session,
  }) => (session ?? OrmSession.current).insertAll(
    this,
    values,
    batchSize: batchSize,
  );

  Future<List<T>> upsert(
    List<InsertDto<T>> values, {
    required List<ColumnRef<dynamic>> Function(Cols cols) conflict,
    required List<ColumnRef<dynamic>> Function(Cols cols) update,
    OrmSession? session,
  }) => (session ?? OrmSession.current).upsert(
    this,
    values,
    conflictColumns: conflict(cols),
    updateColumns: update(cols),
  );
}
