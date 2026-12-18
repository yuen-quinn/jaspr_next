// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'status_record.dart';

// **************************************************************************
// OrmGenerator
// **************************************************************************

// ignore_for_file: non_constant_identifier_names
final class $StatusRecordsColumns {
  $StatusRecordsColumns({this.alias}) {
    id = ColumnRef<int>(
      name: 'id',
      sqlType: SqlType.bigint,
      tableName: 'status_records',
      schema: 'public',
      alias: alias,
      primaryKey: true,
      idStrategy: IdStrategy.snowflake,
    );
    title = ColumnRef<String>(
      name: 'title',
      sqlType: SqlType.varchar(100),
      tableName: 'status_records',
      schema: 'public',
      alias: alias,
    );
    status = ColumnRef<TaskStatus>(
      name: 'status',
      sqlType: SqlType.enumNative<TaskStatus>(
        const NativeEnumType('task_status', 'public', [
          'pending',
          'active',
          'done',
        ]),
        (v) => v.name,
        (s) => TaskStatus.values.byName(s),
      ),
      tableName: 'status_records',
      schema: 'public',
      alias: alias,
    );
    previous = ColumnRef<TaskStatus?>(
      name: 'previous',
      sqlType: SqlType.enumNative<TaskStatus>(
        const NativeEnumType('task_status', 'public', [
          'pending',
          'active',
          'done',
        ]),
        (v) => v.name,
        (s) => TaskStatus.values.byName(s),
      ),
      tableName: 'status_records',
      schema: 'public',
      alias: alias,
      nullable: true,
    );
  }

  final String? alias;

  late final ColumnRef<int> id;

  late final ColumnRef<String> title;

  late final ColumnRef<TaskStatus> status;

  late final ColumnRef<TaskStatus?> previous;

  List<ColumnRef<dynamic>> get all => [id, title, status, previous];
}

final class $StatusRecordsTable
    extends DbTable<StatusRecord, $StatusRecordsTable, $StatusRecordsColumns> {
  $StatusRecordsTable({String? alias})
    : this._($StatusRecordsColumns(alias: alias));

  $StatusRecordsTable._(this.cols)
    : super(
        name: 'status_records',
        schema: 'public',
        alias: cols.alias,
        columns: cols.all,
      );

  @override
  final $StatusRecordsColumns cols;

  @override
  $StatusRecordsTable get self => this;

  @override
  $StatusRecordsTable as(String alias) => $StatusRecordsTable(alias: alias);

  Future<StatusRecord?> findByPk(int id) =>
      where((row) => row.id.eq(id)).firstOrNull();

  Future<StatusRecord> save(
    StatusRecord entity, {
    bool cascade = false,
    OrmSession? session,
  }) => (session ?? OrmSession.current)
      .saveEntity<StatusRecord, $StatusRecordsTable, $StatusRecordsColumns>(
        this,
        entity,
        toInsert: $StatusRecordInsertOf,
        toPatch: $StatusRecordPatchOf,
        primaryKeyValues: $StatusRecordPkValues,
        cascade: cascade,
        session: session,
      );

  @override
  StatusRecord fromRow(Map<String, Object?> row) => StatusRecord(
    id: cols.id.decode(row['id']),
    title: cols.title.decode(row['title']),
    status: cols.status.decode(row['status']),
    previous: cols.previous.decode(row['previous']),
  );
}

final StatusRecords = $StatusRecordsTable();

StatusRecordInsert $StatusRecordInsertOf(StatusRecord e) =>
    StatusRecordInsert(title: e.title, status: e.status, previous: e.previous);
StatusRecordPatch $StatusRecordPatchOf(StatusRecord e) => StatusRecordPatch(
  title: Optional.set(e.title),
  status: Optional.set(e.status),
  previous: Optional.set(e.previous),
);
List<Object?> $StatusRecordPkValues(StatusRecord e) => <Object?>[e.id];

final class StatusRecordInsert implements InsertDto<StatusRecord> {
  const StatusRecordInsert({
    required this.title,
    required this.status,
    this.previous,
  });

  final String title;
  final TaskStatus status;
  final TaskStatus? previous;

  @override
  Map<String, Object?> toRow() => {
    'title': title,
    'status': status,
    if (previous != null) 'previous': previous,
  };
}

final class StatusRecordPatch implements PatchDto<StatusRecord> {
  const StatusRecordPatch({this.title, this.status, this.previous});

  final Optional<String>? title;
  final Optional<TaskStatus>? status;
  final Optional<TaskStatus?>? previous;

  @override
  Map<String, Object?> toRow() {
    final row = <String, Object?>{};
    if (title != null) {
      row['title'] = title!.isNull ? null : title!.value;
    }
    if (status != null) {
      row['status'] = status!.isNull ? null : status!.value;
    }
    if (previous != null) {
      row['previous'] = previous!.isNull ? null : previous!.value;
    }
    return row;
  }
}

extension StatusRecordOrmJson on StatusRecord {
  Map<String, Object?> toJson() {
    return <String, Object?>{
      'id': id.toString(),
      'title': title,
      'status': status.name,
      if (previous != null) 'previous': previous!.name,
    };
  }
}
