import 'dart:typed_data';

import 'package:jaspr_next_orm/orm.dart';

part 'sqlite_record.g.dart';

/// Model exercising the column types SQLite supports (no ranges, no vectors).
@Table('portable_records')
class SqliteRecord {
  const SqliteRecord({
    required this.id,
    required this.tags,
    required this.scores,
    required this.ids,
    required this.ip,
    required this.data,
    required this.blob,
    required this.amount,
    required this.active,
    required this.happenedAt,
    required this.label,
    required this.createdAt,
  });

  @Id(strategy: IdStrategy.autoIncrement)
  final int id;

  @Column(type: ColumnType.textArray)
  final List<String> tags;

  @Column(type: ColumnType.bigintArray)
  final List<int> scores;

  @Column(type: ColumnType.uuidArray)
  final List<String> ids;

  @Column(type: ColumnType.inet)
  final String ip;

  @Column(type: ColumnType.jsonb)
  final Object? data;

  @Column()
  final Uint8List blob;

  @Column.numeric(precision: 20, scale: 4)
  final Decimal amount;

  @Column()
  final bool active;

  @Column()
  final DateTime happenedAt;

  @Column(length: 20)
  final String label;

  @CreatedAt()
  final DateTime createdAt;
}
