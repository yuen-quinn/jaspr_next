import 'dart:io';

import 'package:jaspr_next_orm/jaspr_next_orm.dart';
import 'package:orm_basic/models/status_record.dart';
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
        tables: [StatusRecords],
        snowflake: const SnowflakeConfig(nodeId: 6),
        debug: true,
      ),
    );
    await orm.open();
    await orm.driver.execute(
      'DROP TABLE IF EXISTS "public"."status_records" CASCADE',
    );
    await orm.driver.execute(
      'DROP TYPE IF EXISTS "public"."task_status" CASCADE',
    );
    await orm.sync();
  });

  tearDown(() async {
    await orm.driver.execute('TRUNCATE TABLE "public"."status_records"');
  });

  tearDownAll(() async {
    await orm.close();
  });

  test('sync creates a native PostgreSQL enum type', () async {
    final type = await orm.driver.query(
      'SELECT t.typtype::text AS typtype FROM pg_type t '
      'JOIN pg_namespace n ON n.oid = t.typnamespace '
      "WHERE n.nspname = 'public' AND t.typname = 'task_status'",
    );
    expect(type.single['typtype'], 'e');

    final labels = await orm.driver.query(
      'SELECT e.enumlabel FROM pg_enum e '
      'JOIN pg_type t ON t.oid = e.enumtypid '
      'JOIN pg_namespace n ON n.oid = t.typnamespace '
      "WHERE n.nspname = 'public' AND t.typname = 'task_status' "
      'ORDER BY e.enumsortorder',
    );
    expect(labels.map((row) => row['enumlabel']), [
      'pending',
      'active',
      'done',
    ]);

    final column = await orm.driver.query(
      'SELECT udt_name FROM information_schema.columns '
      "WHERE table_schema = 'public' AND table_name = 'status_records' "
      "AND column_name = 'status'",
    );
    expect(column.single['udt_name'], 'task_status');
  });

  test('native enum round-trips through insert, query and patch', () {
    return orm.run((db) async {
      final created = await StatusRecords.insert(
        const StatusRecordInsert(title: 'First', status: TaskStatus.active),
      );
      expect(created.status, TaskStatus.active);
      expect(created.previous, isNull);
      expect(created.toJson()['status'], 'active');
      expect(created.toJson().containsKey('previous'), isFalse);

      await StatusRecords.insert(
        const StatusRecordInsert(
          title: 'Second',
          status: TaskStatus.done,
          previous: TaskStatus.pending,
        ),
      );
      await StatusRecords.insert(
        const StatusRecordInsert(title: 'Third', status: TaskStatus.pending),
      );

      final found = await StatusRecords.findByPk(created.id);
      expect(found?.status, TaskStatus.active);

      final byStatus = await StatusRecords.where(
        (s) => s.status.eq(TaskStatus.active),
      ).firstOrNull();
      expect(byStatus?.id, created.id);

      final pendingOrDone = await StatusRecords.where(
        (s) => s.status.inList([TaskStatus.pending, TaskStatus.done]),
      ).toList();
      expect(pendingOrDone.map((s) => s.title), ['Second', 'Third']);

      final statuses = await StatusRecords.select((s) => s.status).toList();
      expect(statuses, [
        TaskStatus.active,
        TaskStatus.done,
        TaskStatus.pending,
      ]);

      final ordered = await StatusRecords.all()
          .orderBy((s) => s.status.asc())
          .toList();
      expect(ordered.map((s) => s.status), [
        TaskStatus.pending,
        TaskStatus.active,
        TaskStatus.done,
      ]);

      final updated = await StatusRecords.where((s) => s.id.eq(created.id))
          .update(
            const StatusRecordPatch(
              status: Optional.set(TaskStatus.done),
              previous: Optional.set(TaskStatus.active),
            ),
          );
      expect(updated, 1);
      final patched = await StatusRecords.findByPk(created.id);
      expect(patched?.status, TaskStatus.done);
      expect(patched?.previous, TaskStatus.active);

      await StatusRecords.where(
        (s) => s.id.eq(created.id),
      ).update(const StatusRecordPatch(previous: Optional.nullValue()));
      expect((await StatusRecords.findByPk(created.id))?.previous, isNull);
    });
  });

  test(
    'schema snapshot and generated migrations preserve enum metadata',
    () async {
      final schema = TableSchema.fromMetadata(StatusRecords);
      final roundTripped = TableSchema.fromJson(schema.toJson());
      expect(roundTripped.enumTypes, schema.enumTypes);
      final status = roundTripped.columns.firstWhere((c) => c.name == 'status');
      expect(status.sqlType, '"public"."task_status"');
      expect(status.enumType?.values, ['pending', 'active', 'done']);

      final temp = await Directory.systemTemp.createTemp('nj_orm_enum_');
      addTearDown(() => temp.delete(recursive: true));
      final path = await orm.generateMigrations(
        outDir: '${temp.path}/migrations',
        snapshotFile: '${temp.path}/schema.json',
      );
      expect(path, isNotNull);
      final source = await File(path!).readAsString();
      expect(source, contains('ctx.createTable('));
      expect(source, contains('NativeEnumType.fromJson('));
      expect(source, contains('enumTypes:'));
    },
  );

  test(
    'migration DSL creates and drops the enum type with the table',
    () async {
      await orm.driver.execute(
        'DROP TABLE IF EXISTS "public"."status_records" CASCADE',
      );
      await orm.driver.execute(
        'DROP TYPE IF EXISTS "public"."task_status" CASCADE',
      );
      final schema = TableSchema.fromMetadata(StatusRecords);
      final ctx = MigrationContext.internalWithOptions(
        orm.driver,
        allowDestructive: true,
      );
      await ctx.createTable(schema);

      final inserted = await orm.run(
        (db) => StatusRecords.insert(
          const StatusRecordInsert(
            title: 'Migrated',
            status: TaskStatus.pending,
          ),
        ),
      );
      expect(inserted.status, TaskStatus.pending);

      await ctx.dropTable(
        'status_records',
        schema: 'public',
        enumTypes: schema.enumTypes,
      );
      final remaining = await orm.driver.query(
        'SELECT 1 FROM pg_type t JOIN pg_namespace n ON n.oid = t.typnamespace '
        "WHERE n.nspname = 'public' AND t.typname = 'task_status'",
      );
      expect(remaining, isEmpty);

      await orm.sync();
    },
  );
}
