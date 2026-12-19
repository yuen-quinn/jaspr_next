import 'dart:io';

import 'package:jaspr_next_orm/jaspr_next_orm.dart';
import 'package:orm_basic/models/comment.dart';
import 'package:orm_basic/models/document.dart';
import 'package:orm_basic/models/post.dart';
import 'package:orm_basic/models/tag.dart';
import 'package:orm_basic/models/user.dart';
import 'package:test/test.dart' hide Tags;

final class _CreatePrefixedTags extends Migration {
  const _CreatePrefixedTags() : super(1, name: 'create_prefixed_tags');

  @override
  Future<void> up(MigrationContext ctx) =>
      ctx.createTable(TableSchema.fromMetadata(Tags));

  @override
  Future<void> down(MigrationContext ctx) =>
      ctx.dropTable('tags', schema: 'public');
}

void main() {
  final url =
      Platform.environment['TEST_DATABASE_URL'] ??
      'postgresql://postgres@127.0.0.1:55432/nj_orm_test?sslmode=disable';

  group('tablePrefix (pfx_)', () {
    late Orm orm;

    setUpAll(() async {
      orm = Orm(
        OrmConfig(
          database: PostgresDatabase(url),
          tables: [Users, Posts, Comments, Tags, Documents],
          tablePrefix: 'pfx_',
          snowflake: const SnowflakeConfig(nodeId: 11),
          debug: true,
        ),
      );
      await orm.open();
    });

    setUp(() async {
      for (final table in [
        'pfx_post_tags',
        'pfx_documents',
        'pfx_comments',
        'pfx_posts',
        'pfx_tags',
        'pfx_users',
        'pfx__nj_orm_migrations',
      ]) {
        await orm.driver.execute(
          'DROP TABLE IF EXISTS "public"."$table" CASCADE',
        );
      }
      await orm.sync();
      await orm.driver.execute(
        'CREATE TABLE "public"."pfx_post_tags" ('
        '"post_id" bigint NOT NULL, '
        '"tag_id" bigint NOT NULL, '
        'PRIMARY KEY ("post_id", "tag_id"))',
      );
    });

    tearDownAll(() => orm.close());

    test(
      'sync creates prefixed physical tables and ignores logical names',
      () async {
        final tables = await orm.driver.query(
          'SELECT table_name FROM information_schema.tables '
          "WHERE table_schema = 'public' AND table_name LIKE 'pfx_%'",
        );
        expect(
          tables.map((row) => row['table_name']),
          containsAll(['pfx_users', 'pfx_posts', 'pfx_comments', 'pfx_tags']),
        );

        final sql = Users.where(
          (u) => u.email.eq('a@example.com'),
        ).toSql(session: orm.session);
        expect(sql, contains('"pfx_users"'));
      },
    );

    test('CRUD, joins, relations and include use the prefix', () {
      return orm.run((db) async {
        final user = await Users.insert(
          UserInsert(
            email: 'alice@example.com',
            passwordHash: 'hash',
            displayName: 'Alice',
            balance: Decimal.zero,
          ),
        );
        final tag = await Tags.insert(const TagInsert(name: 'dart'));
        final post = await Posts.insert(
          PostInsert(
            authorId: user.id,
            title: 'Prefixed',
            published: true,
            views: 3,
          ),
        );
        await db.executor.execute(
          'INSERT INTO "public"."pfx_post_tags" ("post_id", "tag_id") '
          'VALUES (\$1, \$2)',
          [post.id, tag.id],
        );

        final rows = await Users.join(Posts, on: (u, p) => u.id.eq(p.authorId))
            .where((u, p) => p.published.eq(true))
            .select2((u, p) => (u.email, p.title))
            .toList();
        expect(rows, [('alice@example.com', 'Prefixed')]);

        final loaded = await Posts.where(
          (p) => p.id.eq(post.id),
        ).include((p) => [p.tags]).first();
        expect(loaded.tags.map((t) => t.name), ['dart']);

        final withTag = await Posts.where(
          (p) => p.tags.any((t) => t.name.eq('dart')),
        ).toList();
        expect(withTag.map((p) => p.id), [post.id]);

        final withPost = await Users.where(
          (u) => u.posts.any((p) => p.id.eq(post.id)),
        ).toList();
        expect(withPost.map((u) => u.id), [user.id]);

        final updated = await Posts.where(
          (p) => p.id.eq(post.id),
        ).update(const PostPatch(views: Optional.set(9)));
        expect(updated, 1);
        expect((await Posts.findByPk(post.id))?.views, 9);

        final rawCount = await db.executor.query(
          'SELECT COUNT(*)::bigint AS c FROM "public"."pfx_users"',
        );
        expect(rawCount.single['c'], 1);

        await Posts.where((p) => p.id.eq(post.id)).delete();
        expect(await Posts.count(), 0);
      });
    });

    test('vector index names and queries use the prefix', () {
      return orm.run((db) async {
        final doc = await Documents.insert(
          DocumentInsert(title: 'doc', embedding: Vector([1, 0, 0])),
        );
        final index = await orm.driver.query(
          'SELECT tablename, indexdef FROM pg_indexes '
          "WHERE schemaname = 'public' AND indexname = \$1",
          ['pfx_documents_embedding_idx'],
        );
        expect(index.single['tablename'], 'pfx_documents');
        expect(index.single['indexdef'], contains('pfx_documents'));

        final nearest = await Documents.where(
          (d) => d.embedding.cosineDistanceTo(Vector([1, 0, 0])).lt(0.1),
        ).toList();
        expect(nearest.map((d) => d.id), [doc.id]);

        final ctx = MigrationContext.internalWithOptions(
          orm.driver,
          dialect: const PostgresDialect(tablePrefix: 'pfx_'),
          allowDestructive: true,
        );
        await ctx.dropIndex('documents_embedding_idx', schema: 'public');
        expect(
          await orm.driver.query(
            r'SELECT 1 FROM pg_indexes WHERE indexname = $1',
            ['pfx_documents_embedding_idx'],
          ),
          isEmpty,
        );
        await ctx.createIndex(
          const IndexSpec(
            name: 'documents_embedding_idx',
            column: 'embedding',
            metric: VectorMetric.cosine,
          ),
          table: 'documents',
          schema: 'public',
          dimensions: 3,
        );
        expect(
          await orm.driver.query(
            r'SELECT 1 FROM pg_indexes WHERE indexname = $1',
            ['pfx_documents_embedding_idx'],
          ),
          hasLength(1),
        );
      });
    });

    test('migrations, migration history and resetDatabase respect prefix', () async {
      final mig = Orm(
        OrmConfig(
          database: PostgresDatabase(url),
          tables: [Tags],
          migrations: const [_CreatePrefixedTags()],
          tablePrefix: 'mig_',
          debug: true,
        ),
      );
      await mig.open();
      try {
        await mig.driver.execute(
          'DROP TABLE IF EXISTS "public"."mig_tags" CASCADE',
        );
        await mig.driver.execute(
          'DROP TABLE IF EXISTS "public"."mig__nj_orm_migrations" CASCADE',
        );

        await mig.migrate();
        final tables = await mig.driver.query(
          'SELECT table_name FROM information_schema.tables '
          "WHERE table_schema = 'public' AND table_name IN ('mig_tags', 'mig__nj_orm_migrations')",
        );
        expect(tables.map((row) => row['table_name']), {
          'mig_tags',
          'mig__nj_orm_migrations',
        });
        final history = await mig.driver.query(
          'SELECT COUNT(*)::bigint AS c FROM "public"."mig__nj_orm_migrations"',
        );
        expect(history.single['c'], 1);

        final inserted = await mig.run(
          (db) => Tags.insert(const TagInsert(name: 'migrated')),
        );
        expect(inserted.name, 'migrated');

        final temp = await Directory.systemTemp.createTemp('nj_orm_prefix_');
        addTearDown(() => temp.delete(recursive: true));
        final path = await mig.generateMigrations(
          outDir: '${temp.path}/migrations',
          snapshotFile: '${temp.path}/schema.json',
        );
        // Snapshot/migration names stay logical; the dialect prefixes at runtime.
        final source = await File(path!).readAsString();
        expect(source, contains(r'\"name\":\"tags\"'));
        expect(source, isNot(contains('mig_tags')));

        await mig.rollback(allowDestructive: true);
        final afterRollback = await mig.driver.query(
          'SELECT 1 FROM information_schema.tables '
          "WHERE table_schema = 'public' AND table_name = 'mig_tags'",
        );
        expect(afterRollback, isEmpty);

        await mig.migrate();
        await mig.resetDatabase();
        final afterReset = await mig.driver.query(
          'SELECT 1 FROM information_schema.tables '
          "WHERE table_schema = 'public' AND table_name IN ('mig_tags', 'mig__nj_orm_migrations')",
        );
        expect(afterReset, isEmpty);
      } finally {
        await mig.close();
      }
    });
  });

  test('rejects invalid table prefixes', () {
    expect(
      () => Orm(
        OrmConfig(
          database: PostgresDatabase(url),
          tables: const [],
          tablePrefix: 'bad.prefix',
        ),
      ),
      throwsArgumentError,
    );
  });
}
