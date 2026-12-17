import 'package:next_jaspr_orm/orm.dart';

part 'todo.g.dart';

@Table('todos')
class Todo {
  const Todo({
    required this.id,
    required this.title,
    required this.done,
    required this.createdAt,
  });

  @Id()
  final int id;

  @Column(length: 300)
  final String title;

  @Column()
  final bool done;

  @CreatedAt()
  final DateTime createdAt;

  Map<String, Object?> toJson() => {
    'id': id.toString(),
    'title': title,
    'done': done,
    'created_at': createdAt.toUtc().toIso8601String(),
  };
}
