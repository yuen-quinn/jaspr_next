import 'package:jaspr_next_orm/orm.dart';

part 'status_record.g.dart';

enum TaskStatus { pending, active, done }

@Table('status_records')
class StatusRecord {
  const StatusRecord({
    required this.id,
    required this.title,
    required this.status,
    this.previous,
  });

  @Id()
  final int id;

  @Column(length: 100)
  final String title;

  @Enumerated(EnumType.native)
  final TaskStatus status;

  @Enumerated(EnumType.native)
  final TaskStatus? previous;
}
