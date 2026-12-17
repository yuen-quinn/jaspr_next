import 'dart:io';

import 'package:next_jaspr_orm/next_jaspr_orm.dart';
import 'package:orm_basic/models/feature_record.dart';
import 'package:orm_basic/models/order_item.dart';
import 'package:orm_basic/models/role_record.dart';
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
        tables: [OrderItems, FeatureRecords, RoleRecords],
        snowflake: const SnowflakeConfig(nodeId: 5),
        debug: true,
      ),
    );
    await orm.open();
    await orm.driver.execute('DROP TABLE IF EXISTS "public"."role_records"');
    await orm.driver.execute('DROP TABLE IF EXISTS "public"."feature_records"');
    await orm.driver.execute('DROP TABLE IF EXISTS "public"."order_items"');
    await orm.sync();
  });

  tearDown(() async {
    await orm.driver.execute('TRUNCATE TABLE "public"."order_items"');
    await orm.driver.execute('TRUNCATE TABLE "public"."feature_records"');
    await orm.driver.execute('TRUNCATE TABLE "public"."role_records"');
  });

  tearDownAll(() async {
    await orm.close();
  });

  test('composite primary keys find by named record', () {
    return orm.run((db) async {
      await OrderItems.insert(
        const OrderItemInsert(orderId: 7, lineNo: 1, sku: 'SKU-1', quantity: 2),
      );
      await OrderItems.insert(
        const OrderItemInsert(orderId: 7, lineNo: 2, sku: 'SKU-2', quantity: 1),
      );

      final found = await OrderItems.findByPk((orderId: 7, lineNo: 1));
      expect(found?.sku, 'SKU-1');
      expect(await OrderItems.findByPk((orderId: 7, lineNo: 3)), isNull);

      await expectLater(
        OrderItems.insert(
          const OrderItemInsert(orderId: 7, lineNo: 1, sku: 'DUP', quantity: 1),
        ),
        throwsA(isA<OrmUniqueViolation>()),
      );

      final updated = await OrderItems.where(
        (item) => item.orderId.eq(7) & item.lineNo.eq(1),
      ).update(OrderItemPatch(quantity: Optional.set(5)));
      expect(updated, 1);
      expect((await OrderItems.findByPk((orderId: 7, lineNo: 1)))?.quantity, 5);
    });
  });

  test('arrays, inet and ranges round-trip', () {
    return orm.run((db) async {
      final start = DateTime.utc(2026, 1, 1);
      final end = DateTime.utc(2026, 1, 2);
      final record = await FeatureRecords.insert(
        FeatureRecordInsert(
          tags: const ['alpha', 'beta'],
          scores: const [1, 2, 3],
          ip: '192.168.1.10',
          span: IntRange(1, 10, Bounds(Bound.inclusive, Bound.exclusive)),
          window: DateTimeRange(
            start,
            end,
            Bounds(Bound.inclusive, Bound.exclusive),
          ),
        ),
      );

      expect(record.id, greaterThan(0));
      expect(record.tags, ['alpha', 'beta']);
      expect(record.scores, [1, 2, 3]);
      expect(record.ip, '192.168.1.10');
      expect(record.span.lower, 1);
      expect(record.span.upper, 10);
      expect(record.span.bounds.lower, Bound.inclusive);
      expect(record.window.lower, start);
      expect(record.window.upper, end);

      final found = await FeatureRecords.findByPk(record.id);
      expect(found?.tags, ['alpha', 'beta']);
      expect(found?.scores, [1, 2, 3]);
      expect(found?.ip, '192.168.1.10');
      expect(found?.span.lower, 1);
      expect(found?.window.upper, end);

      final byIp = await FeatureRecords.where(
        (f) => f.ip.eq('192.168.1.10'),
      ).firstOrNull();
      expect(byIp?.id, record.id);

      final json = record.toJson();
      expect(json['tags'], ['alpha', 'beta']);
    });
  });

  test('enums store their name and decode back', () {
    return orm.run((db) async {
      final admin = await RoleRecords.insert(
        const RoleRecordInsert(name: 'Admin', role: Role.admin),
      );
      await RoleRecords.insert(
        const RoleRecordInsert(name: 'Guest', role: Role.guest),
      );

      expect(admin.role, Role.admin);
      expect(admin.toJson()['role'], 'admin');
      expect(admin.toJson()['name'], 'Admin');

      final found = await RoleRecords.where(
        (r) => r.role.eq(Role.admin),
      ).firstOrNull();
      expect(found?.id, admin.id);

      final guest = await RoleRecords.where(
        (r) => r.role.eq(Role.guest),
      ).firstOrNull();
      expect(guest?.name, 'Guest');
    });
  });
}
