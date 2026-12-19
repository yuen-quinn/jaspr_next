import 'dart:convert';
import 'dart:typed_data';

import 'package:decimal/decimal.dart';
import 'package:postgres/postgres.dart' show Range, Type, UndecodedBytes;

import 'vector.dart';

/// Metadata for a native PostgreSQL enum type (`CREATE TYPE ... AS ENUM`).
final class NativeEnumType {
  const NativeEnumType(this.name, this.schema, this.values);

  factory NativeEnumType.fromJson(Map<String, Object?> json) => NativeEnumType(
    json['name'] as String,
    json['schema'] as String? ?? 'public',
    [
      for (final value in (json['values'] as List? ?? const []))
        value as String,
    ],
  );

  final String name;
  final String schema;
  final List<String> values;

  String get qualifiedName =>
      schema.isEmpty || schema == 'public' ? name : '$schema.$name';

  String get sqlName => schema.isEmpty
      ? _quoteIdentifier(name)
      : '${_quoteIdentifier(schema)}.${_quoteIdentifier(name)}';

  Map<String, Object?> toJson() => {
    'name': name,
    'schema': schema,
    'values': values,
  };

  @override
  bool operator ==(Object other) =>
      other is NativeEnumType &&
      other.name == name &&
      other.schema == schema &&
      _listEquals(other.values, values);

  @override
  int get hashCode => Object.hash(name, schema, Object.hashAll(values));

  @override
  String toString() => sqlName;
}

String _quoteIdentifier(String identifier) {
  if (identifier.contains('"')) {
    throw ArgumentError.value(identifier, 'identifier', 'contains a quote');
  }
  return '"$identifier"';
}

bool _listEquals(List<String> a, List<String> b) {
  if (identical(a, b)) return true;
  if (a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    if (a[i] != b[i]) return false;
  }
  return true;
}

/// A PostgreSQL column type plus its Dart encoding/decoding rules.
final class SqlType<T> {
  const SqlType._(
    this.sqlName, {
    required this.encodeValue,
    required this.decodeValue,
    this.driverType,
    this.identityEncode = false,
    this.identityDecode = false,
    this.nativeEnum,
    this.vectorDimension,
  });

  const SqlType.identity(
    this.sqlName,
    this.encodeValue,
    this.decodeValue, {
    this.driverType,
    this.identityDecode = true,
  }) : identityEncode = true,
       nativeEnum = null,
       vectorDimension = null;

  final String sqlName;
  final Object? Function(T value) encodeValue;
  final T Function(Object? value) decodeValue;
  final Type? driverType;
  final bool identityEncode;

  /// Whether [decodeValue] must run even when the raw value is already a [T].
  ///
  /// Types like `jsonb` use `Object?` as their Dart type, so `value is T` is
  /// always true and would otherwise skip JSON decoding.
  final bool identityDecode;

  /// Set when this column uses a native PostgreSQL enum type.
  final NativeEnumType? nativeEnum;

  /// Set when this column is a pgvector `vector(n)` column.
  final int? vectorDimension;

