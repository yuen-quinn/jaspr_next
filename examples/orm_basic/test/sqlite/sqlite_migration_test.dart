import 'dart:convert';
import 'dart:io';

import 'package:jaspr_next_orm/jaspr_next_orm.dart';
import 'package:orm_basic/models/order_item.dart';
import 'package:test/test.dart';

final class _CreateOrderItems extends Migration {
  const _CreateOrderItems() : super(1, name: 'create_order_items');

  @override
  Future<void> up(MigrationContext ctx) =>
      ctx.createTable(TableSchema.fromMetadata(OrderItems));

  @override
  Future<void> down(MigrationContext ctx) async =>
      ctx.dropTable('order_items', schema: 'public');
}

final class _AddNote extends Migration {
  const _AddNote() : super(2, name: 'add_note');

  @override
  Future<void> up(MigrationContext ctx) => ctx.addColumn(
    'order_items',
    const ColumnSchema(name: 'note', sqlType: 'text', nullable: true),
    schema: 'public',
  );

  @override
  Future<void> down(MigrationContext ctx) =>
      ctx.dropColumn('order_items', 'note', schema: 'public');
}

final class _ChangedCreateOrderItems extends Migration {
  const _ChangedCreateOrderItems() : super(1, name: 'create_order_items_v2');

  @override
  Future<void> up(MigrationContext ctx) =>
      ctx.createTable(TableSchema.fromMetadata(OrderItems));

  @override
  Future<void> down(MigrationContext ctx) async =>
      ctx.dropTable('order_items', schema: 'public');
}

final class _AlterSku extends Migration {
  const _AlterSku() : super(3, name: 'alter_sku');

  @override
  Future<void> up(MigrationContext ctx) => ctx.alterColumn(
    'order_items',
    const ColumnSchema(name: 'sku', sqlType: 'text', nullable: false),
    schema: 'public',
  );

  @override
  Future<void> down(MigrationContext ctx) async {}
}

