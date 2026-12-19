import 'dart:typed_data';

import 'package:jaspr_next_orm/jaspr_next_orm.dart';
import 'package:orm_basic/models/comment.dart';
import 'package:orm_basic/models/order_item.dart';
import 'package:orm_basic/models/post.dart';
import 'package:orm_basic/models/profile.dart';
import 'package:orm_basic/models/role_record.dart';
import 'package:orm_basic/models/sqlite_record.dart';
import 'package:orm_basic/models/status_record.dart';
import 'package:orm_basic/models/tag.dart';
import 'package:orm_basic/models/user.dart';
import 'package:test/test.dart' hide Tags;

void main() {
  late Orm orm;

  Orm buildOrm() => Orm(
    OrmConfig(
      database: SqliteDatabase.memory(),
      tables: [
        Users,
        Posts,
        Comments,
        Profiles,
        Tags,
        OrderItems,
        RoleRecords,
        StatusRecords,
        SqliteRecords,
      ],
      snowflake: const SnowflakeConfig(nodeId: 7),
      debug: true,
    ),
  );

  setUp(() async {
    orm = buildOrm();
    await orm.open();
    await orm.sync();
    await orm.driver.execute(
      'CREATE TABLE "post_tags" ('
      '"post_id" INTEGER NOT NULL, '
      '"tag_id" INTEGER NOT NULL, '
      'PRIMARY KEY ("post_id", "tag_id"))',
    );
  });

  tearDown(() => orm.close());

  Future<User> insertUser(String email, {String? displayName}) => Users.insert(
    UserInsert(
      email: email,
      passwordHash: 'hash-$email',
      displayName: displayName ?? email.split('@').first,
      balance: Decimal.parse('12.50'),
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

  test('insert assigns a Snowflake id and omits hidden fields from JSON', () {
    return orm.run((db) async {
      final user = await insertUser('alex@example.com');

      expect(user.id, greaterThan(0));
      final json = user.toJson();
      expect(json['id'], isA<String>());
      expect(json.containsKey('password_hash'), isFalse);
      expect(json['email'], 'alex@example.com');
      expect(json['balance'], '12.5');

      final found = await Users.findByPk(user.id);
      expect(found?.email, 'alex@example.com');
      expect(found?.balance, Decimal.parse('12.5'));
      expect(found?.createdAt.isUtc, isTrue);
    });
  });

  test(
    'auto increment and all SQLite-supported column types round-trip',
    () async {
      final happenedAt = DateTime.utc(2024, 1, 2, 3, 4, 5);
      final record = await orm.run(
        (db) => SqliteRecords.insert(
          SqliteRecordInsert(
            tags: ['a', 'b'],
            scores: [1, 2, 3],
            ids: ['u-1', 'u-2'],
            ip: '10.0.0.1',
            data: {'name': 'value', 'count': 3},
            blob: Uint8List.fromList([1, 2, 3]),
            amount: Decimal.parse('123.4500'),
            active: true,
            happenedAt: happenedAt,
            label: 'hello',
          ),
        ),
      );

      expect(record.id, 1);
      final found = await orm.run((db) => SqliteRecords.findByPk(record.id));
      expect(found, isNotNull);
      expect(found!.tags, ['a', 'b']);
      expect(found.scores, [1, 2, 3]);
      expect(found.ids, ['u-1', 'u-2']);
      expect(found.ip, '10.0.0.1');
      expect(found.data, {'name': 'value', 'count': 3});
      expect(found.blob, [1, 2, 3]);
      expect(found.amount, Decimal.parse('123.45'));
      expect(found.active, isTrue);
      expect(found.happenedAt, happenedAt);
      expect(found.label, 'hello');
    },
  );

  test('varchar length and enum CHECK constraints are enforced', () async {
    final base = SqliteRecordInsert(
      tags: const [],
      scores: const [],
      ids: const [],
      ip: '127.0.0.1',
      blob: Uint8List(0),
      amount: Decimal.zero,
      active: false,
      happenedAt: DateTime.utc(2024),
      label: 'ok',
    );

    await expectLater(
      orm.run(
        (db) => SqliteRecords.insert(
          SqliteRecordInsert(
            tags: base.tags,
            scores: base.scores,
            ids: base.ids,
            ip: base.ip,
            blob: base.blob,
            amount: base.amount,
            active: base.active,
            happenedAt: base.happenedAt,
            label: 'this-label-is-too-long',
          ),
        ),
      ),
      throwsA(isA<OrmCheckViolation>()),
    );

    await expectLater(
      orm.run(
        (db) => StatusRecords.insert(
          const StatusRecordInsert(
            title: 'invalid',
            status: TaskStatus.active,
            previous: null,
          ),
        ),
      ),
      completes,
    );
  });

  test('batch insert, upsert and auto increment RETURNING', () async {
    final records = await orm.run(
      (db) => SqliteRecords.insertAll([
        SqliteRecordInsert(
          tags: const ['a'],
          scores: const [1],
          ids: const [],
          ip: '1.1.1.1',
          blob: Uint8List(0),
          amount: Decimal.one,
          active: true,
          happenedAt: DateTime.utc(2024),
          label: 'one',
        ),
        SqliteRecordInsert(
          tags: const ['b'],
          scores: const [2],
          ids: const [],
          ip: '2.2.2.2',
          blob: Uint8List(0),
          amount: Decimal.fromInt(2),
          active: false,
          happenedAt: DateTime.utc(2025),
          label: 'two',
        ),
      ]),
    );
    expect(records.map((record) => record.id), [1, 2]);
    expect(records.map((record) => record.label), ['one', 'two']);

    final inserted = await orm.run(
      (db) => Users.insertAll([
        UserInsert(
          email: 'batch-1@example.com',
          passwordHash: 'h1',
          displayName: 'One',
          balance: Decimal.zero,
        ),
        UserInsert(
          email: 'batch-2@example.com',
          passwordHash: 'h2',
          displayName: 'Two',
          balance: Decimal.zero,
        ),
      ]),
    );
    expect(inserted, hasLength(2));
    expect(inserted.map((user) => user.id).toSet(), hasLength(2));

    final upserted = await orm.run(
      (db) => Users.upsert(
        [
          UserInsert(
            email: 'batch-1@example.com',
            passwordHash: 'h1',
            displayName: 'One Updated',
            balance: Decimal.one,
          ),
        ],
        conflict: (cols) => [cols.email],
        update: (cols) => [cols.displayName, cols.balance],
      ),
    );
    expect(upserted.single.displayName, 'One Updated');
    expect(upserted.single.balance, Decimal.one);
    expect(await orm.run((db) => Users.count()), 2);
  });

  test('relations include, lazy loading and relation predicates', () async {
    await orm.run((db) async {
      final alice = await insertUser('alice@example.com');
      final bob = await insertUser('bob@example.com');
      final post = await insertPost(alice.id, 'A');
      await Comments.insert(
        CommentInsert(postId: post.id, authorId: bob.id, body: 'hello'),
      );
      await Profiles.insert(ProfileInsert(userId: alice.id, bio: 'bio'));

      final loaded = await Users.where((u) => u.email.eq('alice@example.com'))
          .include(
            (u) => [
              u.posts.include((p) => [p.comments]),
              u.profile,
            ],
          )
          .first();
      expect(loaded.posts.map((p) => p.title), ['A']);
      expect(loaded.posts.single.comments.single.body, 'hello');
      expect(loaded.profile?.bio, 'bio');

      final lazyPost = await Posts.findByPk(post.id);
      expect((await lazyPost!.loadAuthor())?.email, 'alice@example.com');
      expect((await lazyPost.loadComments()).single.body, 'hello');

      final withPost = await Users.where(
        (u) => u.posts.any((p) => p.title.eq('A')),
      ).toList();
      expect(withPost.map((u) => u.email), ['alice@example.com']);
      final withoutPost = await Users.where(
        (u) => u.posts.none((p) => p.title.eq('A')),
      ).toList();
      expect(withoutPost.map((u) => u.email), ['bob@example.com']);
    });
  });

  test('many-to-many through table works', () async {
    await orm.run((db) async {
      final author = await insertUser('author@example.com');
      final post = await insertPost(author.id, 'Tagged');
      final tag = await Tags.insert(const TagInsert(name: 'dart'));
      await orm.driver.execute(
        'INSERT INTO "post_tags" ("post_id", "tag_id") VALUES (?, ?)',
        [post.id, tag.id],
      );

      final loaded = await Posts.where(
        (p) => p.id.eq(post.id),
      ).include((p) => [p.tags]).first();
      expect(loaded.tags.map((t) => t.name), ['dart']);
    });
  });

  test('optimistic locking and soft delete', () async {
    await orm.run((db) async {
      final user = await insertUser('lock@example.com');
      expect(user.version, 0);

      final updated = await Users.where(
        (u) => u.id.eq(user.id),
      ).expectVersion(0).update(UserPatch(displayName: Optional.set('New')));
      expect(updated, 1);

      await expectLater(
        Users.where((u) => u.id.eq(user.id))
            .expectVersion(0)
            .update(UserPatch(displayName: Optional.set('Stale'))),
        throwsA(isA<OrmOptimisticLockException>()),
      );

      final fresh = await Users.findByPk(user.id);
      expect(fresh?.displayName, 'New');
      expect(fresh?.version, 1);

      final deleted = await Users.where((u) => u.id.eq(user.id)).delete();
      expect(deleted, 1);
      expect(await Users.findByPk(user.id), isNull);
      expect(
        (await Users.where(
          (u) => u.id.eq(user.id),
        ).withDeleted().toList()).single.deletedAt,
        isNotNull,
      );

      final hard = await Users.where(
        (u) => u.id.eq(user.id),
      ).withDeleted().hardDelete().delete();
      expect(hard, 1);
      expect(await Users.count(), 0);
    });
  });

  test('offset and cursor pagination', () async {
    await orm.run((db) async {
      final author = await insertUser('page@example.com');
      for (var i = 0; i < 5; i++) {
        await insertPost(author.id, 'P$i');
      }

      final page = await Posts.where(
        (p) => p.authorId.eq(author.id),
      ).orderBy((p) => p.id.asc()).paginate(page: 2, pageSize: 2);
      expect(page.total, 5);
      expect(page.items.map((p) => p.title), ['P2', 'P3']);
      expect(page.hasNext, isTrue);

      final first = await Posts.where(
        (p) => p.authorId.eq(author.id),
      ).cursorPage(limit: 2);
      expect(first.items.map((p) => p.title), ['P0', 'P1']);
      expect(first.hasMore, isTrue);
      final second = await Posts.where(
        (p) => p.authorId.eq(author.id),
      ).cursorPage(limit: 2, after: first.nextCursor);
      expect(second.items.map((p) => p.title), ['P2', 'P3']);
    });
  });

  test('LIKE is case-sensitive and ILIKE is ASCII case-insensitive', () async {
    await orm.run((db) async {
      await insertUser('a@example.com', displayName: 'Alice');
      await insertUser('b@example.com', displayName: 'alice');
      await insertUser('c@example.com', displayName: 'ALICE');

      final exact = await Users.where(
        (u) => u.displayName.like('Ali%'),
      ).toList();
      expect(exact.map((u) => u.displayName), ['Alice']);
      final caseInsensitive = await Users.where(
        (u) => u.displayName.ilike('ali%'),
      ).toList();
      expect(caseInsensitive.map((u) => u.displayName).toSet(), {
        'Alice',
        'alice',
        'ALICE',
      });
      final starts = await Users.where(
        (u) => u.displayName.startsWith('Ali'),
      ).toList();
      expect(starts.map((u) => u.displayName), ['Alice']);

      await insertUser('d@example.com', displayName: '%literal');
      final escaped = await Users.where(
        (u) => u.displayName.startsWith('%'),
      ).toList();
      expect(escaped.map((u) => u.displayName), ['%literal']);
    });
  });

  test('joins, aggregates, subqueries and projections', () async {
    await orm.run((db) async {
      final alice = await insertUser('alice@example.com');
      final bob = await insertUser('bob@example.com');
      await insertPost(alice.id, 'A');
      await insertPost(alice.id, 'B');
      await insertPost(bob.id, 'C', published: false);

      final joined =
          await Posts.join(Users, on: (post, user) => post.authorId.eq(user.id))
              .where((post, user) => post.published.eq(true))
              .select2((post, user) => (post.title, user.email))
              .orderBy((post, user) => post.title.asc())
              .toList();
      expect(joined, [('A', 'alice@example.com'), ('B', 'alice@example.com')]);

      final grouped = await Posts.all()
          .groupBy((post) => [post.authorId])
          .select2((post) => (post.authorId, count()))
          .toList();
      expect(
        {for (final row in grouped) row.$1: row.$2},
        {alice.id: 2, bob.id: 1},
      );

      final authors = await Users.where(
        (user) => user.id.inSubquery(
          Posts.where(
            (post) => post.published.eq(true),
          ).select((post) => post.authorId),
        ),
      ).orderBy((user) => user.email.asc()).toList();
      expect(authors.map((user) => user.email), ['alice@example.com']);

      final window = await Posts.select2(
        (post) => (post.title, rowNumber().over(orderBy: [post.id.asc()])),
      ).orderBy((post) => post.id.asc()).toList();
      expect(window.map((row) => row.$2), [1, 2, 3]);
    });
  });

  test('transaction, savepoint and read-only behaviour', () async {
    await orm.run((db) async {
      await db.transaction((tx) async {
        await tx.insert(
          Users,
          UserInsert(
            email: 'outer@example.com',
            passwordHash: 'h',
            displayName: 'Outer',
            balance: Decimal.zero,
          ),
        );
        await expectLater(
          tx.transaction((inner) async {
            await inner.insert(
              Users,
              UserInsert(
                email: 'inner@example.com',
                passwordHash: 'h',
                displayName: 'Inner',
                balance: Decimal.zero,
              ),
            );
            throw StateError('rollback inner');
          }),
          throwsA(isA<StateError>()),
        );
      });
      expect(await Users.count(), 1);
      expect(await Users.findByPk((await Users.all().first()).id), isNotNull);

      await expectLater(
        orm.transaction((tx) async {
          await tx.insert(
            Users,
            UserInsert(
              email: 'readonly@example.com',
              passwordHash: 'h',
              displayName: 'RO',
              balance: Decimal.zero,
            ),
          );
        }, readOnly: true),
        throwsA(isA<OrmReadOnlyError>()),
      );
      expect(await Users.count(), 1);

      await expectLater(
        orm.transaction((tx) async {
          await tx.cachedFor('key', () async => 1);
        }),
        throwsA(isA<StateError>()),
      );
    });
  });
}
