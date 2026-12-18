import 'dart:io';

import 'package:jaspr_next_orm/jaspr_next_orm.dart';
import 'package:orm_basic/models/comment.dart';
import 'package:orm_basic/models/feature_record.dart';
import 'package:orm_basic/models/order_item.dart';
import 'package:orm_basic/models/post.dart';
import 'package:orm_basic/models/profile.dart';
import 'package:orm_basic/models/role_record.dart';
import 'package:orm_basic/models/status_record.dart';
import 'package:orm_basic/models/tag.dart';
import 'package:orm_basic/models/user.dart';
import 'package:orm_basic/orm/migrations.g.dart';

final orm = Orm(
  OrmConfig(
    database: PostgresDatabase(
      Platform.environment['TEST_DATABASE_URL'] ??
          'postgresql://postgres@127.0.0.1:55432/nj_orm_test?sslmode=disable',
    ),
    tables: [
      Users,
      Posts,
      Comments,
      Profiles,
      Tags,
      OrderItems,
      FeatureRecords,
      RoleRecords,
      StatusRecords,
    ],
    migrations: generatedMigrations,
    snowflake: const SnowflakeConfig(nodeId: 9),
    debug: true,
  ),
);
