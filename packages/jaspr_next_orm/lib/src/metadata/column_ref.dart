import '../annotations/annotations.dart';
import '../query/expression.dart';
import '../types/sql_type.dart';
import '../types/vector.dart';

/// A typed reference to a database column.
final class ColumnRef<T> extends BaseExpr<T> {
  ColumnRef({
    required this.name,
    required this.sqlType,
    this.tableName = '',
    this.schema,
    this.alias,
    this.nullable = false,
    this.hidden = false,
    this.unique = false,
    this.primaryKey = false,
    this.autoIncrement = false,
    this.version = false,
    this.createdAt = false,
    this.updatedAt = false,
    this.deletedAt = false,
    this.defaultValue,
    this.idStrategy,
  });

  final String name;
  final SqlType<dynamic> sqlType;
  final String tableName;
  final String? schema, alias;
  final bool nullable, hidden, unique, primaryKey, autoIncrement;
  final bool version, createdAt, updatedAt, deletedAt;
  final Object? defaultValue;
  final IdStrategy? idStrategy;

  @override
  void writeSql(SqlWriter writer) {
    final qualifier = alias ?? writer.aliasFor(tableName) ?? writer.rootAlias;
    final sql = qualifier == null || qualifier.isEmpty
        ? writer.quote(name)
        : '${writer.quote(qualifier)}.${writer.quote(name)}';
    writer.write(writer.dialect.projectColumn(sql, sqlType));
  }

  @override
  T decodeValue(Object? value) => decode(value);

  T decode(Object? value) {
    if (value == null) {
      if (nullable) return null as T;
      throw FormatException('Column "$name" is NOT NULL but the row was null');
    }
    if (sqlType.identityDecode && value is T) return value as T;
    return sqlType.decode(value) as T;
  }

  Object? encode(T value) => sqlType.encodeDynamic(value);
  Object? encodeValue(Object? value) => sqlType.encodeDynamic(value);

  Expr<bool> eq(Object? value) => value == null
      ? isNull()
      : _compare('=', value is Expr<T> ? value : _value(value as T));
  Expr<bool> ne(Object? value) => value == null
      ? isNotNull()
      : _compare('<>', value is Expr<T> ? value : _value(value as T));

  Expr<bool> _compare(String op, Expr<T> right) => _Fn((w) {
    w.write('(');
    writeSql(w);
    w.write(' $op ');
    right.writeSql(w);
    w.write(')');
  });

  Expr<bool> gt(T value) => _compare('>', _value(value));
  Expr<bool> gte(T value) => _compare('>=', _value(value));
  Expr<bool> lt(T value) => _compare('<', _value(value));
  Expr<bool> lte(T value) => _compare('<=', _value(value));

  Expr<bool> inList(List<T> values) => _inList(values, negated: false);
  Expr<bool> notInList(List<T> values) => _inList(values, negated: true);

  Expr<bool> _inList(List<T> values, {required bool negated}) => _Fn((w) {
    if (values.isEmpty) {
      w.write(negated ? 'TRUE' : 'FALSE');
      return;
    }
    w.write('(');
    writeSql(w);
    w.write(negated ? ' NOT IN (' : ' IN (');
    for (var i = 0; i < values.length; i++) {
      if (i > 0) w.write(', ');
      w.write(
        w.addParameter(
          encode(values[i]),
          type: sqlType.driverType,
          hidden: hidden,
        ),
      );
    }
    w.write('))');
  });

  /// Untyped IN list for runtime relation loading.
  Expr<bool> inListDynamic(List<Object?> values, {bool negated = false}) =>
      _Fn((w) {
        if (values.isEmpty) {
          w.write(negated ? 'TRUE' : 'FALSE');
          return;
        }
        w.write('(');
        writeSql(w);
        w.write(negated ? ' NOT IN (' : ' IN (');
        for (var i = 0; i < values.length; i++) {
          if (i > 0) w.write(', ');
          w.write(
            w.addParameter(
              sqlType.encodeDynamic(values[i]),
              type: sqlType.driverType,
              hidden: hidden,
            ),
          );
        }
        w.write('))');
      });

  Expr<bool> isNull() => _Fn((w) {
    w.write('(');
    writeSql(w);
    w.write(' IS NULL)');
  });
  Expr<bool> isNotNull() => _Fn((w) {
    w.write('(');
    writeSql(w);
    w.write(' IS NOT NULL)');
  });

