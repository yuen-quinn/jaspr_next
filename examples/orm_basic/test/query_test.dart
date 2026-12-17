import 'dart:io';

import 'package:jaspr_next_orm/jaspr_next_orm.dart';
import 'package:orm_basic/models/post.dart';
import 'package:orm_basic/models/user.dart';
import 'package:test/test.dart';

void main() {
  late Orm orm;

  setUpAll(() async {
    final url =
        Platform.environment['TEST_DATABASE_URL'] ??
        'postgresql://postgres@127.0.0.1:55432/nj_orm_test?sslmode=disable';
    orm = Orm(
      OrmConfig(
        database: PostgresDatabase(url),
        tables: [Users, Posts],
        snowflake: const SnowflakeConfig(nodeId: 4),
        debug: true,
      ),
    );
    await orm.open();
    await orm.driver.execute('DROP TABLE IF EXISTS "public"."posts"');
    await orm.driver.execute('DROP TABLE IF EXISTS "public"."users"');
    await orm.sync();
  });

  tearDown(() async {
    await orm.driver.execute('TRUNCATE TABLE "public"."posts"');
    await orm.driver.execute('TRUNCATE TABLE "public"."users"');
  });

  tearDownAll(() async {
    await orm.close();
  });

  Future<User> insertUser(String email) => Users.insert(
    UserInsert(
      email: email,
      passwordHash: 'hash',
      displayName: email.split('@').first,
      balance: Decimal.zero,
    ),
  );

  Future<Post> insertPost(
    int authorId, {
    required String title,
    bool published = true,
    int views = 0,
  }) => Posts.insert(
    PostInsert(
      authorId: authorId,
      title: title,
      published: published,
      views: views,
    ),
  );

  test('inner join with typed projection and ordering', () {
    return orm.run((db) async {
      final alice = await insertUser('alice@example.com');
      final bob = await insertUser('bob@example.com');
      await insertPost(alice.id, title: 'A1', views: 10);
      await insertPost(alice.id, title: 'A2', views: 30);
      await insertPost(bob.id, title: 'B1', views: 20, published: false);

      final rows = await Users.join(Posts, on: (u, p) => u.id.eq(p.authorId))
          .where((u, p) => p.published.eq(true))
          .orderBy((u, p) => p.views.desc())
          .select2((u, p) => (u.email, p.title))
          .toList();

      expect(rows, [('alice@example.com', 'A2'), ('alice@example.com', 'A1')]);
    });
  });

  test('left join finds users without posts', () {
    return orm.run((db) async {
      final alice = await insertUser('alice@example.com');
      await insertUser('bob@example.com');
      await insertPost(alice.id, title: 'A1');

      final rows = await Users.leftJoin(
        Posts,
        on: (u, p) => u.id.eq(p.authorId),
      ).where((u, p) => p.id.isNull()).select((u, p) => u.email).toList();

      expect(rows, ['bob@example.com']);
    });
  });

  test('join aggregate with group by and having', () {
    return orm.run((db) async {
      final alice = await insertUser('alice@example.com');
      final bob = await insertUser('bob@example.com');
      await insertPost(alice.id, title: 'A1', views: 10);
      await insertPost(alice.id, title: 'A2', views: 30);
      await insertPost(bob.id, title: 'B1', views: 20);

      final rows = await Users.join(Posts, on: (u, p) => u.id.eq(p.authorId))
          .select3((u, p) => (u.email, count(p.id), sum(p.views)))
          .groupBy((u, p) => [u.email])
          .having((u, p) => count(p.id).gte(2))
          .toList();

      expect(rows.length, 1);
      expect(rows.single.$1, 'alice@example.com');
      expect(rows.single.$2, 2);
      expect(rows.single.$3, 40);
    });
  });

  test('single-table aggregate', () {
    return orm.run((db) async {
      final alice = await insertUser('alice@example.com');
      await insertPost(alice.id, title: 'A1', views: 10);
      await insertPost(alice.id, title: 'A2', views: 30);

      final rows = await Posts.select3(
        (p) => (p.authorId, count(p.id), avg(p.views)),
      ).groupBy((p) => [p.authorId]).toList();

      expect(rows.single.$1, alice.id);
      expect(rows.single.$2, 2);
      expect(rows.single.$3, 20);
    });
  });

  test('forUpdate runs inside a transaction', () {
    return orm.run((db) async {
      final alice = await insertUser('alice@example.com');

      await orm.transaction((tx) async {
        final locked = await Users.where(
          (u) => u.id.eq(alice.id),
        ).forUpdate().firstOrNull();
        expect(locked?.email, 'alice@example.com');
      });
    });
  });

  test('distinct join projection', () {
    return orm.run((db) async {
      final alice = await insertUser('alice@example.com');
      await insertPost(alice.id, title: 'A1');
      await insertPost(alice.id, title: 'A2');

      final rows = await Users.join(
        Posts,
        on: (u, p) => u.id.eq(p.authorId),
      ).select((u, p) => u.email).distinctRows().toList();

      expect(rows, ['alice@example.com']);
    });
  });

  test('IN subquery filters rows', () {
    return orm.run((db) async {
      final alice = await insertUser('alice@example.com');
      final bob = await insertUser('bob@example.com');
      await insertPost(alice.id, title: 'A1');
      await insertPost(bob.id, title: 'B1');

      final aliceIds = Users.select(
        (u) => u.id,
      ).where((u) => u.email.eq('alice@example.com'));

      final posts = await Posts.where(
        (p) => p.authorId.inSubquery(aliceIds),
      ).toList();

      expect(posts.map((p) => p.title), ['A1']);
    });
  });

  test('correlated EXISTS subquery', () {
    return orm.run((db) async {
      final alice = await insertUser('alice@example.com');
      await insertUser('bob@example.com');
      await insertPost(alice.id, title: 'A1');

      final outer = Users.as('u');
      final inner = Posts.as('p');

      final rows = await outer
          .where((u) => exists(inner.where((p) => p.authorId.eq(u.id))))
          .select((u) => u.email)
          .toList();

      expect(rows, ['alice@example.com']);
    });
  });

  test('window row_number partitions by author', () {
    return orm.run((db) async {
      final alice = await insertUser('alice@example.com');
      final bob = await insertUser('bob@example.com');
      await insertPost(alice.id, title: 'A1', views: 10);
      await insertPost(alice.id, title: 'A2', views: 30);
      await insertPost(bob.id, title: 'B1', views: 20);

      final rows = await Posts.select2(
        (p) => (
          p.title,
          rowNumber().over(
            partitionBy: [p.authorId],
            orderBy: [p.views.desc()],
          ),
        ),
      ).orderBy((p) => p.title.asc()).toList();

      expect(rows, [('A1', 2), ('A2', 1), ('B1', 1)]);
    });
  });
}
