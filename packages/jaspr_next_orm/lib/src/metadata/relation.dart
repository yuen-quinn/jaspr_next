import '../query/expression.dart';
import 'table_metadata.dart';

/// Kind of declared entity relation.
enum RelationKind { manyToOne, oneToMany, oneToOne, manyToMany }

/// A typed relation declaration generated for a table.
///
/// The callbacks use `Object?` so the runtime can operate on relations without
/// knowing the concrete entity types; generated code supplies typed closures.
final class RelationRef<Parent, Child, ChildCols>
    implements RelationSelectionLike {
  RelationRef({
    required this.name,
    required this.kind,
    required this.isInverse,
    required this.isMany,
    required this.sourceColumn,
    required this.targetColumn,
    required this.sourceAlias,
    required this.through,
    required this.throughSourceColumn,
    required this.throughTargetColumn,
    required this.sourceTable,
    required this.targetTable,
    required this.childCols,
    required this.sourceValue,
    required this.targetValue,
    required this.readValue,
    required this.attachValue,
    this.setSourceForeignKey,
    this.setTargetForeignKey,
    this.targetSave,
  });

  /// Dart field name on the source entity (e.g. `posts`).
  final String name;
  final RelationKind kind;

  /// True for the inverse side of a OneToOne declaration (`mappedBy`).
  final bool isInverse;

  /// True when the relation value is a list.
  final bool isMany;

  /// Column on the source table used to join (FK for owning ManyToOne, key for
  /// OneToMany / inverse relations).
  final String sourceColumn;

  /// Column on the target table used to join.
  final String targetColumn;
  final String? sourceAlias;
  final String? through;
  final String? throughSourceColumn;
  final String? throughTargetColumn;
  final TableMetadata Function() sourceTable;
  final TableMetadata Function() targetTable;
  final ChildCols Function() childCols;

  final Object? Function(Object? parent) sourceValue;
  final Object? Function(Object? child) targetValue;
  final Object? Function(Object? parent) readValue;
  final Object? Function(Object? parent, Object? value) attachValue;
  final Object? Function(Object? parent, Object? key)? setSourceForeignKey;
  final Object? Function(Object? child, Object? key)? setTargetForeignKey;
  final Future<Object?> Function(
    Object? child, {
    bool cascade,
    Object? session,
  })?
  targetSave;

  bool get sourceHoldsForeignKey =>
      kind == RelationKind.manyToOne ||
      (kind == RelationKind.oneToOne && !isInverse);

  /// Loads this relation lazily for [parent] (to-one returns a single entity or
  /// null; to-many returns a list).
  Future<Object?> load(Object? parent, {Object? session}) =>
      throw UnsupportedError('Relation loading is implemented by OrmSession.');

  /// Nested include specification for this relation.
  RelationSelection<ChildCols> include(
    List<RelationSelectionLike> Function(ChildCols cols) build,
  ) => RelationSelection<ChildCols>(
    this,
    children: build(childCols()).map((e) => e.asSelection()).toList(),
    filter: null,
  );

  /// Filters the included relation with a child predicate.
  RelationSelection<ChildCols> where(
    Expr<bool> Function(ChildCols cols) build,
  ) => RelationSelection<ChildCols>(
    this,
    children: const [],
    filter: build(childCols()),
  );

  /// `EXISTS` over the related rows.
  Expr<bool> any(Expr<bool> Function(ChildCols cols) build) =>
      _RelationExistsExpr<ChildCols>(this, build(childCols()), negated: false);

  /// `NOT EXISTS` over the related rows.
  Expr<bool> none(Expr<bool> Function(ChildCols cols) build) =>
      _RelationExistsExpr<ChildCols>(this, build(childCols()), negated: true);

  /// `NOT EXISTS` a related row that violates [build].
  Expr<bool> every(Expr<bool> Function(ChildCols cols) build) =>
      _RelationExistsExpr<ChildCols>(
        this,
        build(childCols()).not(),
        negated: true,
      );

  @override
  RelationSelection<ChildCols> asSelection() =>
      RelationSelection<ChildCols>(this, children: const [], filter: null);
}

/// One node in an include tree.
final class RelationSelection<ChildCols> implements RelationSelectionLike {
  RelationSelection(this.relation, {this.children = const [], this.filter});

  final RelationRef<dynamic, dynamic, ChildCols> relation;
  final List<RelationSelection<dynamic>> children;
  final Expr<bool>? filter;

  RelationSelection<ChildCols> include(
    List<RelationSelectionLike> Function(ChildCols cols) build,
  ) => RelationSelection<ChildCols>(
    relation,
    children: build(relation.childCols()).map((e) => e.asSelection()).toList(),
    filter: filter,
  );

  RelationSelection<ChildCols> where(
    Expr<bool> Function(ChildCols cols) build,
  ) => RelationSelection<ChildCols>(
    relation,
    children: children,
    filter: build(relation.childCols()),
  );

  @override
  RelationSelection<ChildCols> asSelection() => this;
}

abstract interface class RelationSelectionLike {
  RelationSelection<dynamic> asSelection();
}

final class _RelationExistsExpr<ChildCols> extends BaseExpr<bool> {
  const _RelationExistsExpr(
    this.ref,
    this.childCondition, {
    required this.negated,
  });

  final RelationRef<dynamic, dynamic, ChildCols> ref;
  final Expr<bool> childCondition;
  final bool negated;

  @override
  void writeSql(SqlWriter writer) {
    final dialect = writer.dialect;
    final target = ref.targetTable();
    final subAlias = 'nj_rel_${_relCounter++}';
    final outerAlias =
        writer.aliasFor(ref.sourceTable().name) ??
        ref.sourceAlias ??
        writer.rootAlias ??
        't0';
    if (negated) writer.write('NOT ');
    writer.write('EXISTS (SELECT 1 FROM ');
    if (ref.through != null) {
      final (schema, table) = _splitQualified(ref.through!);
      final joinAlias = 'nj_rel_j_${_relCounter++}';
      writer.write(
        '${dialect.qualifiedTable(table, schema)} AS ${dialect.quote(joinAlias)} '
        'JOIN ${dialect.qualifiedTable(target.name, target.schema)} AS ${dialect.quote(subAlias)} '
        'ON ${dialect.quote(subAlias)}.${dialect.quote(ref.targetColumn)} = '
        '${dialect.quote(joinAlias)}.${dialect.quote(ref.throughTargetColumn!)} '
        'WHERE ${dialect.quote(joinAlias)}.${dialect.quote(ref.throughSourceColumn!)} = ',
      );
    } else {
      writer.write(
        '${dialect.qualifiedTable(target.name, target.schema)} AS ${dialect.quote(subAlias)} '
        'WHERE ${dialect.quote(subAlias)}.${dialect.quote(ref.targetColumn)} = ',
      );
    }
    writer.write(
      '${dialect.quote(outerAlias)}.${dialect.quote(ref.sourceColumn)}',
    );
    final childWriter = SqlWriter.fork(
      writer,
      tableAliases: {target.name: subAlias},
    );
    childCondition.writeSql(childWriter);
    final childSql = childWriter.toString();
    if (childSql.isNotEmpty) {
      writer.write(' AND ($childSql)');
    }
    writer.write(')');
  }
}

int _relCounter = 0;

(String?, String) _splitQualified(String name) {
  final index = name.indexOf('.');
  if (index < 0) return (null, name);
  return (name.substring(0, index), name.substring(index + 1));
}
