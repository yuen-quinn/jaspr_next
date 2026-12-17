// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'tag.dart';

// **************************************************************************
// OrmGenerator
// **************************************************************************

// ignore_for_file: non_constant_identifier_names
final class $TagsColumns {
  $TagsColumns({this.alias}) {
    id = ColumnRef<int>(
      name: 'id',
      sqlType: SqlType.bigint,
      tableName: 'tags',
      schema: 'public',
      alias: alias,
      primaryKey: true,
      idStrategy: IdStrategy.snowflake,
    );
    name = ColumnRef<String>(
      name: 'name',
      sqlType: SqlType.varchar(40),
      tableName: 'tags',
      schema: 'public',
      alias: alias,
    );
  }

  final String? alias;

  late final ColumnRef<int> id;

  late final ColumnRef<String> name;

  List<ColumnRef<dynamic>> get all => [id, name];
}

final class $TagsTable extends DbTable<Tag, $TagsTable, $TagsColumns> {
  $TagsTable({String? alias}) : this._($TagsColumns(alias: alias));

  $TagsTable._(this.cols)
    : super(
        name: 'tags',
        schema: 'public',
        alias: cols.alias,
        columns: cols.all,
      );

  @override
  final $TagsColumns cols;

  @override
  $TagsTable get self => this;

  @override
  $TagsTable as(String alias) => $TagsTable(alias: alias);

  Future<Tag?> findByPk(int id) => where((row) => row.id.eq(id)).firstOrNull();

  Future<Tag> save(Tag entity, {bool cascade = false, OrmSession? session}) =>
      (session ?? OrmSession.current).saveEntity<Tag, $TagsTable, $TagsColumns>(
        this,
        entity,
        toInsert: $TagInsertOf,
        toPatch: $TagPatchOf,
        primaryKeyValues: $TagPkValues,
        cascade: cascade,
        session: session,
      );

  @override
  Tag fromRow(Map<String, Object?> row) =>
      Tag(id: cols.id.decode(row['id']), name: cols.name.decode(row['name']));
}

final Tags = $TagsTable();

TagInsert $TagInsertOf(Tag e) => TagInsert(name: e.name);
TagPatch $TagPatchOf(Tag e) => TagPatch(name: Optional.set(e.name));
List<Object?> $TagPkValues(Tag e) => <Object?>[e.id];

final class TagInsert implements InsertDto<Tag> {
  const TagInsert({required this.name});

  final String name;

  @override
  Map<String, Object?> toRow() => {'name': name};
}

final class TagPatch implements PatchDto<Tag> {
  const TagPatch({this.name});

  final Optional<String>? name;

  @override
  Map<String, Object?> toRow() {
    final row = <String, Object?>{};
    if (name != null) {
      row['name'] = name!.isNull ? null : name!.value;
    }
    return row;
  }
}

extension TagOrmJson on Tag {
  Map<String, Object?> toJson() {
    return <String, Object?>{'id': id.toString(), 'name': name};
  }
}