void main() {
  Orm buildOrm({
    List<Migration> migrations = const [],
    String tablePrefix = '',
  }) => Orm(
    OrmConfig(
      database: SqliteDatabase.memory(),
      tables: [OrderItems],
      migrations: migrations,
      tablePrefix: tablePrefix,
      snowflake: const SnowflakeConfig(nodeId: 3),
      debug: true,
    ),
  );

  Future<Set<String>> columns(Orm orm, String table) async {
    final rows = await orm.driver.query('PRAGMA table_info("$table")');
    return {for (final row in rows) row['name'] as String};
  }

  test(
    'migrate applies migrations, tracks history and supports dry-run',
    () async {
      final orm = buildOrm(migrations: const [_CreateOrderItems(), _AddNote()]);
      await orm.open();
      try {
        final dryRun = await orm.migrate(dryRun: true);
        expect(dryRun.map((migration) => migration.version), [1, 2]);

        final applied = await orm.migrate();
        expect(applied.map((migration) => migration.version), [1, 2]);

        final status = await orm.migrationStatus();
        expect(status.applied, [1, 2]);
        expect(status.pending, isEmpty);
        expect(await orm.migrate(), isEmpty);

        final item = await orm.run(
          (db) => OrderItems.insert(
            const OrderItemInsert(
              orderId: 1,
              lineNo: 1,
              sku: 'SKU',
              quantity: 3,
            ),
          ),
        );
        expect(item.sku, 'SKU');
        expect(await columns(orm, 'order_items'), contains('note'));

        final history = await orm.driver.query(
          'SELECT "version", "checksum" FROM "_nj_orm_migrations"',
        );
        expect(history.map((row) => row['version']), [1, 2]);
      } finally {
        await orm.close();
      }
    },
  );

  test('migrate rejects history versions missing from code', () async {
    // In-memory databases are per-connection, so use a file to share history.
    final directory = await Directory.systemTemp.createTemp('nj_sqlite_mig_');
    addTearDown(() => directory.delete(recursive: true));
    final path = '${directory.path}/history.db';

    Orm fileOrm(List<Migration> migrations) => Orm(
      OrmConfig(
        database: SqliteDatabase(path),
        tables: [OrderItems],
        migrations: migrations,
        snowflake: const SnowflakeConfig(nodeId: 4),
        debug: true,
      ),
    );

    final complete = fileOrm(const [_CreateOrderItems(), _AddNote()]);
    await complete.open();
    await complete.migrate();
    await complete.close();

    final partial = fileOrm(const [_CreateOrderItems()]);
    await partial.open();
    try {
      await expectLater(partial.migrate(), throwsA(isA<StateError>()));
    } finally {
      await partial.close();
    }
  });

  test('migration checksums are verified', () async {
    final directory = await Directory.systemTemp.createTemp('nj_sqlite_sum_');
    addTearDown(() => directory.delete(recursive: true));
    final path = '${directory.path}/checksum.db';

    Orm fileOrm(List<Migration> migrations) => Orm(
      OrmConfig(
        database: SqliteDatabase(path),
        tables: [OrderItems],
        migrations: migrations,
        snowflake: const SnowflakeConfig(nodeId: 4),
        debug: true,
      ),
    );

    final original = fileOrm(const [_CreateOrderItems()]);
    await original.open();
    await original.migrate();
    await original.close();

    final changed = fileOrm(const [_ChangedCreateOrderItems()]);
    await changed.open();
    try {
      await expectLater(changed.migrate(), throwsA(isA<StateError>()));
    } finally {
      await changed.close();
    }
  });

  test('rollback reverts migrations and requires destructive opt-in', () async {
    final orm = buildOrm(migrations: const [_CreateOrderItems(), _AddNote()]);
    await orm.open();
    try {
      await orm.migrate();
      await expectLater(orm.rollback(steps: 1), throwsA(isA<StateError>()));
      expect((await orm.migrationStatus()).applied, [1, 2]);

      final reverted = await orm.rollback(steps: 1, allowDestructive: true);
      expect(reverted.map((migration) => migration.version), [2]);
      expect((await orm.migrationStatus()).applied, [1]);
      expect(await columns(orm, 'order_items'), isNot(contains('note')));
    } finally {
      await orm.close();
    }
  });

  test('alterColumn fails with an actionable error on SQLite', () async {
    final orm = buildOrm(migrations: const [_CreateOrderItems(), _AlterSku()]);
    await orm.open();
    try {
      await expectLater(
        orm.migrate(allowDestructive: true),
        throwsA(isA<OrmUnsupportedFeature>()),
      );
      expect((await orm.migrationStatus()).applied, [1]);
    } finally {
      await orm.close();
    }
  });

  test('resetDatabase drops configured tables and migration history', () async {
    final orm = buildOrm(migrations: const [_CreateOrderItems(), _AddNote()]);
    await orm.open();
    try {
      await orm.migrate();
      await orm.resetDatabase();
      final tables = await orm.driver.query(
        "SELECT name FROM sqlite_master WHERE type = 'table'",
      );
      expect(tables, isEmpty);
      expect((await orm.migrationStatus()).applied, isEmpty);
    } finally {
      await orm.close();
    }
  });

  test('sync adds missing columns to an existing SQLite table', () async {
    final orm = buildOrm();
    await orm.open();
    try {
      await orm.driver.execute(
        'CREATE TABLE "order_items" ('
        '"order_id" INTEGER NOT NULL, '
        '"line_no" INTEGER NOT NULL, '
        '"sku" TEXT NOT NULL, '
        'PRIMARY KEY ("order_id", "line_no"))',
      );
      expect(await columns(orm, 'order_items'), isNot(contains('quantity')));

      await orm.sync();
      expect(await columns(orm, 'order_items'), contains('quantity'));
    } finally {
      await orm.close();
    }
  });

  test(
    'table prefix applies to tables, indexes and migration history',
    () async {
      final orm = buildOrm(
        migrations: const [_CreateOrderItems(), _AddNote()],
        tablePrefix: 'app_',
      );
      await orm.open();
      try {
        await orm.migrate();
        await orm.sync();
        await orm.run(
          (db) => OrderItems.insert(
            const OrderItemInsert(
              orderId: 1,
              lineNo: 1,
              sku: 'SKU',
              quantity: 1,
            ),
          ),
        );

        final tables = await orm.driver.query(
          "SELECT name FROM sqlite_master WHERE type = 'table' ORDER BY name",
        );
        final names = {for (final row in tables) row['name'] as String};
        expect(names, contains('app_order_items'));
        expect(names, contains('app__nj_orm_migrations'));
        expect(names, isNot(contains('order_items')));

        final loaded = await orm.run(
          (db) => OrderItems.findByPk((orderId: 1, lineNo: 1)),
        );
        expect(loaded?.sku, 'SKU');
      } finally {
        await orm.close();
      }
    },
  );

  test('generateMigrations produces dialect-neutral Dart migrations', () async {
    final directory = await Directory.systemTemp.createTemp('nj_sqlite_gen_');
    addTearDown(() => directory.delete(recursive: true));
    final outDir = '${directory.path}/migrations';
    final snapshot = '${directory.path}/schema.json';
    final orm = buildOrm();

    final baseline = await orm.generateMigrations(
      outDir: outDir,
      snapshotFile: snapshot,
    );
    expect(baseline, isNotNull);
    final baselineSource = await File(baseline!).readAsString();
    expect(baselineSource, contains('extends Migration'));
    expect(baselineSource, contains('ctx.createTable'));

    expect(
      await orm.generateMigrations(outDir: outDir, snapshotFile: snapshot),
      isNull,
    );

    final snapshotJson =
        jsonDecode(await File(snapshot).readAsString()) as Map<String, dynamic>;
    final tables = snapshotJson['tables'] as Map<String, dynamic>;
    final table = tables['public.order_items'] as Map<String, dynamic>;
    final tableColumns = table['columns'] as List<dynamic>;
    tableColumns.removeWhere((column) => (column as Map)['name'] == 'quantity');
    await File(snapshot).writeAsString(jsonEncode(snapshotJson));

    final diff = await orm.generateMigrations(
      outDir: outDir,
      snapshotFile: snapshot,
    );
    expect(diff, isNotNull);
    final diffSource = await File(diff!).readAsString();
    expect(diffSource, contains('ctx.addColumn'));
    expect(diffSource, contains('quantity'));
  });
}
