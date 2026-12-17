import 'dart:io';

import 'package:jaspr_next_orm/jaspr_next_orm.dart';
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
        tables: [Users],
        snowflake: const SnowflakeConfig(nodeId: 3),
        debug: true,
      ),
    );
    await orm.open();
    await orm.driver.execute('DROP TABLE IF EXISTS "public"."users"');
    await orm.sync();
  });

  tearDown(() async {
    await orm.driver.execute('TRUNCATE TABLE "public"."users"');
  });

  tearDownAll(() async {
    await orm.close();
  });

  test('insert assigns a Snowflake id and omits hidden fields from JSON', () {
    return orm.run((db) async {
      final user = await Users.insert(
        UserInsert(
          email: 'alex@example.com',
          passwordHash: 'hash-a',
          displayName: 'Alex',
          balance: Decimal.parse('12.50'),
        ),
      );

      expect(user.id, greaterThan(0));
      final json = user.toJson();
      expect(json['id'], isA<String>());
      expect(json.containsKey('password_hash'), isFalse);
      expect(json['email'], 'alex@example.com');
      expect(json['balance'], '12.5');
    });
  });

  test('finds by pk, filters by hidden column and selects a column', () {
    return orm.run((db) async {
      final user = await Users.insert(
        UserInsert(
          email: 'bob@example.com',
          passwordHash: 'hash-b',
          displayName: 'Bob',
          balance: Decimal.parse('0.00'),
        ),
      );

      final found = await Users.findByPk(user.id);
      expect(found?.email, 'bob@example.com');

      final byHash = await Users.where(
        (u) => u.passwordHash.eq('hash-b'),
      ).firstOrNull();
      expect(byHash?.id, user.id);

      final emails = await Users.select((u) => u.email).toList();
      expect(emails, ['bob@example.com']);

      final preview = Users.where((u) => u.id.eq(user.id)).toSql(session: db);
      expect(preview, contains('SELECT'));
      expect(preview, contains(r'$1'));
    });
  });

  test('update bumps version, soft delete hides rows', () {
    return orm.run((db) async {
      final user = await Users.insert(
        UserInsert(
          email: 'carol@example.com',
          passwordHash: 'hash-c',
          displayName: 'Carol',
          balance: Decimal.parse('1.00'),
        ),
      );

      final updated = await Users.where(
        (u) => u.id.eq(user.id),
      ).update(UserPatch(displayName: Optional.set('Carol Updated')));
      expect(updated, 1);

      final found = await Users.findByPk(user.id);
      expect(found?.displayName, 'Carol Updated');
      expect(found?.version, 1);

      final deleted = await Users.where((u) => u.id.eq(user.id)).delete();
      expect(deleted, 1);

      expect(await Users.findByPk(user.id), isNull);
      expect(await Users.count(), 0);
      expect(
        await Users.where((u) => u.id.eq(user.id)).withDeleted().count(),
        1,
      );
    });
  });

  test('multiple inserts produce increasing ids', () {
    return orm.run((db) async {
      final first = await Users.insert(
        UserInsert(
          email: 'one@example.com',
          passwordHash: 'h1',
          displayName: 'One',
          balance: Decimal.zero,
        ),
      );
      final second = await Users.insert(
        UserInsert(
          email: 'two@example.com',
          passwordHash: 'h2',
          displayName: 'Two',
          balance: Decimal.zero,
        ),
      );
      expect(second.id, greaterThan(first.id));
    });
  });

  test('unique violations are mapped to OrmUniqueViolation', () {
    return orm.run((db) async {
      Future<void> insert(String email) => Users.insert(
        UserInsert(
          email: email,
          passwordHash: 'h',
          displayName: 'Dup',
          balance: Decimal.zero,
        ),
      );

      await insert('dup@example.com');
      await expectLater(
        insert('dup@example.com'),
        throwsA(isA<OrmUniqueViolation>()),
      );
    });
  });

  test('insertAll inserts every row', () {
    return orm.run((db) async {
      final rows = await Users.insertAll([
        UserInsert(
          email: 'a@example.com',
          passwordHash: 'ha',
          displayName: 'A',
          balance: Decimal.zero,
        ),
        UserInsert(
          email: 'b@example.com',
          passwordHash: 'hb',
          displayName: 'B',
          balance: Decimal.zero,
        ),
      ]);
      expect(rows.length, 2);
      expect(await Users.count(), 2);
    });
  });

  test('batch insert uses one statement and returns all rows', () {
    return orm.run((db) async {
      final rows = await Users.insertAll([
        for (var i = 0; i < 120; i++)
          UserInsert(
            email: 'batch$i@example.com',
            passwordHash: 'h$i',
            displayName: 'User $i',
            balance: Decimal.zero,
          ),
      ], batchSize: 500);

      expect(rows.length, 120);
      expect(await Users.count(), 120);
    });
  });

  test('upsert updates conflicting rows and keeps one row', () {
    return orm.run((db) async {
      await Users.insert(
        UserInsert(
          email: 'upsert@example.com',
          passwordHash: 'h',
          displayName: 'Before',
          balance: Decimal.zero,
        ),
      );

      final rows = await Users.upsert(
        [
          UserInsert(
            email: 'upsert@example.com',
            passwordHash: 'h2',
            displayName: 'After',
            balance: Decimal.parse('2.00'),
          ),
        ],
        conflict: (u) => [u.email],
        update: (u) => [u.displayName, u.balance],
      );

      expect(rows.length, 1);
      expect(rows.single.displayName, 'After');
      expect(await Users.count(), 1);
    });
  });

  test('optimistic locking rejects stale versions', () {
    return orm.run((db) async {
      final user = await Users.insert(
        UserInsert(
          email: 'version@example.com',
          passwordHash: 'h',
          displayName: 'V1',
          balance: Decimal.zero,
        ),
      );

      await Users.where(
        (u) => u.id.eq(user.id),
      ).expectVersion(0).update(UserPatch(displayName: Optional.set('V2')));

      final current = await Users.findByPk(user.id);
      expect(current?.version, 1);

      await expectLater(
        Users.where((u) => u.id.eq(user.id))
            .expectVersion(0)
            .update(UserPatch(displayName: Optional.set('stale'))),
        throwsA(isA<OrmOptimisticLockException>()),
      );
    });
  });

  test('cursor pagination walks by primary key', () {
    return orm.run((db) async {
      final inserted = <User>[];
      for (var i = 0; i < 5; i++) {
        inserted.add(
          await Users.insert(
            UserInsert(
              email: 'page$i@example.com',
              passwordHash: 'h',
              displayName: 'Page $i',
              balance: Decimal.zero,
            ),
          ),
        );
      }

      final first = await Users.all().cursorPage(limit: 2);
      expect(first.items.length, 2);
      expect(first.hasMore, isTrue);
      expect(first.nextCursor, isA<int>());

      final second = await Users.all().cursorPage(
        limit: 2,
        after: first.nextCursor,
      );
      expect(second.items.length, 2);
      expect(second.hasMore, isTrue);

      final third = await Users.all().cursorPage(
        limit: 2,
        after: second.nextCursor,
      );
      expect(third.items.length, 1);
      expect(third.hasMore, isFalse);

      final ids = [
        ...first.items.map((u) => u.id),
        ...second.items.map((u) => u.id),
        ...third.items.map((u) => u.id),
      ];
      expect(ids, inserted.map((u) => u.id).toList());
    });
  });

  test('offset pagination returns pages with total counts', () {
    return orm.run((db) async {
      final inserted = <User>[];
      for (var i = 0; i < 5; i++) {
        inserted.add(
          await Users.insert(
            UserInsert(
              email: 'offset$i@example.com',
              passwordHash: 'h',
              displayName: 'Offset $i',
              balance: Decimal.zero,
            ),
          ),
        );
      }

      final query = Users.all().orderBy((u) => u.id.asc());

      final first = await query.paginate(page: 1, pageSize: 2);
      expect(first.items.map((u) => u.id), inserted.take(2).map((u) => u.id));
      expect(first.page, 1);
      expect(first.pageSize, 2);
      expect(first.total, 5);
      expect(first.totalPages, 3);
      expect(first.hasNext, isTrue);
      expect(first.hasPrevious, isFalse);

      final second = await query.paginate(page: 2, pageSize: 2);
      expect(
        second.items.map((u) => u.id),
        inserted.skip(2).take(2).map((u) => u.id),
      );
      expect(second.hasNext, isTrue);
      expect(second.hasPrevious, isTrue);

      final third = await query.paginate(page: 3, pageSize: 2);
      expect(third.items.map((u) => u.id), [inserted.last.id]);
      expect(third.hasNext, isFalse);
      expect(third.hasPrevious, isTrue);

      final beyond = await query.paginate(page: 4, pageSize: 2);
      expect(beyond.items, isEmpty);
      expect(beyond.total, 5);
      expect(beyond.totalPages, 3);
      expect(beyond.hasNext, isFalse);

      final filtered = await Users.where(
        (u) => u.displayName.eq('Offset 0'),
      ).paginate(page: 1, pageSize: 10);
      expect(filtered.total, 1);
      expect(filtered.items.single.id, inserted.first.id);

      final empty = await Users.where(
        (u) => u.email.eq('missing@example.com'),
      ).paginate(page: 1, pageSize: 2);
      expect(empty.items, isEmpty);
      expect(empty.total, 0);
      expect(empty.totalPages, 0);

      query.limit(1).offset(1);
      await query.paginate(page: 2, pageSize: 2);
      final sql = query.toSql(session: db);
      expect(sql, contains('LIMIT 1'));
      expect(sql, contains('OFFSET 1'));

      await expectLater(query.paginate(page: 0), throwsArgumentError);
      await expectLater(query.paginate(pageSize: 0), throwsArgumentError);
    });
  });
}
