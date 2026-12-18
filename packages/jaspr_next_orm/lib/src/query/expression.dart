import 'package:postgres/postgres.dart' show Type;

import '../dialect/postgres_dialect.dart';

/// SQL expression tree. Values are never interpolated into SQL strings.
abstract interface class Expr<T> {
  void writeSql(SqlWriter writer);
  T decodeValue(Object? value);
}

/// Default implementation for expressions that are not projections.
abstract class BaseExpr<T> implements Expr<T> {
  const BaseExpr();

  @override
  T decodeValue(Object? value) =>
      throw UnsupportedError('This expression is not a projection');
}

final class _RawExpr<T> extends BaseExpr<T> {
  const _RawExpr(this._write);
  final void Function(SqlWriter) _write;
  @override
  void writeSql(SqlWriter writer) => _write(writer);
}

/// Accumulates SQL text and bind parameters while compiling an expression.
final class SqlWriter {
  SqlWriter({
    required this.quote,
    required this.placeholder,
    this.rootAlias,
    this.tableAliases = const {},
    this.dialect = const PostgresDialect(),
  }) : _parent = null;

  SqlWriter.fork(SqlWriter parent, {Map<String, String>? tableAliases})
    : quote = parent.quote,
      placeholder = parent.placeholder,
      rootAlias = parent.rootAlias,
      tableAliases = {...parent.tableAliases, ...?tableAliases},
      dialect = parent.dialect,
      _parent = parent;

  final String Function(String identifier) quote;
  final String Function(int index) placeholder;
  final String? rootAlias;
  final Map<String, String> tableAliases;
  final PostgresDialect dialect;
  final SqlWriter? _parent;

  String? aliasFor(String tableName) => tableAliases[tableName];

  final StringBuffer _buffer = StringBuffer();
  final List<Object?> _parameters = [];
  final List<Type?> _parameterTypes = [];
  final List<bool> _parameterHidden = [];

  List<Object?> get parameters => _parent?.parameters ?? _parameters;
  List<Type?> get parameterTypes => _parent?.parameterTypes ?? _parameterTypes;
  List<bool> get parameterHidden =>
      _parent?.parameterHidden ?? _parameterHidden;

  void write(String sql) => _buffer.write(sql);

  String addParameter(Object? value, {Type? type, bool hidden = false}) {
    final list = parameters;
    list.add(value);
    parameterTypes.add(type);
    parameterHidden.add(hidden);
    return placeholder(list.length);
  }

  void writeAll(
    Iterable<Expr<dynamic>> expressions, [
    String separator = ', ',
  ]) {
    var first = true;
    for (final expression in expressions) {
      if (!first) write(separator);
      first = false;
      expression.writeSql(this);
    }
  }

  @override
  String toString() => _buffer.toString();
}

/// A single ORDER BY term.
final class Order {
  const Order(this.expression, {required this.ascending, this.nullsFirst});
  final Expr<dynamic> expression;
  final bool ascending;
  final bool? nullsFirst;

  void writeSql(SqlWriter writer) {
    expression.writeSql(writer);
    writer.write(ascending ? ' ASC' : ' DESC');
    if (nullsFirst != null) {
      writer.write(nullsFirst! ? ' NULLS FIRST' : ' NULLS LAST');
    }
  }
}

/// Ordering for any expression (distances, aggregates, arithmetic, ...).
extension ExprOrdering<T> on Expr<T> {
  Order asc({bool? nullsFirst}) =>
      Order(this, ascending: true, nullsFirst: nullsFirst);
  Order desc({bool? nullsFirst}) =>
      Order(this, ascending: false, nullsFirst: nullsFirst);
}

/// A literal expression, useful for generated code and tests.
final class ValueExpr<T> extends BaseExpr<T> {
  const ValueExpr(
    this.value, {
    this.encode,
    this.driverType,
    this.hidden = false,
  });
  final T value;
  final Object? Function(T value)? encode;
  final Type? driverType;
  final bool hidden;

  @override
  T decodeValue(Object? value) => value as T;

  @override
  void writeSql(SqlWriter writer) => writer.write(
    writer.addParameter(
      encode == null ? value : encode!(value),
      type: driverType,
      hidden: hidden,
    ),
  );
}

/// Escapes a SQL identifier for PostgreSQL.
String quotePostgresIdentifier(String identifier) {
  if (identifier.contains('"')) {
    throw ArgumentError.value(identifier, 'identifier', 'contains a quote');
  }
  return '"$identifier"';
}

Expr<bool> _binaryBool(Expr<bool> left, String op, Expr<bool> right) =>
    _RawExpr((w) {
      w.write('(');
      left.writeSql(w);
      w.write(' $op ');
      right.writeSql(w);
      w.write(')');
    });

/// Boolean expression combinators.
extension BooleanExpressions on Expr<bool> {
  Expr<bool> and(Expr<bool> other) => _binaryBool(this, 'AND', other);
  Expr<bool> or(Expr<bool> other) => _binaryBool(this, 'OR', other);
  Expr<bool> not() => _RawExpr((w) {
    w.write('(NOT ');
    writeSql(w);
    w.write(')');
  });
  Expr<bool> operator &(Expr<bool> other) => and(other);
  Expr<bool> operator |(Expr<bool> other) => or(other);
  Expr<bool> operator ~() => not();
}

Expr<bool> combineAnd(Expr<bool>? previous, Expr<bool> next) =>
    previous == null ? next : previous.and(next);

/// Locking clause for SELECT ... FOR UPDATE / FOR SHARE.
enum LockMode { forUpdate, forShare }

