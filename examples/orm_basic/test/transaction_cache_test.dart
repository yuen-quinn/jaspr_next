import 'dart:io';

import 'package:next_jaspr_orm/next_jaspr.dart';
import 'package:next_jaspr_orm/next_jaspr_orm.dart';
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
        snowflake: const SnowflakeConfig(nodeId: 7),
        debug: true,
        cacheTags: {
          Users: const {'users'},
        },
      ),
    );
    await orm.open();
    await orm.driver.execute('DROP TABLE IF EXISTS "public"."users"');
    await orm.sync();
  });

  setUp(() async {
    resetCacheStore();
    await orm.driver.execute('TRUNCATE TABLE "public"."users"');
  });

  tearDownAll(() async {
    await orm.close();
  });

  Future<User> insertUser(String email, {OrmSession? session}) => Users.insert(
    UserInsert(
      email: email,
      passwordHash: 'hash',
      displayName: email.split('@').first,
      balance: Decimal.zero,
    ),
    session: session,
  );

  test('transaction commit invalidates cache tags only after commit', () async {
    var computes = 0;
    await orm.run((db) async {
      Future<int> count() => cached('users:count', () async {
        computes++;
        return Users.count();
      }, tags: {'users'});

      expect(await count(), 0);
      expect(computes, 1);

      await db.transaction((tx) async {
        await insertUser('a@example.com', session: tx);
        // Inside the transaction the cache entry is still valid.
        expect(await count(), 0);
        expect(computes, 1);
      });

      expect(await count(), 1);
      expect(computes, 2);
    });
  });

  test('transaction rollback keeps cache tags intact', () async {
    var computes = 0;
    await orm.run((db) async {
      Future<int> count() => cached('users:count', () async {
        computes++;
        return Users.count();
      }, tags: {'users'});

      expect(await count(), 0);
      await expectLater(
        db.transaction((tx) async {
          await insertUser('rollback@example.com', session: tx);
          throw StateError('boom');
        }),
        throwsA(isA<StateError>()),
      );
      expect(await count(), 0);
      expect(computes, 1);
      expect(await Users.count(), 0);
    });
  });

  test('cachedFor is rejected inside a transaction', () async {
    await orm.run((db) async {
      await expectLater(
        db.transaction((tx) async {
          await tx.cachedFor('x', () async => 1);
        }),
        throwsA(isA<StateError>()),
      );
      expect(await db.cachedFor('outside', () async => 42), 42);
    });
  });

  test('nested transactions roll back to a savepoint', () async {
    await orm.run((db) async {
      await db.transaction((tx) async {
        await insertUser('outer@example.com', session: tx);
        await expectLater(
          tx.transaction((inner) async {
            await insertUser('inner@example.com', session: inner);
            throw StateError('rollback inner');
          }),
          throwsA(isA<StateError>()),
        );
      });
      expect(await Users.count(), 1);
      expect(
        await Users.where((u) => u.email.eq('inner@example.com')).firstOrNull(),
        isNull,
      );
      expect(
        await Users.where((u) => u.email.eq('outer@example.com')).firstOrNull(),
        isNotNull,
      );
    });
  });

  test('read-only transaction rejects writes before touching the database', () async {
    await orm.run((db) async {
      await expectLater(
        db.transaction(
          (tx) => insertUser('readonly@example.com', session: tx),
          readOnly: true,
        ),
        throwsA(isA<OrmReadOnlyError>()),
      );
      expect(await Users.count(), 0);
    });
  });

  test('hardDeleteRows removes a previously soft-deleted row', () async {
    await orm.run((db) async {
      final user = await insertUser('gone@example.com');
      await Users.where((u) => u.id.eq(user.id)).delete();
      expect(await Users.findByPk(user.id), isNull);
      expect(
        await Users.where((u) => u.id.eq(user.id)).withDeleted().firstOrNull(),
        isNotNull,
      );
      final removed = await Users.where((u) => u.id.eq(user.id))
          .hardDeleteRows()
          .delete();
      expect(removed, 1);
      expect(
        await Users.where((u) => u.id.eq(user.id)).withDeleted().firstOrNull(),
        isNull,
      );
    });
  });

  test('hidden parameters are redacted in diagnostics', () async {
    await orm.run((db) async {
      final query = Users.where(
        (u) => u.passwordHash.eq('top-secret') & u.email.eq('a@b.com'),
      );
      final preview = query.toSqlWithParams(session: db);
      expect(preview.sql, contains(r'$1'));
      expect(preview.parameters, ['***', 'a@b.com']);
      expect(query.toSql(session: db), isNot(contains('top-secret')));
    });
  });

  test('text helpers, between and not compile and filter rows', () async {
    await orm.run((db) async {
      final user = await insertUser('alice@example.com');
      await insertUser('bob@example.com');
      expect(
        await Users.where((u) => u.email.startsWith('alice')).firstOrNull(),
        isNotNull,
      );
      expect(
        await Users.where((u) => u.email.endsWith('example.com')).count(),
        2,
      );
      expect(
        await Users.where((u) => u.email.contains('alice@')).count(),
        1,
      );
      expect(
        await Users.where((u) => u.email.between('a', 'b')).count(),
        1,
      );
      expect(
        await Users.where((u) => u.email.notBetween('a', 'b')).count(),
        1,
      );
      expect(
        await Users.where((u) => ~(u.id.eq(user.id))).count(),
        1,
      );
    });
  });

  test('explain returns a query plan', () async {
    await orm.run((db) async {
      await insertUser('plan@example.com');
      final plan = await Users.where((u) => u.email.eq('plan@example.com')).explain(
        session: db,
      );
      expect(plan, isNotEmpty);
      expect(plan.toUpperCase(), contains('SCAN'));
    });
  });
}
