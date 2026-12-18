/// Serializable description of tables/columns used by migrations.
library;

import '../metadata/column_ref.dart';
import '../metadata/table_metadata.dart';

final class ColumnSchema {
  const ColumnSchema({
    required this.name,
    required this.sqlType,
    this.nullable = false,
    this.primaryKey = false,
    this.unique = false,
    this.autoIncrement = false,
    this.defaultValue,
  });

  factory ColumnSchema.fromJson(Map<String, Object?> json) => ColumnSchema(
    name: json['name'] as String,
    sqlType: json['sql_type'] as String,
    nullable: json['nullable'] as bool? ?? false,
    primaryKey: json['primary_key'] as bool? ?? false,
    unique: json['unique'] as bool? ?? false,
    autoIncrement: json['auto_increment'] as bool? ?? false,
    defaultValue: json['default'],
  );

  factory ColumnSchema.fromMetadata(ColumnRef<dynamic> column) => ColumnSchema(
    name: column.name,
    sqlType: column.sqlType.sqlName,
    nullable: column.nullable,
    primaryKey: column.primaryKey,
    unique: column.unique,
    autoIncrement: column.autoIncrement,
    defaultValue: column.defaultValue,
  );

  final String name, sqlType;
  final bool nullable, primaryKey, unique, autoIncrement;
  final Object? defaultValue;

  Map<String, Object?> toJson() => {
    'name': name,
    'sql_type': sqlType,
    'nullable': nullable,
    'primary_key': primaryKey,
    'unique': unique,
    'auto_increment': autoIncrement,
    if (defaultValue != null) 'default': defaultValue,
  };
}

final class TableSchema {
  const TableSchema({
    required this.name,
    this.schema = 'public',
    required this.columns,
    this.primaryKey = const [],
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
  );

  factory TableSchema.fromMetadata(TableMetadata table) => TableSchema(
    name: table.name,
    schema: table.schema ?? 'public',
    columns: [
      for (final column in table.columns) ColumnSchema.fromMetadata(column),
    ],
    primaryKey: [for (final column in table.primaryKey) column.name],
  );

  final String name, schema;
  final List<ColumnSchema> columns;
  final List<String> primaryKey;

  String get qualifiedName =>
      schema.isEmpty || schema == 'public' ? name : '$schema.$name';

  Map<String, Object?> toJson() => {
    'name': name,
    'schema': schema,
    'columns': [for (final column in columns) column.toJson()],
    'primary_key': primaryKey,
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
