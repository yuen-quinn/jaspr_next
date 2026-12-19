// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'sqlite_record.dart';

// **************************************************************************
// OrmGenerator
// **************************************************************************

// ignore_for_file: non_constant_identifier_names
final class $SqliteRecordsColumns {
  $SqliteRecordsColumns({this.alias}) {
    id = ColumnRef<int>(
      name: 'id',
      sqlType: SqlType.bigint,
      tableName: 'portable_records',
      schema: 'public',
      alias: alias,
      primaryKey: true,
      autoIncrement: true,
      idStrategy: IdStrategy.autoIncrement,
    );
    tags = ColumnRef<List<String>>(
      name: 'tags',
      sqlType: SqlType.textArray,
      tableName: 'portable_records',
      schema: 'public',
      alias: alias,
    );
    scores = ColumnRef<List<int>>(
      name: 'scores',
      sqlType: SqlType.bigintArray,
      tableName: 'portable_records',
      schema: 'public',
      alias: alias,
    );
    ids = ColumnRef<List<String>>(
      name: 'ids',
      sqlType: SqlType.uuidArray,
      tableName: 'portable_records',
      schema: 'public',
      alias: alias,
    );
    ip = ColumnRef<String>(
      name: 'ip',
      sqlType: SqlType.inet,
      tableName: 'portable_records',
      schema: 'public',
      alias: alias,
    );
    data = ColumnRef<Object?>(
      name: 'data',
      sqlType: SqlType.jsonb,
      tableName: 'portable_records',
      schema: 'public',
      alias: alias,
      nullable: true,
    );
    blob = ColumnRef<Uint8List>(
      name: 'blob',
      sqlType: SqlType.bytea,
      tableName: 'portable_records',
      schema: 'public',
      alias: alias,
    );
    amount = ColumnRef<Decimal>(
      name: 'amount',
      sqlType: SqlType.numeric(20, 4),
      tableName: 'portable_records',
      schema: 'public',
      alias: alias,
    );
    active = ColumnRef<bool>(
      name: 'active',
      sqlType: SqlType.boolean,
      tableName: 'portable_records',
      schema: 'public',
      alias: alias,
    );
    happenedAt = ColumnRef<DateTime>(
      name: 'happened_at',
      sqlType: SqlType.timestamptz,
      tableName: 'portable_records',
      schema: 'public',
      alias: alias,
    );
    label = ColumnRef<String>(
      name: 'label',
      sqlType: SqlType.varchar(20),
      tableName: 'portable_records',
      schema: 'public',
      alias: alias,
    );
    createdAt = ColumnRef<DateTime>(
      name: 'created_at',
      sqlType: SqlType.timestamptz,
      tableName: 'portable_records',
      schema: 'public',
      alias: alias,
      createdAt: true,
    );
  }

  final String? alias;

  late final ColumnRef<int> id;

  late final ColumnRef<List<String>> tags;

  late final ColumnRef<List<int>> scores;

  late final ColumnRef<List<String>> ids;

  late final ColumnRef<String> ip;

  late final ColumnRef<Object?> data;

  late final ColumnRef<Uint8List> blob;

  late final ColumnRef<Decimal> amount;

  late final ColumnRef<bool> active;

  late final ColumnRef<DateTime> happenedAt;

  late final ColumnRef<String> label;

  late final ColumnRef<DateTime> createdAt;

  List<ColumnRef<dynamic>> get all => [
    id,
    tags,
    scores,
    ids,
    ip,
    data,
    blob,
    amount,
    active,
    happenedAt,
    label,
    createdAt,
  ];
}

final class $SqliteRecordsTable
    extends DbTable<SqliteRecord, $SqliteRecordsTable, $SqliteRecordsColumns> {
  $SqliteRecordsTable({String? alias})
    : this._($SqliteRecordsColumns(alias: alias));

  $SqliteRecordsTable._(this.cols)
    : super(
        name: 'portable_records',
        schema: 'public',
        alias: cols.alias,
        columns: cols.all,
      );

  @override
  final $SqliteRecordsColumns cols;

  @override
  $SqliteRecordsTable get self => this;

  @override
  $SqliteRecordsTable as(String alias) => $SqliteRecordsTable(alias: alias);

  Future<SqliteRecord?> findByPk(int id) =>
      where((row) => row.id.eq(id)).firstOrNull();

  Future<SqliteRecord> save(
    SqliteRecord entity, {
    bool cascade = false,
    OrmSession? session,
  }) => (session ?? OrmSession.current)
      .saveEntity<SqliteRecord, $SqliteRecordsTable, $SqliteRecordsColumns>(
        this,
        entity,
        toInsert: $SqliteRecordInsertOf,
        toPatch: $SqliteRecordPatchOf,
        primaryKeyValues: $SqliteRecordPkValues,
        cascade: cascade,
        session: session,
      );

  @override
  SqliteRecord fromRow(Map<String, Object?> row) => SqliteRecord(
    id: cols.id.decode(row['id']),
    tags: cols.tags.decode(row['tags']),
    scores: cols.scores.decode(row['scores']),
    ids: cols.ids.decode(row['ids']),
    ip: cols.ip.decode(row['ip']),
    data: cols.data.decode(row['data']),
    blob: cols.blob.decode(row['blob']),
    amount: cols.amount.decode(row['amount']),
    active: cols.active.decode(row['active']),
    happenedAt: cols.happenedAt.decode(row['happened_at']),
    label: cols.label.decode(row['label']),
    createdAt: cols.createdAt.decode(row['created_at']),
  );
}

