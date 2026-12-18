import 'package:blog_example/models/post.dart';
import 'package:blog_example/models/todo.dart';
import 'package:blog_example/orm/migrations.g.dart';
import 'package:jaspr_next_env/jaspr_next_env.dart';
import 'package:jaspr_next_orm/jaspr_next_orm.dart';

String databaseUrl() =>
    envOrNull('DATABASE_URL') ??
    envOrNull('TEST_DATABASE_URL') ??
    'postgresql://postgres@127.0.0.1:55432/nj_orm_test?sslmode=disable';

final orm = Orm(
  OrmConfig(
    database: PostgresDatabase(databaseUrl()),
    tables: [Posts, Todos],
    migrations: generatedMigrations,
    snowflake: const SnowflakeConfig(nodeId: 4),
    debug: env('JASPR_NEXT_DEBUG', defaultValue: 'true') != 'false',
    cacheTags: {
      Posts: const {'posts'},
      Todos: const {'todos'},
    },
  ),
);

/// Returns the active ORM session, falling back to the app-wide session.
OrmSession ormSession() {
  try {
    return OrmSession.current;
  } on OrmNotInitializedError {
    return orm.session;
  }
}

Future<void> main(List<String> args) => orm.runCli(args);
