import 'package:jaspr_next_orm/orm.dart';

import 'comment.dart';
import 'tag.dart';
import 'user.dart';

part 'post.g.dart';

@Table('posts')
class Post {
  const Post({
    required this.id,
    required this.authorId,
    required this.title,
    required this.published,
    required this.views,
    required this.createdAt,
    this.author,
    this.comments = const [],
    this.tags = const [],
  });

  @Id()
  final int id;

  @Column()
  final int authorId;

  @Column(length: 200)
  final String title;

  @Column()
  final bool published;

  @Column()
  final int views;

  @CreatedAt()
  final DateTime createdAt;

  @ManyToOne()
  final User? author;

  @OneToMany(mappedBy: 'post')
  final List<Comment> comments;

  @ManyToMany(
    through: 'post_tags',
    sourceColumn: 'post_id',
    targetColumn: 'tag_id',
  )
  final List<Tag> tags;
}
