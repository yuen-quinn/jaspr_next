import 'package:next_jaspr_orm/orm.dart';

import 'post.dart';
import 'profile.dart';

part 'user.g.dart';

@Table('users', schema: 'public')
class User {
  const User({
    required this.id,
    required this.email,
    required this.passwordHash,
    required this.displayName,
    required this.balance,
    required this.createdAt,
    this.updatedAt,
    this.deletedAt,
    this.version = 0,
    this.posts = const [],
    this.profile,
  });

  @Id()
  final int id;

  @Column(unique: true, length: 320)
  final String email;

  @Hidden()
  @Column(length: 255)
  final String passwordHash;

  @Column(length: 120)
  final String displayName;

  @Column.numeric(precision: 12, scale: 2)
  final Decimal balance;

  @CreatedAt()
  final DateTime createdAt;

  @UpdatedAt()
  final DateTime? updatedAt;

  @DeletedAt()
  final DateTime? deletedAt;

  @Version()
  final int version;

  @OneToMany(mappedBy: 'author')
  final List<Post> posts;

  @OneToOne(mappedBy: 'user')
  final Profile? profile;
}
