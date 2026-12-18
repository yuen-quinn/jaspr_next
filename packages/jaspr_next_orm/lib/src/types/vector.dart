import 'dart:typed_data';

import 'package:postgres/postgres.dart' show UndecodedBytes;

/// Distance metric used for vector similarity queries and indexes.
enum VectorMetric {
  /// Euclidean (L2) distance: `<->`, lower is closer.
  l2,

  /// Cosine distance: `<=>`, lower is closer.
  cosine,

  /// Negative inner product: `<#>`, lower (more negative) is closer.
  innerProduct,

  /// L1 / Manhattan distance: `<+>`, lower is closer.
  l1,
}

extension VectorMetricSql on VectorMetric {
  /// PostgreSQL operator exposed by pgvector for this metric.
  String get sqlOperator => switch (this) {
    VectorMetric.l2 => '<->',
    VectorMetric.cosine => '<=>',
    VectorMetric.innerProduct => '<#>',
    VectorMetric.l1 => '<+>',
  };

  /// pgvector operator class for an index using this metric.
  String get indexOpclass => switch (this) {
    VectorMetric.l2 => 'vector_l2_ops',
    VectorMetric.cosine => 'vector_cosine_ops',
    VectorMetric.innerProduct => 'vector_ip_ops',
    VectorMetric.l1 => 'vector_l1_ops',
  };
}

/// Index method for a pgvector column.
enum VectorIndexMethod { hnsw, ivfflat }

/// A fixed-dimension float32 embedding compatible with pgvector's `vector(n)`.
///
/// Values are quantized to float32 on construction to match PostgreSQL storage,
/// so values read back from the database compare equal to the saved values.
final class Vector {
  Vector(Iterable<double> values) : values = _toFloat32(values) {
    if (this.values.isEmpty) {
      throw ArgumentError.value(values, 'values', 'must not be empty');
    }
    for (final value in this.values) {
      if (!value.isFinite) {
        throw ArgumentError.value(
          values,
          'values',
          'must contain only finite numbers',
        );
      }
    }
  }

  factory Vector.fromJson(List<dynamic> json) => Vector([
    for (final value in json)
      if (value is num)
        value.toDouble()
      else
        throw FormatException('Cannot decode $value as a vector component'),
  ]);

  /// Parses pgvector's textual representation, e.g. `[1,2,3]`.
  factory Vector.parse(String source) {
    final trimmed = source.trim();
    if (!trimmed.startsWith('[') || !trimmed.endsWith(']')) {
      throw FormatException('Cannot parse "$source" as a vector');
    }
    final body = trimmed.substring(1, trimmed.length - 1).trim();
    if (body.isEmpty) {
      throw FormatException('Cannot parse "$source" as a vector');
    }
    final values = <double>[];
    for (final part in body.split(',')) {
      final parsed = double.tryParse(part.trim());
      if (parsed == null) {
        throw FormatException('Cannot parse "$source" as a vector');
      }
      values.add(parsed);
    }
    return Vector(values);
  }

  /// Decodes a value returned by the PostgreSQL driver.
  ///
  /// Handles [Vector], [String], [List] and the driver's [UndecodedBytes]
  /// representation for unknown type OIDs (text or pgvector binary format).
  static Vector decodePostgresValue(Object? value, {int? dimension}) {
    final Vector result;
    if (value is Vector) {
      result = value;
    } else if (value is String) {
      result = Vector.parse(value);
    } else if (value is UndecodedBytes) {
      result = value.isBinary
          ? _decodeBinary(value.bytes)
          : Vector.parse(value.asString);
    } else if (value is List) {
      result = Vector([
        for (final item in value)
          if (item is num)
            item.toDouble()
          else
            throw FormatException('Cannot decode $item as a vector component'),
      ]);
    } else {
      throw FormatException('Cannot decode $value as a vector');
    }
    if (dimension != null && result.dimension != dimension) {
      throw FormatException(
        'Vector has dimension ${result.dimension}, expected $dimension',
      );
    }
    return result;
  }

  final Float32List values;

  int get dimension => values.length;

  /// JSON-friendly representation.
  List<double> toJson() => List<double>.unmodifiable(values);

  /// pgvector text literal, e.g. `[1,2,3]`.
  String toSqlLiteral() => '[${values.join(',')}]';

  @override
  String toString() => 'Vector(${toSqlLiteral()})';

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    if (other is! Vector || other.dimension != dimension) return false;
    for (var i = 0; i < values.length; i++) {
      if (values[i] != other.values[i]) return false;
    }
    return true;
  }

  @override
  int get hashCode => Object.hash(dimension, Object.hashAll(values));
}

Float32List _toFloat32(Iterable<double> values) {
  final list = <double>[];
  for (final value in values) {
    list.add(value);
  }
  return Float32List.fromList(list);
}

Vector _decodeBinary(Uint8List bytes) {
  if (bytes.length < 4) {
    throw const FormatException('Invalid binary vector: header too short');
  }
  final data = ByteData.sublistView(bytes);
  final dimension = data.getInt16(0, Endian.big);
  // bytes 2..3 are reserved/unused by pgvector.
  final expected = 4 + dimension * 4;
  if (dimension <= 0 || bytes.length != expected) {
    throw FormatException(
      'Invalid binary vector: expected $expected bytes for $dimension dimensions, '
      'got ${bytes.length}',
    );
  }
  return Vector([
    for (var i = 0; i < dimension; i++)
      data.getFloat32(4 + i * 4, Endian.big),
  ]);
}

final RegExp _vectorTypePattern = RegExp(r'^vector\((\d+)\)$');

/// Returns the declared dimension when [sqlType] is a pgvector `vector(n)`.
int? parseVectorDimensions(String sqlType) {
  final match = _vectorTypePattern.firstMatch(sqlType);
  if (match == null) return null;
  return int.tryParse(match.group(1)!);
}
