import '../annotations/annotations.dart';
import '../query/expression.dart';
import '../types/sql_type.dart';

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
    final isInet = identical(sqlType, SqlType.inet);
    if (isInet) writer.write('host(');
    if (qualifier == null || qualifier.isEmpty) {
      writer.write(writer.quote(name));
    } else {
      writer.write('${writer.quote(qualifier)}.${writer.quote(name)}');
    }
    if (isInet) writer.write(')');
  }

  @override
  T decodeValue(Object? value) => decode(value);

  T decode(Object? value) {
    if (value == null) {
      if (nullable) return null as T;
      throw FormatException('Column "$name" is NOT NULL but the row was null');
    }
    if (value is T) return value as T;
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

  Order asc() => Order(this, ascending: true);
  Order desc() => Order(this, ascending: false);

  @override
  String toString() => '$tableName.$name';
}

final class _Fn extends BaseExpr<bool> {
  const _Fn(this._write);
  final void Function(SqlWriter) _write;
  @override
  void writeSql(SqlWriter writer) => _write(writer);
}

extension ColumnPatterns<T> on ColumnRef<T> {
  Expr<bool> like(String pattern) => _compare(
    'LIKE',
    ValueExpr<T>(
      pattern as T,
      encode: sqlType.encodeDynamic,
      driverType: sqlType.driverType,
      hidden: hidden,
    ),
  );
  Expr<bool> ilike(String pattern) => _compare(
    'ILIKE',
    ValueExpr<T>(
      pattern as T,
      encode: sqlType.encodeDynamic,
      driverType: sqlType.driverType,
      hidden: hidden,
    ),
  );
}

String _escapeLike(String value) =>
    value.replaceAll(r'\', r'\\').replaceAll('%', r'\%').replaceAll('_', r'\_');

extension StringColumnPatterns on ColumnRef<String> {
  Expr<bool> startsWith(String value) => like('${_escapeLike(value)}%');
  Expr<bool> endsWith(String value) => like('%${_escapeLike(value)}');
  Expr<bool> contains(String value) => like('%${_escapeLike(value)}%');
}
