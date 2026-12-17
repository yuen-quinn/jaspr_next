import 'package:next_jaspr_orm/orm.dart';

part 'feature_record.g.dart';

@Table('feature_records')
class FeatureRecord {
  const FeatureRecord({
    required this.id,
    required this.tags,
    required this.scores,
    required this.ip,
    required this.span,
    required this.window,
    required this.createdAt,
  });

  @Id()
  final int id;

  @Column(type: ColumnType.textArray)
  final List<String> tags;

  @Column(type: ColumnType.bigintArray)
  final List<int> scores;

  @Column(type: ColumnType.inet)
  final String ip;

  @Column(type: ColumnType.int4Range)
  final Range<int> span;

  @Column(type: ColumnType.timestamptzRange)
  final Range<DateTime> window;

  @CreatedAt()
  final DateTime createdAt;
}
