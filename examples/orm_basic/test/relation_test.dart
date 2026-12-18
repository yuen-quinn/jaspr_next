import 'dart:io';

import 'package:jaspr_next_orm/jaspr_next_orm.dart';
import 'package:orm_basic/models/comment.dart';
import 'package:orm_basic/models/post.dart';
import 'package:orm_basic/models/profile.dart';
import 'package:orm_basic/models/tag.dart' as models;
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
        tables: [Users, Posts, Comments, Profiles, models.Tags],
        snowflake: const SnowflakeConfig(nodeId: 9),
        debug: true,
      ),
    );
    await orm.open();
    for (final table in [
      'post_tags',
      'comments',
      'posts',
      'profiles',
      'users',
      'tags',
    ]) {
      await orm.driver.execute(
        'DROP TABLE IF EXISTS "public"."$table" CASCADE',
      );
    }
    await orm.sync();
    await orm.driver.execute(
      'CREATE TABLE "public"."post_tags" ('
      '"post_id" bigint NOT NULL, '
      '"tag_id" bigint NOT NULL, '
      'PRIMARY KEY ("post_id", "tag_id"))',
    );
  });

  setUp(() async {
    await orm.driver.execute(
      'TRUNCATE TABLE "public"."post_tags", "public"."comments", "public"."posts", '
      '"public"."profiles", "public"."users", "public"."tags"',
    );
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
    int authorId,
    String title, {
    bool published = true,
  }) => Posts.insert(
    PostInsert(
      authorId: authorId,
      title: title,
      published: published,
      views: 0,
    ),
  );

  Future<Comment> insertComment(int postId, int authorId, String body) =>
      Comments.insert(
        CommentInsert(postId: postId, authorId: authorId, body: body),
      );

  test('nested include loads one-to-many, many-to-one and filters', () async {
    await orm.run((db) async {
      final alice = await insertUser('alice@example.com');
      final bob = await insertUser('bob@example.com');
      final a = await insertPost(alice.id, 'A');
      await insertPost(alice.id, 'B');
      await insertComment(a.id, bob.id, 'first');
      await insertComment(a.id, alice.id, 'second');

      final users = await Users.where((u) => u.email.eq('alice@example.com'))
          .include(
            (u) => [
              u.posts.include((p) => [p.comments, p.author]),
            ],
          )
          .toList();
      expect(users, hasLength(1));
      final posts = users.single.posts;
      expect(posts, hasLength(2));
      final loadedA = posts.firstWhere((p) => p.title == 'A');
      expect(loadedA.comments.map((c) => c.body).toSet(), {'first', 'second'});
      expect(loadedA.author?.email, 'alice@example.com');

      final filtered = await Users.where(
        (u) => u.email.eq('alice@example.com'),
      ).include((u) => [u.posts.where((p) => p.title.eq('B'))]).firstOrNull();
      expect(filtered?.posts.map((p) => p.title), ['B']);
    });
  });

  test('lazy relation loaders load children and parents', () async {
    await orm.run((db) async {
      final alice = await insertUser('alice@example.com');
      final bob = await insertUser('bob@example.com');
      final post = await insertPost(alice.id, 'Lazy');
      await insertComment(post.id, bob.id, 'hello');
      await Profiles.insert(ProfileInsert(userId: alice.id, bio: 'bio'));

      final loadedPost = await Posts.findByPk(post.id);
      expect((await loadedPost!.loadAuthor())?.email, 'alice@example.com');
      final comments = await loadedPost.loadComments();
      expect(comments.map((c) => c.body), ['hello']);

      final loadedAlice = await Users.findByPk(alice.id);
      expect((await loadedAlice!.loadPosts()).map((p) => p.title), ['Lazy']);
      expect((await loadedAlice.loadProfile())?.bio, 'bio');
    });
  });

  test('relation graph predicates filter across relations', () async {
    await orm.run((db) async {
      final alice = await insertUser('alice@example.com');
      final bob = await insertUser('bob@example.com');
      final a = await insertPost(alice.id, 'A');
      await insertComment(a.id, bob.id, 'needle');

      final withA = await Users.where(
        (u) => u.posts.any((p) => p.title.eq('A')),
      ).toList();
      expect(withA.map((u) => u.email), ['alice@example.com']);

      final withoutA = await Users.where(
        (u) => u.posts.none((p) => p.title.eq('A')),
      ).toList();
      expect(withoutA.map((u) => u.email), ['bob@example.com']);

      final nested = await Users.where(
        (u) => u.posts.any((p) => p.comments.any((c) => c.body.eq('needle'))),
      ).toList();
      expect(nested.map((u) => u.email), ['alice@example.com']);
    });
  });

  test('one-to-one include works from both sides', () async {
    await orm.run((db) async {
      final alice = await insertUser('alice@example.com');
      await Profiles.insert(
        ProfileInsert(userId: alice.id, bio: 'profile bio'),
      );

      final user = await Users.where(
        (u) => u.id.eq(alice.id),
      ).include((u) => [u.profile]).firstOrNull();
      expect(user?.profile?.bio, 'profile bio');

      final profile = await Profiles.where(
        (p) => p.userId.eq(alice.id),
      ).include((p) => [p.user]).firstOrNull();
      expect(profile?.user?.email, 'alice@example.com');
    });
  });

  test(
    'cascade save persists nested user, posts, comments and profile',
    () async {
      await orm.run((db) async {
        final draft = User(
          id: 0,
          email: 'cascade@example.com',
          passwordHash: 'hash',
          displayName: 'Cascade',
          balance: Decimal.zero,
          createdAt: DateTime.utc(2026, 1, 1),
          posts: [
            Post(
              id: 0,
              authorId: 0,
              title: 'P1',
              published: true,
              views: 0,
              createdAt: DateTime.utc(2026, 1, 1),
              comments: [
                Comment(
                  id: 0,
                  postId: 0,
                  authorId: 0,
                  body: 'nested comment',
                  createdAt: DateTime.utc(2026, 1, 1),
                ),
              ],
            ),
          ],
          profile: Profile(
            id: 0,
            userId: 0,
            bio: 'nested profile',
            createdAt: DateTime.utc(2026, 1, 1),
          ),
        );

        final saved = await Users.save(draft, cascade: true);
        expect(saved.id, greaterThan(0));
        expect(saved.posts, hasLength(1));
        expect(saved.posts.single.id, greaterThan(0));
        expect(saved.posts.single.authorId, saved.id);
        expect(saved.posts.single.comments, hasLength(1));
        expect(
          saved.posts.single.comments.single.postId,
          saved.posts.single.id,
        );
        expect(saved.profile?.id, greaterThan(0));
        expect(saved.profile?.userId, saved.id);

        final loaded = await Users.where((u) => u.id.eq(saved.id))
            .include(
              (u) => [
                u.posts.include((p) => [p.comments]),
                u.profile,
              ],
            )
            .firstOrNull();
        expect(loaded?.posts.single.comments.single.body, 'nested comment');
        expect(loaded?.profile?.bio, 'nested profile');
      });
    },
  );

  test('many-to-many include, lazy load and cascade save', () async {
    await orm.run((db) async {
      final alice = await insertUser('alice@example.com');
      final draft = Post(
        id: 0,
        authorId: alice.id,
        title: 'Tagged',
        published: true,
        views: 0,
        createdAt: DateTime.utc(2026, 1, 1),
        tags: [
          models.Tag(id: 0, name: 'dart'),
          models.Tag(id: 0, name: 'orm'),
        ],
      );

      final saved = await Posts.save(draft, cascade: true);
      expect(saved.id, greaterThan(0));
      expect(saved.tags, hasLength(2));
      expect(saved.tags.map((t) => t.name).toSet(), {'dart', 'orm'});
      expect(saved.tags.every((t) => t.id > 0), isTrue);

      final loaded = await Posts.where(
        (p) => p.id.eq(saved.id),
      ).include((p) => [p.tags]).firstOrNull();
      expect(loaded?.tags.map((t) => t.name).toSet(), {'dart', 'orm'});

      final lazy = await saved.loadTags();
      expect(lazy.map((t) => t.name).toSet(), {'dart', 'orm'});
    });
  });
}