  ValueExpr<T> _value(T value) => ValueExpr<T>(
    value,
    encode: sqlType.encodeDynamic,
    driverType: sqlType.driverType,
    hidden: hidden,
  );

  Expr<bool> between(T lower, T upper) => gte(lower) & lte(upper);
  Expr<bool> notBetween(T lower, T upper) => lt(lower) | gt(upper);

  Order asc({bool? nullsFirst}) =>
      Order(this, ascending: true, nullsFirst: nullsFirst);
  Order desc({bool? nullsFirst}) =>
      Order(this, ascending: false, nullsFirst: nullsFirst);

  @override
  String toString() => '$tableName.$name';
}

/// Distance expressions for pgvector columns (nullable columns included).
extension VectorColumnExpressions on ColumnRef<Vector?> {
  void _checkDimension(Vector vector) {
    final dimension = sqlType.vectorDimension;
    if (dimension != null && vector.dimension != dimension) {
      throw ArgumentError.value(
        vector.dimension,
        'vector',
        'column "$tableName.$name" expects a $dimension-dimensional vector',
      );
    }
  }

  /// Distance to [vector] using [metric] (defaults to L2).
  Expr<double> distanceTo(
    Vector vector, {
    VectorMetric metric = VectorMetric.l2,
  }) {
    _checkDimension(vector);
    return _VectorDistanceExpr(this, vector, metric);
  }

  Expr<double> l2DistanceTo(Vector vector) =>
      distanceTo(vector, metric: VectorMetric.l2);

  Expr<double> cosineDistanceTo(Vector vector) =>
      distanceTo(vector, metric: VectorMetric.cosine);

  /// Negated inner product (`<#>`); lower values are more similar.
  Expr<double> innerProductDistanceTo(Vector vector) =>
      distanceTo(vector, metric: VectorMetric.innerProduct);

  Expr<double> l1DistanceTo(Vector vector) =>
      distanceTo(vector, metric: VectorMetric.l1);
}

final class _VectorDistanceExpr extends BaseExpr<double> {
  const _VectorDistanceExpr(this.column, this.vector, this.metric);

  final ColumnRef<Vector?> column;
  final Vector vector;
  final VectorMetric metric;

  @override
  double decodeValue(Object? value) {
    if (value is num) return value.toDouble();
    if (value is String) {
      final parsed = double.tryParse(value);
      if (parsed != null) return parsed;
    }
    throw FormatException('Cannot decode $value as double');
  }

  @override
  void writeSql(SqlWriter writer) {
    writer.write('(');
    column.writeSql(writer);
    writer.write(' ${metric.sqlOperator} ');
    writer.write(writer.addParameter(vector.toSqlLiteral()));
    writer.write('::vector)');
  }
}

final class _Fn extends BaseExpr<bool> {
  const _Fn(this._write);
  final void Function(SqlWriter) _write;
  @override
  void writeSql(SqlWriter writer) => _write(writer);
}

extension ColumnPatterns<T> on ColumnRef<T> {
  Expr<bool> like(String pattern) => _pattern(pattern, caseInsensitive: false);

  Expr<bool> ilike(String pattern) => _pattern(pattern, caseInsensitive: true);

  Expr<bool> _pattern(String pattern, {required bool caseInsensitive}) =>
      _Fn((w) {
        final dialect = w.dialect;
        final lower = caseInsensitive && dialect.lowerIlikeOperands;
        final operator = caseInsensitive ? dialect.ilikeOperator : 'LIKE';
        w.write('(');
        if (lower) w.write('LOWER(');
        writeSql(w);
        if (lower) w.write(')');
        w.write(' $operator ');
        if (lower) w.write('LOWER(');
        _value(pattern as T).writeSql(w);
        if (lower) w.write(')');
        w.write(dialect.likeEscapeClause);
        w.write(')');
      });
}

String _escapeLike(String value) =>
    value.replaceAll(r'\', r'\\').replaceAll('%', r'\%').replaceAll('_', r'\_');

extension StringColumnPatterns on ColumnRef<String> {
  Expr<bool> startsWith(String value) => like('${_escapeLike(value)}%');
  Expr<bool> endsWith(String value) => like('%${_escapeLike(value)}');
  Expr<bool> contains(String value) => like('%${_escapeLike(value)}%');
}
