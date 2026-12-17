import 'package:next_jaspr_orm/orm.dart';

part 'role_record.g.dart';

enum Role { admin, user, guest }

@Table('role_records')
class RoleRecord {
  const RoleRecord({required this.id, required this.name, required this.role});

  @Id()
  final int id;

  @Column(length: 80)
  final String name;

  @Column()
  final Role role;
}
