import 'package:next_jaspr_orm/orm.dart';

part 'tag.g.dart';

@Table('tags')
class Tag {
  const Tag({required this.id, required this.name});

  @Id()
  final int id;

  @Column(length: 40)
  final String name;
}