  static const SqlType<int> bigint = SqlType.identity(
    'bigint',
    _idInt,
    _decodeInt,
  );
  static const SqlType<int> integer = SqlType.identity(
    'integer',
    _idInt,
    _decodeInt,
  );
  static const SqlType<bool> boolean = SqlType.identity(
    'boolean',
    _idBool,
    _decodeBool,
  );
  static const SqlType<double> doublePrecision = SqlType.identity(
    'double precision',
    _idDouble,
    _decodeDouble,
  );
  static const SqlType<String> text = SqlType.identity(
    'text',
    _idString,
    _decodeString,
  );
  static const SqlType<String> uuid = SqlType.identity(
    'uuid',
    _idString,
    _decodeString,
  );
  static const SqlType<String> inet = SqlType.identity(
    'inet',
    _idString,
    _decodeString,
  );
  static const SqlType<DateTime> timestamptz = SqlType._(
    'timestamptz',
    encodeValue: _encodeDateTime,
    decodeValue: _decodeDateTime,
  );
  static const SqlType<DateTime> date = SqlType._(
    'date',
    encodeValue: _encodeDateTime,
    decodeValue: _decodeDateTime,
  );
  static const SqlType<Uint8List> bytea = SqlType.identity(
    'bytea',
    _idBytes,
    _decodeBytes,
  );
  static const SqlType<Object?> jsonb = SqlType._(
    'jsonb',
    encodeValue: _encodeJson,
    decodeValue: _decodeJson,
  );
  static const SqlType<List<String>> textArray = SqlType.identity(
    'text[]',
    _idGeneric,
    _decodeStringList,
    driverType: Type.textArray,
    identityDecode: false,
  );
  static const SqlType<List<int>> bigintArray = SqlType.identity(
    'bigint[]',
    _idGeneric,
    _decodeIntList,
    driverType: Type.bigIntegerArray,
    identityDecode: false,
  );
  static const SqlType<List<String>> uuidArray = SqlType.identity(
    'uuid[]',
    _idGeneric,
    _decodeStringList,
    driverType: Type.uuidArray,
    identityDecode: false,
  );
  static const SqlType<Range<int>> int4Range = SqlType.identity(
    'int4range',
    _idGeneric,
    _decodeRangeInt,
    driverType: Type.integerRange,
  );
  static const SqlType<Range<DateTime>> timestamptzRange = SqlType.identity(
    'tstzrange',
    _idGeneric,
    _decodeRangeDateTime,
    driverType: Type.timestampTzRange,
  );

  /// Enum stored as its `name` in a text column.
  static SqlType<T> enumText<T>(
    String Function(T value) encode,
    T Function(String value) decode,
  ) => SqlType._(
    'text',
    encodeValue: (value) => encode(value),
    decodeValue: (value) => value is String
        ? decode(value)
        : throw FormatException('Cannot decode $value as enum'),
  );

  /// Enum stored in a native PostgreSQL enum type.
  static SqlType<T> enumNative<T>(
    NativeEnumType type,
    String Function(T value) encode,
    T Function(String value) decode,
  ) => SqlType._(
    type.sqlName,
    encodeValue: (value) => encode(value),
    decodeValue: (value) {
      if (value is T) return value;
      final raw = switch (value) {
        final String v => v,
        final UndecodedBytes bytes => bytes.asString,
        _ => throw FormatException(
          'Cannot decode $value as enum ${type.sqlName}',
        ),
      };
      return decode(raw);
    },
    nativeEnum: type,
  );

  /// `varchar(length)`.
  static SqlType<String> varchar(int length) {
    if (length <= 0) {
      throw ArgumentError.value(length, 'length', 'must be positive');
    }
    return SqlType.identity('varchar($length)', _idString, _decodeString);
  }

  /// pgvector `vector(dimension)`.
  static SqlType<Vector> vector(int dimension) {
    if (dimension <= 0) {
      throw ArgumentError.value(dimension, 'dimension', 'must be positive');
    }
    if (dimension > 16000) {
      throw ArgumentError.value(dimension, 'dimension', 'must be <= 16000');
    }
    return SqlType<Vector>._(
      'vector($dimension)',
      encodeValue: (value) {
        if (value.dimension != dimension) {
          throw ArgumentError.value(
            value.dimension,
            'value',
            'expected a $dimension-dimensional vector',
          );
        }
        return value.toSqlLiteral();
      },
      decodeValue: (value) =>
          Vector.decodePostgresValue(value, dimension: dimension),
      vectorDimension: dimension,
    );
  }

