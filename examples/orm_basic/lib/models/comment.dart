import 'package:next_jaspr_orm/orm.dart';

import 'post.dart';
import 'user.dart';

part 'comment.g.dart';

@Table('comments')
class Comment {
  const Comment({
    required this.id,
    required this.postId,
    required this.authorId,
    required this.body,
    required this.createdAt,
    this.post,
    this.author,
  });

  @Id()
  final int id;

  @Column()
  final int postId;

  @Column()
  final int authorId;

  @Column()
  final String body;

  @CreatedAt()
  final DateTime createdAt;

  @ManyToOne()
  final Post? post;

  @ManyToOne()
  final User? author;
}
