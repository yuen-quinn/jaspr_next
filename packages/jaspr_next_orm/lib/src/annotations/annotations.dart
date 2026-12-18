/// Annotations used to describe entities.
library;

import '../types/vector.dart';

/// Primary key generation strategy.
enum IdStrategy { snowflake, autoIncrement, uuid, assigned }

/// How a Dart enum is persisted.
enum EnumType {
  /// Store the enum member name in a `text` column (default).
  name,

  /// Use a native PostgreSQL enum type (`CREATE TYPE ... AS ENUM`).
  native,
}

/// Explicitly configures how an enum field is persisted.
final class Enumerated {
  final EnumType type;

  /// Native PostgreSQL type name. Defaults to the snake_case enum class name.
  final String? name;

  const Enumerated([this.type = EnumType.name, this.name]);
}

/// Declares a database table.
final class Table {
  final String? name, schema, gateway;
  const Table(this.name, {this.schema, this.gateway});
}

/// Marks a field as the primary key.
final class Id {
  final IdStrategy strategy;
  const Id({this.strategy = IdStrategy.snowflake});
}

/// Shorthand for `@Id(strategy: IdStrategy.snowflake)`.
final class SnowflakeId {
  const SnowflakeId();
}

/// Column type override. By default the Dart type decides.
enum ColumnType {
  bigint,
  integer,
  text,
  varchar,
  boolean,
  doublePrecision,
  numeric,
  timestamptz,
  date,
  uuid,
  bytea,
  jsonb,
  textArray,
  bigintArray,
  uuidArray,
  inet,
  int4Range,
  timestamptzRange,
  vector,
}

/// Declares a persisted column.
final class Column {
  final String? name;
  final ColumnType? type;
  final int? length, precision, scale;

  /// Component count for `ColumnType.vector` columns.
  final int? dimensions;
  final bool unique;
  final Object? defaultValue;

  const Column({
    this.name,
    this.type,
    this.length,
    this.precision,
    this.scale,
    this.dimensions,
    this.unique = false,
    this.defaultValue,
  });

  /// A pgvector column with [dimensions] components.
  const Column.vector({
    required this.dimensions,
    this.name,
    this.unique = false,
    this.defaultValue,
  }) : type = ColumnType.vector,
       length = null,
       precision = null,
       scale = null;

  const Column.numeric({
    this.name,
    this.precision = 18,
    this.scale = 6,
    this.unique = false,
    this.defaultValue,
  }) : type = ColumnType.numeric,
       length = null,
       dimensions = null;

  const Column.varchar({
    this.name,
    required this.length,
    this.unique = false,
    this.defaultValue,
  }) : type = ColumnType.varchar,
       precision = null,
       scale = null,
       dimensions = null;
}

/// Declares a pgvector index on the annotated vector column.
final class VectorIndex {
  final String? name;
  final VectorMetric metric;
  final VectorIndexMethod method;
  final int? m, efConstruction, lists;

  const VectorIndex({
    this.name,
    this.metric = VectorMetric.l2,
    this.method = VectorIndexMethod.hnsw,
    this.m,
    this.efConstruction,
    this.lists,
  });
}

/// Excludes a column from JSON output and redacts it in logs.
final class Hidden {
  const Hidden();
}

final class CreatedAt {
  const CreatedAt();
}

final class UpdatedAt {
  const UpdatedAt();
}

final class DeletedAt {
  const DeletedAt();
}

final class Version {
  const Version();
}

/// Owning many-to-one relation. The FK column defaults to `<field>_id`.
final class ManyToOne {
  final String? foreignKey;
  final String? localKey;
  const ManyToOne({this.foreignKey, this.localKey});
}

/// Inverse one-to-many relation (`mappedBy` names the child's relation field).
final class OneToMany {
  final String? mappedBy;
  final String? foreignKey;
  final String? localKey;
  const OneToMany({this.mappedBy, this.foreignKey, this.localKey});
}

/// One-to-one relation. Owning when `foreignKey` is set (or `mappedBy` is null);
/// inverse when `mappedBy` points at the owning field on the target.
final class OneToOne {
  final String? mappedBy;
  final String? foreignKey;
  final String? localKey;
  const OneToOne({this.mappedBy, this.foreignKey, this.localKey});
}

/// Many-to-many relation through a join table.
final class ManyToMany {
  final String through;
  final String? sourceColumn;
  final String? targetColumn;
  final String? mappedBy;
  const ManyToMany({
    required this.through,
    this.sourceColumn,
    this.targetColumn,
    this.mappedBy,
  });
}
