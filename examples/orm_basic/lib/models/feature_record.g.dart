// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'feature_record.dart';

// **************************************************************************
// OrmGenerator
// **************************************************************************

// ignore_for_file: non_constant_identifier_names
final class $FeatureRecordsColumns {
  $FeatureRecordsColumns({this.alias}) {
    id = ColumnRef<int>(
      name: 'id',
      sqlType: SqlType.bigint,
      tableName: 'feature_records',
      schema: 'public',
      alias: alias,
      primaryKey: true,
      idStrategy: IdStrategy.snowflake,
    );
    tags = ColumnRef<List<String>>(
      name: 'tags',
      sqlType: SqlType.textArray,
      tableName: 'feature_records',
      schema: 'public',
      alias: alias,
    );
    scores = ColumnRef<List<int>>(
      name: 'scores',
      sqlType: SqlType.bigintArray,
      tableName: 'feature_records',
      schema: 'public',
      alias: alias,
    );
    ip = ColumnRef<String>(
      name: 'ip',
      sqlType: SqlType.inet,
      tableName: 'feature_records',
      schema: 'public',
      alias: alias,
    );
    span = ColumnRef<Range<int>>(
      name: 'span',
      sqlType: SqlType.int4Range,
      tableName: 'feature_records',
      schema: 'public',
      alias: alias,
    );
    window = ColumnRef<Range<DateTime>>(
      name: 'window',
      sqlType: SqlType.timestamptzRange,
      tableName: 'feature_records',
      schema: 'public',
      alias: alias,
    );
    createdAt = ColumnRef<DateTime>(
      name: 'created_at',
      sqlType: SqlType.timestamptz,
      tableName: 'feature_records',
      schema: 'public',
      alias: alias,
      createdAt: true,
    );
  }

  final String? alias;

  late final ColumnRef<int> id;

  late final ColumnRef<List<String>> tags;

  late final ColumnRef<List<int>> scores;

  late final ColumnRef<String> ip;

  late final ColumnRef<Range<int>> span;

  late final ColumnRef<Range<DateTime>> window;

  late final ColumnRef<DateTime> createdAt;

  List<ColumnRef<dynamic>> get all => [
    id,
    tags,
    scores,
    ip,
    span,
    window,
    createdAt,
  ];
}

final class $FeatureRecordsTable
    extends
        DbTable<FeatureRecord, $FeatureRecordsTable, $FeatureRecordsColumns> {
  $FeatureRecordsTable({String? alias})
    : this._($FeatureRecordsColumns(alias: alias));

  $FeatureRecordsTable._(this.cols)
    : super(
        name: 'feature_records',
        schema: 'public',
        alias: cols.alias,
        columns: cols.all,
      );

  @override
  final $FeatureRecordsColumns cols;

  @override
  $FeatureRecordsTable get self => this;

  @override
  $FeatureRecordsTable as(String alias) => $FeatureRecordsTable(alias: alias);

  Future<FeatureRecord?> findByPk(int id) =>
      where((row) => row.id.eq(id)).firstOrNull();

  Future<FeatureRecord> save(
    FeatureRecord entity, {
    bool cascade = false,
    OrmSession? session,
  }) => (session ?? OrmSession.current)
      .saveEntity<FeatureRecord, $FeatureRecordsTable, $FeatureRecordsColumns>(
        this,
        entity,
        toInsert: $FeatureRecordInsertOf,
        toPatch: $FeatureRecordPatchOf,
        primaryKeyValues: $FeatureRecordPkValues,
        cascade: cascade,
        session: session,
      );

  @override
  FeatureRecord fromRow(Map<String, Object?> row) => FeatureRecord(
    id: cols.id.decode(row['id']),
    tags: cols.tags.decode(row['tags']),
    scores: cols.scores.decode(row['scores']),
    ip: cols.ip.decode(row['ip']),
    span: cols.span.decode(row['span']),
    window: cols.window.decode(row['window']),
    createdAt: cols.createdAt.decode(row['created_at']),
  );
}

final FeatureRecords = $FeatureRecordsTable();

FeatureRecordInsert $FeatureRecordInsertOf(FeatureRecord e) =>
    FeatureRecordInsert(
      tags: e.tags,
      scores: e.scores,
      ip: e.ip,
      span: e.span,
      window: e.window,
    );
FeatureRecordPatch $FeatureRecordPatchOf(FeatureRecord e) => FeatureRecordPatch(
  tags: Optional.set(e.tags),
  scores: Optional.set(e.scores),
  ip: Optional.set(e.ip),
  span: Optional.set(e.span),
  window: Optional.set(e.window),
);
List<Object?> $FeatureRecordPkValues(FeatureRecord e) => <Object?>[e.id];

final class FeatureRecordInsert implements InsertDto<FeatureRecord> {
  const FeatureRecordInsert({
    required this.tags,
    required this.scores,
    required this.ip,
    required this.span,
    required this.window,
  });

  final List<String> tags;
  final List<int> scores;
  final String ip;
  final Range<int> span;
  final Range<DateTime> window;

  @override
  Map<String, Object?> toRow() => {
    'tags': tags,
    'scores': scores,
    'ip': ip,
    'span': span,
    'window': window,
  };
}

final class FeatureRecordPatch implements PatchDto<FeatureRecord> {
  const FeatureRecordPatch({
    this.tags,
    this.scores,
    this.ip,
    this.span,
    this.window,
  });

  final Optional<List<String>>? tags;
  final Optional<List<int>>? scores;
  final Optional<String>? ip;
  final Optional<Range<int>>? span;
  final Optional<Range<DateTime>>? window;

  @override
  Map<String, Object?> toRow() {
    final row = <String, Object?>{};
    if (tags != null) {
      row['tags'] = tags!.isNull ? null : tags!.value;
    }
    if (scores != null) {
      row['scores'] = scores!.isNull ? null : scores!.value;
    }
    if (ip != null) {
      row['ip'] = ip!.isNull ? null : ip!.value;
    }
    if (span != null) {
      row['span'] = span!.isNull ? null : span!.value;
    }
    if (window != null) {
      row['window'] = window!.isNull ? null : window!.value;
    }
    return row;
  }
}

extension FeatureRecordOrmJson on FeatureRecord {
  Map<String, Object?> toJson() {
    return <String, Object?>{
      'id': id.toString(),
      'tags': tags,
      'scores': scores,
      'ip': ip,
      'span': span.toString(),
      'window': window.toString(),
      'created_at': createdAt.toUtc().toIso8601String(),
    };
  }
}
