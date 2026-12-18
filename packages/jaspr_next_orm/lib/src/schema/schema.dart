/// Serializable description of tables/columns used by migrations.
library;

import '../metadata/column_ref.dart';
import '../metadata/index_spec.dart';
import '../metadata/table_metadata.dart';
import '../types/sql_type.dart';
import '../types/vector.dart';

final class ColumnSchema {
  const ColumnSchema({
    required this.name,
    required this.sqlType,
    this.nullable = false,
    this.primaryKey = false,
    this.unique = false,
    this.autoIncrement = false,
    this.defaultValue,
    this.enumType,
  });

  factory ColumnSchema.fromJson(Map<String, Object?> json) => ColumnSchema(
    name: json['name'] as String,
    sqlType: json['sql_type'] as String,
    nullable: json['nullable'] as bool? ?? false,
    primaryKey: json['primary_key'] as bool? ?? false,
    unique: json['unique'] as bool? ?? false,
    autoIncrement: json['auto_increment'] as bool? ?? false,
    defaultValue: json['default'],
    enumType: json['enum_type'] == null
        ? null
        : NativeEnumType.fromJson(
            Map<String, Object?>.from(json['enum_type'] as Map),
          ),
  );

  factory ColumnSchema.fromMetadata(ColumnRef<dynamic> column) => ColumnSchema(
    name: column.name,
    sqlType: column.sqlType.sqlName,
    nullable: column.nullable,
    primaryKey: column.primaryKey,
    unique: column.unique,
    autoIncrement: column.autoIncrement,
    defaultValue: column.defaultValue,
    enumType: column.sqlType.nativeEnum,
  );

  final String name, sqlType;
  final bool nullable, primaryKey, unique, autoIncrement;
  final Object? defaultValue;

  /// Native PostgreSQL enum metadata when [sqlType] is an enum type.
  final NativeEnumType? enumType;

  /// Declared dimension when [sqlType] is a pgvector `vector(n)`.
  int? get vectorDimensions => parseVectorDimensions(sqlType);

  Map<String, Object?> toJson() => {
    'name': name,
    'sql_type': sqlType,
    'nullable': nullable,
    'primary_key': primaryKey,
    'unique': unique,
    'auto_increment': autoIncrement,
    if (defaultValue != null) 'default': defaultValue,
    if (enumType != null) 'enum_type': enumType!.toJson(),
  };
}

final class TableSchema {
  const TableSchema({
    required this.name,
    this.schema = 'public',
    required this.columns,
    this.primaryKey = const [],
    this.indexes = const [],
  });

  factory TableSchema.fromJson(Map<String, Object?> json) => TableSchema(
    name: json['name'] as String,
    schema: json['schema'] as String? ?? 'public',
    columns: [
      for (final raw in (json['columns'] as List? ?? const []))
        ColumnSchema.fromJson(Map<String, Object?>.from(raw as Map)),
    ],
    primaryKey: [
      for (final raw in (json['primary_key'] as List? ?? const []))
        raw as String,
    ],
    indexes: [
      for (final raw in (json['indexes'] as List? ?? const []))
        IndexSpec.fromJson(Map<String, Object?>.from(raw as Map)),
    ],
  );

  factory TableSchema.fromMetadata(TableMetadata table) => TableSchema(
    name: table.name,
    schema: table.schema ?? 'public',
    columns: [
      for (final column in table.columns) ColumnSchema.fromMetadata(column),
    ],
    primaryKey: [for (final column in table.primaryKey) column.name],
    indexes: [for (final index in table.indexes) index],
  );

  final String name, schema;
  final List<ColumnSchema> columns;
  final List<String> primaryKey;
  final List<IndexSpec> indexes;

  /// Whether this table needs the pgvector extension (`vector` column/index).
  bool get requiresVectorExtension =>
      columns.any((column) => column.vectorDimensions != null) ||
      indexes.isNotEmpty;

  /// Distinct native PostgreSQL enum types referenced by this table's columns.
  List<NativeEnumType> get enumTypes {
    final seen = <String>{};
    final result = <NativeEnumType>[];
    for (final column in columns) {
      final type = column.enumType;
      if (type == null) continue;
      if (seen.add('${type.schema}.${type.name}')) result.add(type);
    }
    return result;
  }

  String get qualifiedName =>
      schema.isEmpty || schema == 'public' ? name : '$schema.$name';

  Map<String, Object?> toJson() => {
    'name': name,
    'schema': schema,
    'columns': [for (final column in columns) column.toJson()],
    'primary_key': primaryKey,
    if (indexes.isNotEmpty)
      'indexes': [for (final index in indexes) index.toJson()],
  };
}

final class SchemaSnapshot {
  const SchemaSnapshot({required this.tables});

  factory SchemaSnapshot.fromJson(Map<String, Object?> json) => SchemaSnapshot(
    tables: {
      for (final entry in (json['tables'] as Map? ?? const {}).entries)
        entry.key as String: TableSchema.fromJson(
          Map<String, Object?>.from(entry.value as Map),
        ),
    },
  );

  factory SchemaSnapshot.fromTables(Iterable<TableMetadata> tables) =>
      SchemaSnapshot(
        tables: {
          for (final table in tables)
            '${table.schema ?? 'public'}.${table.name}':
                TableSchema.fromMetadata(table),
        },
      );

  final Map<String, TableSchema> tables;

  Map<String, Object?> toJson() => {
    'tables': {
      for (final entry in tables.entries) entry.key: entry.value.toJson(),
    },
  };
}