  /// `numeric(precision, scale)`.
  static SqlType<Decimal> numeric(int precision, int scale) {
    if (precision <= 0) {
      throw ArgumentError.value(precision, 'precision', 'must be positive');
    }
    if (scale < 0 || scale > precision) {
      throw ArgumentError.value(scale, 'scale', 'must be within precision');
    }
    return SqlType._(
      'numeric($precision,$scale)',
      encodeValue: _encodeDecimal,
      decodeValue: _decodeDecimal,
    );
  }

  /// Encodes a Dart value into what the PostgreSQL driver accepts.
  Object? encode(T value) => encodeValue(value);

  /// Encodes an untyped value, skipping work for identity-encoded types.
  Object? encodeDynamic(Object? value) =>
      value == null ? null : (identityEncode ? value : encodeValue(value as T));

  /// Decodes a driver value into the Dart type.
  T decode(Object? value) => decodeValue(value);

  @override
  String toString() => sqlName;
}

Object? _idGeneric(Object? value) => value;
Object? _idInt(int value) => value;
Object? _idBool(bool value) => value;
Object? _idDouble(double value) => value;
Object? _idString(String value) => value;
Object? _idBytes(Uint8List value) => value;
Object? _encodeDateTime(DateTime value) => value.toUtc();
Object? _encodeJson(Object? value) =>
    value == null || value is String ? value : jsonEncode(value);
Object? _encodeDecimal(Decimal value) => value.toString();

int _decodeInt(Object? value) {
  if (value is num) return value.toInt();
  if (value is String) {
    final parsed = int.tryParse(value);
    if (parsed != null) return parsed;
  }
  throw FormatException('Cannot decode $value as int');
}

bool _decodeBool(Object? value) {
  if (value is bool) return value;
  if (value is num) return value != 0;
  if (value is String) {
    final v = value.toLowerCase();
    if (const {'t', 'true', '1'}.contains(v)) return true;
    if (const {'f', 'false', '0'}.contains(v)) return false;
  }
  throw FormatException('Cannot decode $value as bool');
}

double _decodeDouble(Object? value) {
  if (value is num) return value.toDouble();
  if (value is String) {
    final parsed = double.tryParse(value);
    if (parsed != null) return parsed;
  }
  throw FormatException('Cannot decode $value as double');
}

String _decodeString(Object? value) {
  if (value is String) return value;
  if (value == null) throw const FormatException('Unexpected NULL for text');
  return value.toString();
}

DateTime _decodeDateTime(Object? value) {
  if (value is DateTime) return value.toUtc();
  if (value is num) {
    return DateTime.fromMillisecondsSinceEpoch(value.toInt(), isUtc: true);
  }
  if (value is String) return DateTime.parse(value).toUtc();
  throw FormatException('Cannot decode $value as DateTime');
}

Uint8List _decodeBytes(Object? value) {
  if (value is Uint8List) return value;
  if (value is List) return Uint8List.fromList(value.cast<int>());
  throw FormatException('Cannot decode $value as bytea');
}

Object? _decodeJson(Object? value) =>
    value is String ? jsonDecode(value) : value;

Decimal _decodeDecimal(Object? value) {
  if (value is Decimal) return value;
  if (value is String) return Decimal.parse(value);
  if (value is num) return Decimal.parse(value.toString());
  throw FormatException('Cannot decode $value as Decimal');
}

List<String> _decodeStringList(Object? value) {
  final raw = value is String ? jsonDecode(value) : value;
  if (raw is! List) throw FormatException('Cannot decode $value as array');
  return [for (final item in raw) item as String];
}

List<int> _decodeIntList(Object? value) {
  final raw = value is String ? jsonDecode(value) : value;
  if (raw is! List) throw FormatException('Cannot decode $value as array');
  return [for (final item in raw) (item as num).toInt()];
}

Range<int> _decodeRangeInt(Object? value) => value is Range<int>
    ? value
    : throw FormatException('Cannot decode $value as int4range');

Range<DateTime> _decodeRangeDateTime(Object? value) => value is Range<DateTime>
    ? value
    : throw FormatException('Cannot decode $value as tstzrange');