/// A constant TRUE expression, used by cross joins.
final class TruthExpr extends BaseExpr<bool> {
  const TruthExpr();
  @override
  void writeSql(SqlWriter writer) => writer.write('TRUE');
}

/// A SQL function call (aggregates and scalar functions).
final class FunctionExpr<T> extends BaseExpr<T> {
  const FunctionExpr(
    this.name,
    this.arguments, {
    required this.decode,
    this.distinct = false,
  });
  final String name;
  final List<Expr<dynamic>> arguments;
  final T Function(Object? value) decode;
  final bool distinct;

  @override
  T decodeValue(Object? value) => decode(value);

  @override
  void writeSql(SqlWriter writer) {
    writer.write('$name(');
    if (distinct) writer.write('DISTINCT ');
    writer.writeAll(arguments);
    writer.write(')');
  }
}

final class StarExpr extends BaseExpr<dynamic> {
  const StarExpr();
  @override
  dynamic decodeValue(Object? value) => value;
  @override
  void writeSql(SqlWriter writer) => writer.write('*');
}

Expr<int> count([Expr<dynamic>? expression]) => FunctionExpr<int>('COUNT', [
  expression ?? const StarExpr(),
], decode: _decodeInt);
Expr<int> countDistinct(Expr<dynamic> expression) => FunctionExpr<int>(
  'COUNT',
  [expression],
  distinct: true,
  decode: _decodeInt,
);
Expr<num> sum(Expr<num> expression) =>
    FunctionExpr<num>('SUM', [expression], decode: _decodeNum);
Expr<double> avg(Expr<num> expression) =>
    FunctionExpr<double>('AVG', [expression], decode: _decodeDouble);
Expr<T> min<T>(Expr<T> expression) =>
    FunctionExpr<T>('MIN', [expression], decode: (v) => v as T);
Expr<T> max<T>(Expr<T> expression) =>
    FunctionExpr<T>('MAX', [expression], decode: (v) => v as T);

int _decodeInt(Object? value) {
  if (value is int) return value;
  if (value is num) return value.toInt();
  if (value is String) return int.parse(value);
  throw FormatException('Cannot decode $value as int');
}

num _decodeNum(Object? value) {
  if (value is num) return value;
  if (value is String) return num.parse(value);
  throw FormatException('Cannot decode $value as num');
}

double _decodeDouble(Object? value) {
  if (value is num) return value.toDouble();
  if (value is String) return double.parse(value);
  throw FormatException('Cannot decode $value as double');
}

/// Comparisons for computed numeric expressions (aggregates, arithmetic).
extension NumericExprComparisons<T extends num> on Expr<T> {
  Expr<bool> _cmp(String op, T value) => _RawExpr((w) {
    w.write('(');
    writeSql(w);
    w.write(' $op ');
    ValueExpr<T>(value).writeSql(w);
    w.write(')');
  });
  Expr<bool> gt(T value) => _cmp('>', value);
  Expr<bool> gte(T value) => _cmp('>=', value);
  Expr<bool> lt(T value) => _cmp('<', value);
  Expr<bool> lte(T value) => _cmp('<=', value);
  Expr<bool> eq(T value) => _cmp('=', value);
  Expr<bool> ne(T value) => _cmp('<>', value);
}

/// A window expression: `func(...) OVER (PARTITION BY ... ORDER BY ...)`.
final class WindowExpr<T> extends BaseExpr<T> {
  const WindowExpr(
    this.inner, {
    this.partitionBy = const [],
    this.orderBy = const [],
  });
  final Expr<T> inner;
  final List<Expr<dynamic>> partitionBy;
  final List<Order> orderBy;

  @override
  T decodeValue(Object? value) => inner.decodeValue(value);

  @override
  void writeSql(SqlWriter writer) {
    inner.writeSql(writer);
    writer.write(' OVER (');
    if (partitionBy.isNotEmpty) {
      writer.write('PARTITION BY ');
      writer.writeAll(partitionBy);
    }
    if (orderBy.isNotEmpty) {
      if (partitionBy.isNotEmpty) writer.write(' ');
      writer.write('ORDER BY ');
      for (var i = 0; i < orderBy.length; i++) {
        if (i > 0) writer.write(', ');
        orderBy[i].writeSql(writer);
      }
    }
    writer.write(')');
  }
}

extension WindowOver<T> on Expr<T> {
  Expr<T> over({
    List<Expr<dynamic>> partitionBy = const [],
    List<Order> orderBy = const [],
  }) => WindowExpr<T>(this, partitionBy: partitionBy, orderBy: orderBy);
}

Expr<int> rowNumber() =>
    const FunctionExpr<int>('ROW_NUMBER', [], decode: _decodeInt);
Expr<int> rank() => const FunctionExpr<int>('RANK', [], decode: _decodeInt);
Expr<int> denseRank() =>
    const FunctionExpr<int>('DENSE_RANK', [], decode: _decodeInt);

Expr<T> _shift<T>(
  String name,
  Expr<T> expression,
  int offset,
  T? defaultValue,
) => FunctionExpr<T>(name, [
  expression,
  ValueExpr<int>(offset),
  if (defaultValue != null) ValueExpr<T>(defaultValue),
], decode: expression.decodeValue);

Expr<T> lag<T>(Expr<T> expression, {int offset = 1, T? defaultValue}) =>
    _shift('LAG', expression, offset, defaultValue);
Expr<T> lead<T>(Expr<T> expression, {int offset = 1, T? defaultValue}) =>
    _shift('LEAD', expression, offset, defaultValue);
