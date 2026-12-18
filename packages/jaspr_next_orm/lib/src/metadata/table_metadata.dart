import 'column_ref.dart';
import 'index_spec.dart';

/// Non-generic view over a generated table, used by `OrmConfig` and `sync`.
abstract interface class TableMetadata {
  String get name;
  String? get schema;
  String get qualifiedName;
  List<ColumnRef> get columns;
  List<ColumnRef> get primaryKey;
  ColumnRef? get versionColumn;
  ColumnRef? get createdAtColumn;
  ColumnRef? get updatedAtColumn;
  ColumnRef? get deletedAtColumn;
  bool get hasSoftDelete;
  List<IndexSpec> get indexes;
}
