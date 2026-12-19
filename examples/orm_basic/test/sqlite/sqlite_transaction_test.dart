import 'dart:async';
import 'dart:io';

import 'package:jaspr_next_orm/jaspr_next_orm.dart';
import 'package:orm_basic/models/user.dart';
import 'package:test/test.dart';

final class _CreateUsers extends Migration {
  const _CreateUsers() : super(1, name: 'create_users');

  @override
  Future<void> up(MigrationContext ctx) =>
      ctx.createTable(TableSchema.fromMetadata(Users));

  @override
  Future<void> down(MigrationContext ctx) async =>
      ctx.dropTable('users', schema: 'public');
}

void main() {
  Orm buildOrm({SqliteDatabase? database}) => Orm(
    OrmConfig(
      database: database ?? SqliteDatabase.memory(),
      tables: [Users],
      snowflake: const SnowflakeConfig(nodeId: 5),
      debug: true,
    ),
  );

  Future<User> insertUser(Orm orm, String email) => orm.run(
    (db) => Users.insert(
      UserInsert(
        email: email,
        passwordHash: 'hash',
        displayName: email.split('@').first,
        balance: Decimal.zero,
      ),
    ),
  );

  test('transaction rollback discards writes', () async {
    final orm = buildOrm();
    await orm.open();
    await orm.sync();
    try {
      await expectLater(
        orm.transaction((tx) async {
          await tx.insert(
            Users,
            UserInsert(
              email: 'rollback@example.com',
              passwordHash: 'h',
              displayName: 'Rollback',
              balance: Decimal.zero,
            ),
          );
          throw StateError('rollback');
        }),
        throwsA(isA<StateError>()),
      );
      expect(await orm.run((db) => Users.count()), 0);
    } finally {
      await orm.close();
    }
  });

  test('queries from other zones wait for the active transaction', () async {
    final orm = buildOrm();
    await orm.open();
    await orm.sync();
    try {
      final inserted = Completer<void>();
      final release = Completer<void>();
      final transaction = orm.run((db) async {
        await db.transaction((tx) async {
          await tx.insert(
            Users,
            UserInsert(
              email: 'pending@example.com',
              passwordHash: 'h',
              displayName: 'Pending',
              balance: Decimal.zero,
            ),
          );
          inserted.complete();
          await release.future;
        });
      });

      await inserted.future;
      var completed = false;
      final count = orm.run((db) => Users.count());
      unawaited(count.then((_) => completed = true));

      await Future<void>.delayed(const Duration(milliseconds: 50));
      expect(
        completed,
        isFalse,
        reason: 'queries must not join or observe an uncommitted transaction',
      );

      release.complete();
      await transaction;
      expect(await count, 1);
    } finally {
      await orm.close();
    }
  });

  test('concurrent transactions are serialized', () async {
    final orm = buildOrm();
    await orm.open();
    await orm.sync();
    try {
      final firstStarted = Completer<void>();
      final releaseFirst = Completer<void>();
      final first = orm.transaction((tx) async {
        await tx.insert(
          Users,
          UserInsert(
            email: 'first@example.com',
            passwordHash: 'h',
            displayName: 'First',
            balance: Decimal.zero,
          ),
        );
        firstStarted.complete();
        await releaseFirst.future;
      });

      await firstStarted.future;
      final second = orm.transaction((tx) async {
        await tx.insert(
          Users,
          UserInsert(
            email: 'second@example.com',
            passwordHash: 'h',
            displayName: 'Second',
            balance: Decimal.zero,
          ),
        );
      });

      var secondCompleted = false;
      unawaited(second.then((_) => secondCompleted = true));
      await Future<void>.delayed(const Duration(milliseconds: 50));
      expect(secondCompleted, isFalse);

      releaseFirst.complete();
      await first;
      await second;
      expect(await orm.run((db) => Users.count()), 2);
    } finally {
      await orm.close();
    }
  });

  test('migration lock serializes two connections on the same file', () async {
    final directory = await Directory.systemTemp.createTemp('nj_sqlite_lock_');
    addTearDown(() => directory.delete(recursive: true));
    final path = '${directory.path}/app.db';

    final first = Orm(
      OrmConfig(
        database: SqliteDatabase(path),
        tables: [Users],
        migrations: const [_CreateUsers()],
        snowflake: const SnowflakeConfig(nodeId: 5),
        debug: true,
      ),
    );
    final second = Orm(
      OrmConfig(
        database: SqliteDatabase(path),
        tables: [Users],
        migrations: const [_CreateUsers()],
        snowflake: const SnowflakeConfig(nodeId: 6),
        debug: true,
      ),
    );
    await first.open();
    await second.open();
    try {
      await Future.wait([first.migrate(), second.migrate()]);
      final status = await first.migrationStatus();
      expect(status.applied, [1]);
      expect(status.pending, isEmpty);

      final user = await insertUser(first, 'file@example.com');
      expect(await second.run((db) => Users.findByPk(user.id)), isNotNull);
    } finally {
      await first.close();
      await second.close();
    }
  });
}
