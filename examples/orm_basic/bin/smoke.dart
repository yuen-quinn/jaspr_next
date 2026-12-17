import 'dart:io';

import 'package:jaspr_next_orm/jaspr_next_orm.dart';
import 'package:orm_basic/models/user.dart';

Future<void> main() async {
  final url =
      Platform.environment['TEST_DATABASE_URL'] ??
      'postgresql://postgres@127.0.0.1:55432/nj_orm_test?sslmode=disable';

  final orm = Orm(
    OrmConfig(
      database: PostgresDatabase(url),
      tables: [Users],
      snowflake: const SnowflakeConfig(nodeId: 1),
      debug: true,
    ),
  );

  await orm.open();
  await orm.sync();
  try {
    await orm.run((db) async {
      final user = await Users.insert(
        UserInsert(
          email: 'smoke@example.com',
          passwordHash: 'not-printed',
          displayName: 'Smoke',
          balance: Decimal.parse('10.00'),
        ),
      );
      stdout.writeln(user.toJson());
      stdout.writeln('id = ${user.id}');
    });
  } finally {
    await orm.close();
  }
}
