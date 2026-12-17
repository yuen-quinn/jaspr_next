import 'dart:convert';
import 'dart:io';

import 'package:next_jaspr_orm/next_jaspr_orm.dart';
import 'package:orm_basic/models/order_item.dart';
import 'package:test/test.dart';

final class _CreateOrderItems extends Migration {
  const _CreateOrderItems() : super(1, name: 'create_order_items');

  @override
  Future<void> up(MigrationContext ctx) =>
      ctx.createTable(TableSchema.fromMetadata(OrderItems));

  @override
  Future<void> down(MigrationContext ctx) =>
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

void main() {
  final url =
      Platform.environment['TEST_DATABASE_URL'] ??
      'postgresql://postgres@127.0.0.1:55432/nj_orm_test?sslmode=disable';

  Orm buildOrm(List<Migration> migrations) => Orm(
    OrmConfig(
      database: PostgresDatabase(url),
      tables: [OrderItems],
      migrations: migrations,
      debug: true,
    ),
  );

  setUp(() async {
    final cleanup = buildOrm(const []);
    await cleanup.open();
    await cleanup.resetDatabase();
    await cleanup.close();
  });

  test(
    'migrate applies pending migrations, tracks history and dry-run',
    () async {
      final orm = buildOrm(const [_CreateOrderItems(), _AddNote()]);
      await orm.open();
      try {
        final dryRun = await orm.migrate(dryRun: true);
        expect(dryRun.map((m) => m.version), [1, 2]);
        expect(await orm.migrationStatus(), isA<Object>());

        final applied = await orm.migrate();
        expect(applied.map((m) => m.version), [1, 2]);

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

        final columns = await orm.driver.query(
          'SELECT column_name FROM information_schema.columns '
          "WHERE table_name = 'order_items'",
        );
        expect(columns.map((row) => row['column_name']), contains('note'));
      } finally {
        await orm.close();
      }
    },
  );

  test('migrate rejects a database with versions missing from code', () async {
    final full = buildOrm(const [_CreateOrderItems(), _AddNote()]);
    await full.open();
    await full.migrate();
    await full.close();

    final partial = buildOrm(const [_CreateOrderItems()]);
    await partial.open();
    try {
      await expectLater(partial.migrate(), throwsA(isA<StateError>()));
    } finally {
      await partial.close();
    }
  });

  test(
    'generateMigrations creates baseline and column diff migration',
    () async {
      final temp = await Directory.systemTemp.createTemp('nj_orm_mig_');
      addTearDown(() => temp.delete(recursive: true));
      final outDir = '${temp.path}/migrations';
      final snapshot = '${temp.path}/schema.json';
      final orm = buildOrm(const []);

      final baseline = await orm.generateMigrations(
        outDir: outDir,
        snapshotFile: snapshot,
      );
      expect(baseline, isNotNull);
      expect(File(snapshot).existsSync(), isTrue);
      final baselineSource = await File(baseline!).readAsString();
      expect(baselineSource, contains('extends Migration'));
      expect(baselineSource, contains('ctx.createTable'));
      expect(File('${temp.path}/migrations.g.dart').existsSync(), isTrue);

      expect(
        await orm.generateMigrations(outDir: outDir, snapshotFile: snapshot),
        isNull,
      );

      final snapshotJson =
          jsonDecode(await File(snapshot).readAsString())
              as Map<String, dynamic>;
      final tables = snapshotJson['tables'] as Map<String, dynamic>;
      final table = tables['public.order_items'] as Map<String, dynamic>;
      final columns = table['columns'] as List<dynamic>;
      columns.removeWhere((c) => (c as Map)['name'] == 'quantity');
      await File(snapshot).writeAsString(jsonEncode(snapshotJson));

      final diff = await orm.generateMigrations(
        outDir: outDir,
        snapshotFile: snapshot,
      );
      expect(diff, isNotNull);
      final diffSource = await File(diff!).readAsString();
      expect(diffSource, contains('ctx.addColumn'));
      expect(diffSource, contains('quantity'));
    },
  );

  test('migrate rejects a changed migration checksum', () async {
    final original = buildOrm(const [_CreateOrderItems(), _AddNote()]);
    await original.open();
    await original.migrate();
    await original.close();

    final changed = buildOrm(const [_ChangedOrderItems(), _AddNote()]);
    await changed.open();
    try {
      await expectLater(changed.migrate(), throwsA(isA<StateError>()));
    } finally {
      await changed.close();
    }
  });

  test('rollback reverts migrations and requires destructive opt-in', () async {
    final orm = buildOrm(const [_CreateOrderItems(), _AddNote()]);
    await orm.open();
    try {
      await orm.migrate();
      await expectLater(orm.rollback(steps: 1), throwsA(isA<StateError>()));
      expect((await orm.migrationStatus()).applied, [1, 2]);

      final reverted = await orm.rollback(steps: 1, allowDestructive: true);
      expect(reverted.map((m) => m.version), [2]);
      expect((await orm.migrationStatus()).applied, [1]);
      final columns = await orm.driver.query(
        'SELECT column_name FROM information_schema.columns '
        "WHERE table_name = 'order_items'",
      );
      expect(columns.map((row) => row['column_name']), isNot(contains('note')));
    } finally {
      await orm.close();
    }
  });

  test('data migrations can use the typed query DSL', () async {
    final setup = buildOrm(const [_CreateOrderItems()]);
    await setup.open();
    await setup.migrate();
    await setup.run(
      (db) => OrderItems.insert(
        const OrderItemInsert(orderId: 1, lineNo: 1, sku: 'OLD', quantity: 2),
      ),
    );
    await setup.close();

    final upgraded = buildOrm(const [_CreateOrderItems(), _RenameSku()]);
    await upgraded.open();
    try {
      final applied = await upgraded.migrate();
      expect(applied.map((m) => m.version), [3]);
      final item = await upgraded.run(
        (db) => OrderItems.findByPk((orderId: 1, lineNo: 1)),
      );
      expect(item?.sku, 'MIGRATED');
    } finally {
      await upgraded.close();
    }
  });
}

final class _ChangedOrderItems extends Migration {
  const _ChangedOrderItems() : super(1, name: 'create_order_items');

  @override
  Future<void> up(MigrationContext ctx) =>
      ctx.createTable(TableSchema.fromMetadata(OrderItems));

  @override
  Future<void> down(MigrationContext ctx) =>
      ctx.dropTable('order_items', schema: 'public');
}

final class _RenameSku extends Migration {
  const _RenameSku() : super(3, name: 'rename_sku');

  @override
  Future<void> up(MigrationContext ctx) => ctx
      .query(OrderItems)
      .where((item) => item.orderId.eq(1))
      .update(const OrderItemPatch(sku: Optional.set('MIGRATED')));

  @override
  Future<void> down(MigrationContext ctx) => ctx
      .query(OrderItems)
      .where((item) => item.orderId.eq(1))
      .update(const OrderItemPatch(sku: Optional.set('OLD')));
}
