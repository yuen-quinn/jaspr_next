import 'dart:io';

import 'package:blog_example/models/post.dart';
import 'package:blog_example/models/todo.dart';
import 'package:next_jaspr_orm/next_jaspr_orm.dart';

String databaseUrl() =>
    Platform.environment['DATABASE_URL'] ??
    Platform.environment['TEST_DATABASE_URL'] ??
    'postgresql://postgres@127.0.0.1:55432/nj_orm_test?sslmode=disable';

final orm = Orm(
  OrmConfig(
    database: PostgresDatabase(databaseUrl()),
    tables: [Posts, Todos],
    snowflake: const SnowflakeConfig(nodeId: 4),
    debug: true,
    cacheTags: {
      Posts: const {'posts'},
      Todos: const {'todos'},
    },
  ),
);
