import 'package:next_jaspr_orm/orm.dart';

import 'user.dart';

part 'profile.g.dart';

@Table('profiles')
class Profile {
  const Profile({
    required this.id,
    required this.userId,
    required this.bio,
    required this.createdAt,
    this.user,
  });

  @Id()
  final int id;

  @Column(unique: true)
  final int userId;

  @Column()
  final String bio;

  @CreatedAt()
  final DateTime createdAt;

  @OneToOne(foreignKey: 'user_id')
  final User? user;
}
