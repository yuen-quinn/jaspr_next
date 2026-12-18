import 'dart:io';

import 'package:jaspr_next_orm/jaspr_next_orm.dart';
import 'package:orm_basic/models/comment.dart';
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
        tables: [Users, Posts, Comments],
        snowflake: const SnowflakeConfig(nodeId: 8),
        debug: true,
      ),
    );
    await orm.open();
    await orm.driver.execute('DROP TABLE IF EXISTS "public"."comments"');
    await orm.driver.execute('DROP TABLE IF EXISTS "public"."posts"');
    await orm.driver.execute('DROP TABLE IF EXISTS "public"."users"');
    await orm.sync();
  });

  setUp(() async {
    await orm.driver.execute('TRUNCATE TABLE "public"."comments"');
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

  Future<Post> insertPost(int authorId, String title) => Posts.insert(
    PostInsert(authorId: authorId, title: title, published: true, views: 0),
  );

  Future<Comment> insertComment(int postId, int authorId, String body) =>
      Comments.insert(
        CommentInsert(postId: postId, authorId: authorId, body: body),
      );

  test('three-table join with typed projection and filter', () async {
    await orm.run((db) async {
      final alice = await insertUser('alice@example.com');
      final bob = await insertUser('bob@example.com');
      final post = await insertPost(alice.id, 'Hello');
      await insertComment(post.id, bob.id, 'nice post');
      await insertComment(post.id, alice.id, 'thanks');

      final rows = await Users.join(Posts, on: (u, p) => u.id.eq(p.authorId))
          .join(Comments, on: (u, p, c) => p.id.eq(c.postId))
          .where((u, p, c) => c.body.contains('nice'))
          .orderBy((u, p, c) => c.body.asc())
          .select3((u, p, c) => (u.email, p.title, c.body))
          .toList();

      expect(rows, [('alice@example.com', 'Hello', 'nice post')]);
    });
  });

  test('four-table join with self-join alias', () async {
    await orm.run((db) async {
      final alice = await insertUser('alice@example.com');
      final bob = await insertUser('bob@example.com');
      final post = await insertPost(alice.id, 'Hello');
      await insertComment(post.id, bob.id, 'nice post');
      final commenter = Users.as('commenter');

      final rows = await Users.join(Posts, on: (u, p) => u.id.eq(p.authorId))
          .join(Comments, on: (u, p, c) => p.id.eq(c.postId))
          .join(commenter, on: (u, p, c, ce) => c.authorId.eq(ce.id))
          .select4((u, p, c, ce) => (u.email, p.title, c.body, ce.email))
          .toList();

      expect(rows, [
        ('alice@example.com', 'Hello', 'nice post', 'bob@example.com'),
      ]);
    });
  });

  test('joined update only touches matching rows', () async {
    await orm.run((db) async {
      final alice = await insertUser('alice@example.com');
      final bob = await insertUser('bob@example.com');
      await insertPost(alice.id, 'Target');
      await insertPost(bob.id, 'Other');

      final updated = await Users.join(Posts, on: (u, p) => u.id.eq(p.authorId))
          .where((u, p) => p.title.eq('Target'))
          .update(UserPatch(displayName: Optional.set('Updated')));

      expect(updated, 1);
      expect((await Users.findByPk(alice.id))?.displayName, 'Updated');
      expect((await Users.findByPk(bob.id))?.displayName, 'bob');
    });
  });

  test('left join update can target rows without related rows', () async {
    await orm.run((db) async {
      final alice = await insertUser('alice@example.com');
      final bob = await insertUser('bob@example.com');
      await insertPost(alice.id, 'Has post');

      final updated =
          await Users.leftJoin(Posts, on: (u, p) => u.id.eq(p.authorId))
              .where((u, p) => p.id.isNull())
              .update(UserPatch(displayName: Optional.set('No posts')));

      expect(updated, 1);
      expect((await Users.findByPk(bob.id))?.displayName, 'No posts');
      expect((await Users.findByPk(alice.id))?.displayName, 'alice');
    });
  });

  test('joined delete soft deletes matching rows', () async {
    await orm.run((db) async {
      final alice = await insertUser('alice@example.com');
      final bob = await insertUser('bob@example.com');
      await insertPost(alice.id, 'Delete me');
      await insertPost(bob.id, 'Keep me');

      final deleted = await Users.join(
        Posts,
        on: (u, p) => u.id.eq(p.authorId),
      ).where((u, p) => p.title.eq('Delete me')).delete();

      expect(deleted, 1);
      expect(await Users.findByPk(alice.id), isNull);
      expect(
        await Users.where((u) => u.id.eq(alice.id)).withDeleted().firstOrNull(),
        isNotNull,
      );
      expect(await Users.findByPk(bob.id), isNotNull);
    });
  });

  test(
    'joined update refuses without where and honors expectVersion',
    () async {
      await orm.run((db) async {
        final alice = await insertUser('alice@example.com');
        await insertPost(alice.id, 'Versioned');

        await expectLater(
          Users.join(
            Posts,
            on: (u, p) => u.id.eq(p.authorId),
          ).update(UserPatch(displayName: Optional.set('Nope'))),
          throwsA(isA<StateError>()),
        );

        await expectLater(
          Users.join(Posts, on: (u, p) => u.id.eq(p.authorId))
              .where((u, p) => p.title.eq('Versioned'))
              .expectVersion(alice.version + 99)
              .update(UserPatch(displayName: Optional.set('Stale'))),
          throwsA(isA<OrmOptimisticLockException>()),
        );
      });
    },
  );
}