final SqliteRecords = $SqliteRecordsTable();

SqliteRecordInsert $SqliteRecordInsertOf(SqliteRecord e) => SqliteRecordInsert(
  tags: e.tags,
  scores: e.scores,
  ids: e.ids,
  ip: e.ip,
  data: e.data,
  blob: e.blob,
  amount: e.amount,
  active: e.active,
  happenedAt: e.happenedAt,
  label: e.label,
);
SqliteRecordPatch $SqliteRecordPatchOf(SqliteRecord e) => SqliteRecordPatch(
  tags: Optional.set(e.tags),
  scores: Optional.set(e.scores),
  ids: Optional.set(e.ids),
  ip: Optional.set(e.ip),
  data: Optional.set(e.data),
  blob: Optional.set(e.blob),
  amount: Optional.set(e.amount),
  active: Optional.set(e.active),
  happenedAt: Optional.set(e.happenedAt),
  label: Optional.set(e.label),
);
List<Object?> $SqliteRecordPkValues(SqliteRecord e) => <Object?>[e.id];

final class SqliteRecordInsert implements InsertDto<SqliteRecord> {
  const SqliteRecordInsert({
    required this.tags,
    required this.scores,
    required this.ids,
    required this.ip,
    this.data,
    required this.blob,
    required this.amount,
    required this.active,
    required this.happenedAt,
    required this.label,
  });

  final List<String> tags;
  final List<int> scores;
  final List<String> ids;
  final String ip;
  final Object? data;
  final Uint8List blob;
  final Decimal amount;
  final bool active;
  final DateTime happenedAt;
  final String label;

  @override
  Map<String, Object?> toRow() => {
    'tags': tags,
    'scores': scores,
    'ids': ids,
    'ip': ip,
    if (data != null) 'data': data,
    'blob': blob,
    'amount': amount,
    'active': active,
    'happened_at': happenedAt,
    'label': label,
  };
}

final class SqliteRecordPatch implements PatchDto<SqliteRecord> {
  const SqliteRecordPatch({
    this.tags,
    this.scores,
    this.ids,
    this.ip,
    this.data,
    this.blob,
    this.amount,
    this.active,
    this.happenedAt,
    this.label,
  });

  final Optional<List<String>>? tags;
  final Optional<List<int>>? scores;
  final Optional<List<String>>? ids;
  final Optional<String>? ip;
  final Optional<Object?>? data;
  final Optional<Uint8List>? blob;
  final Optional<Decimal>? amount;
  final Optional<bool>? active;
  final Optional<DateTime>? happenedAt;
  final Optional<String>? label;

  @override
  Map<String, Object?> toRow() {
    final row = <String, Object?>{};
    if (tags != null) {
      row['tags'] = tags!.isNull ? null : tags!.value;
    }
    if (scores != null) {
      row['scores'] = scores!.isNull ? null : scores!.value;
    }
    if (ids != null) {
      row['ids'] = ids!.isNull ? null : ids!.value;
    }
    if (ip != null) {
      row['ip'] = ip!.isNull ? null : ip!.value;
    }
    if (data != null) {
      row['data'] = data!.isNull ? null : data!.value;
    }
    if (blob != null) {
      row['blob'] = blob!.isNull ? null : blob!.value;
    }
    if (amount != null) {
      row['amount'] = amount!.isNull ? null : amount!.value;
    }
    if (active != null) {
      row['active'] = active!.isNull ? null : active!.value;
    }
    if (happenedAt != null) {
      row['happened_at'] = happenedAt!.isNull ? null : happenedAt!.value;
    }
    if (label != null) {
      row['label'] = label!.isNull ? null : label!.value;
    }
    return row;
  }
}

extension SqliteRecordOrmJson on SqliteRecord {
  Map<String, Object?> toJson() {
    return <String, Object?>{
      'id': id,
      'tags': tags,
      'scores': scores,
      'ids': ids,
      'ip': ip,
      if (data != null) 'data': data,
      'blob': blob,
      'amount': amount.toString(),
      'active': active,
      'happened_at': happenedAt.toUtc().toIso8601String(),
      'label': label,
      'created_at': createdAt.toUtc().toIso8601String(),
    };
  }
}
