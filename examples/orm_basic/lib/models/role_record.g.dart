// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'role_record.dart';

// **************************************************************************
// OrmGenerator
// **************************************************************************

// ignore_for_file: non_constant_identifier_names
final class $RoleRecordsColumns {
  $RoleRecordsColumns({this.alias}) {
    id = ColumnRef<int>(
      name: 'id',
      sqlType: SqlType.bigint,
      tableName: 'role_records',
      schema: 'public',
      alias: alias,
      primaryKey: true,
      idStrategy: IdStrategy.snowflake,
    );
    name = ColumnRef<String>(
      name: 'name',
      sqlType: SqlType.varchar(80),
      tableName: 'role_records',
      schema: 'public',
      alias: alias,
    );
    role = ColumnRef<Role>(
      name: 'role',
      sqlType: SqlType.enumText<Role>(
        (v) => v.name,
        (s) => Role.values.byName(s),
      ),
      tableName: 'role_records',
      schema: 'public',
      alias: alias,
    );
  }

  final String? alias;

  late final ColumnRef<int> id;

  late final ColumnRef<String> name;

  late final ColumnRef<Role> role;

  List<ColumnRef<dynamic>> get all => [id, name, role];
}

final class $RoleRecordsTable
    extends DbTable<RoleRecord, $RoleRecordsTable, $RoleRecordsColumns> {
  $RoleRecordsTable({String? alias})
    : this._($RoleRecordsColumns(alias: alias));

  $RoleRecordsTable._(this.cols)
    : super(
        name: 'role_records',
        schema: 'public',
        alias: cols.alias,
        columns: cols.all,
      );

  @override
  final $RoleRecordsColumns cols;

  @override
  $RoleRecordsTable get self => this;

  @override
  $RoleRecordsTable as(String alias) => $RoleRecordsTable(alias: alias);

  Future<RoleRecord?> findByPk(int id) =>
      where((row) => row.id.eq(id)).firstOrNull();

  Future<RoleRecord> save(
    RoleRecord entity, {
    bool cascade = false,
    OrmSession? session,
  }) => (session ?? OrmSession.current)
      .saveEntity<RoleRecord, $RoleRecordsTable, $RoleRecordsColumns>(
        this,
        entity,
        toInsert: $RoleRecordInsertOf,
        toPatch: $RoleRecordPatchOf,
        primaryKeyValues: $RoleRecordPkValues,
        cascade: cascade,
        session: session,
      );

  @override
  RoleRecord fromRow(Map<String, Object?> row) => RoleRecord(
    id: cols.id.decode(row['id']),
    name: cols.name.decode(row['name']),
    role: cols.role.decode(row['role']),
  );
}

final RoleRecords = $RoleRecordsTable();

RoleRecordInsert $RoleRecordInsertOf(RoleRecord e) =>
    RoleRecordInsert(name: e.name, role: e.role);
RoleRecordPatch $RoleRecordPatchOf(RoleRecord e) =>
    RoleRecordPatch(name: Optional.set(e.name), role: Optional.set(e.role));
List<Object?> $RoleRecordPkValues(RoleRecord e) => <Object?>[e.id];

final class RoleRecordInsert implements InsertDto<RoleRecord> {
  const RoleRecordInsert({required this.name, required this.role});

  final String name;
  final Role role;

  @override
  Map<String, Object?> toRow() => {'name': name, 'role': role};
}

final class RoleRecordPatch implements PatchDto<RoleRecord> {
  const RoleRecordPatch({this.name, this.role});

  final Optional<String>? name;
  final Optional<Role>? role;

  @override
  Map<String, Object?> toRow() {
    final row = <String, Object?>{};
    if (name != null) {
      row['name'] = name!.isNull ? null : name!.value;
    }
    if (role != null) {
      row['role'] = role!.isNull ? null : role!.value;
    }
    return row;
  }
}

extension RoleRecordOrmJson on RoleRecord {
  Map<String, Object?> toJson() {
    return <String, Object?>{
      'id': id.toString(),
      'name': name,
      'role': role.name,
    };
  }
}
