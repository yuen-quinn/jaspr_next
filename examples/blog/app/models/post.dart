import 'package:jaspr_next_orm/orm.dart';

part 'post.g.dart';

@Table('posts')
class Post {
  const Post({
    required this.id,
    required this.slug,
    required this.title,
    required this.summary,
    required this.body,
    required this.createdAt,
  });

  @Id()
  final int id;

  @Column(unique: true, length: 200)
  final String slug;

  @Column(length: 200)
  final String title;

  @Column(length: 500)
  final String summary;

  @Column()
  final String body;

  @CreatedAt()
  final DateTime createdAt;

  Map<String, Object?> toJson() => {
    'id': id.toString(),
    'slug': slug,
    'title': title,
    'summary': summary,
    'body': body,
    'created_at': createdAt.toUtc().toIso8601String(),
  };
}
