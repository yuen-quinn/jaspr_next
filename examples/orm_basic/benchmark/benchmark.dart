import 'dart:io';

import 'package:jaspr_next_orm/jaspr_next_orm.dart';
import 'package:orm_basic/models/user.dart';
import 'package:postgres/postgres.dart' as pg;

double _p50(List<int> values) {
  final sorted = [...values]..sort();
  return sorted[(sorted.length * 0.5).floor()].toDouble();
}

double _p95(List<int> values) {
  final sorted = [...values]..sort();
  return sorted[(sorted.length * 0.95).floor()].toDouble();
}

Future<void> main() async {
  final url =
      Platform.environment['TEST_DATABASE_URL'] ??
      'postgresql://postgres@127.0.0.1:55432/nj_orm_test?sslmode=disable';
  final orm = Orm(
    OrmConfig(
      database: PostgresDatabase(url),
      tables: [Users],
      snowflake: const SnowflakeConfig(nodeId: 11),
      debug: true,
    ),
  );
  await orm.open();
  final raw = pg.Pool.withUrl(url);
  await raw.execute('DROP TABLE IF EXISTS "public"."users" CASCADE');
  await orm.sync();

  final seed = await orm.run(
    (db) => Users.insert(
      UserInsert(
        email: 'bench-seed@example.com',
        passwordHash: 'h',
        displayName: 'Seed',
        balance: Decimal.zero,
      ),
    ),
  );
  final seedEmail = seed.email;

  // 1. Query build + SQL compile throughput (no database round-trip).
  {
    const warmup = 2000;
    const iterations = 20000;
    var sink = 0;
    for (var i = 0; i < warmup; i++) {
      sink += Users.where((u) => u.email.ilike('%@example.com') & u.id.gt(10))
          .orderBy((u) => u.createdAt.desc())
          .limit(20)
          .toSql(session: orm.session)
          .length;
    }
    final sw = Stopwatch()..start();
    for (var i = 0; i < iterations; i++) {
      final sql =
          Users.where((u) => u.email.ilike('%@example.com') & u.id.gt(10))
              .orderBy((u) => u.createdAt.desc())
              .limit(20)
              .toSql(session: orm.session);
      sink += sql.length;
    }
    sw.stop();
    final ops = iterations / (sw.elapsedMicroseconds / 1e6);
    print(
      'query_compile | ops/s=${ops.toStringAsFixed(0)} '
      'us/op=${(sw.elapsedMicroseconds / iterations).toStringAsFixed(2)} '
      'sink=$sink',
    );
  }

  Future<void> measureDb(
    String name,
    int warmup,
    int iterations,
    Future<void> Function(int i) fn, {
    bool inOrm = false,
  }) async {
    Future<void> body() async {
      for (var i = 0; i < warmup; i++) {
        await fn(i);
      }
      final samples = <int>[];
      final total = Stopwatch()..start();
      for (var i = 0; i < iterations; i++) {
        final sw = Stopwatch()..start();
        await fn(i);
        sw.stop();
        samples.add(sw.elapsedMicroseconds);
      }
      total.stop();
      final ops = iterations / (total.elapsedMicroseconds / 1e6);
      print(
        '$name | ops/s=${ops.toStringAsFixed(1)} '
        'p50_us=${_p50(samples).toStringAsFixed(1)} '
        'p95_us=${_p95(samples).toStringAsFixed(1)}',
      );
    }

    if (inOrm) {
      await orm.run((_) => body());
    } else {
      await body();
    }
  }

  // 2. Single-row select: ORM vs raw driver.
  await measureDb('select_orm', 50, 400, (i) async {
    await Users.where((u) => u.email.eq(seedEmail)).firstOrNull();
  }, inOrm: true);
  await measureDb('select_raw', 50, 400, (i) async {
    final result = await raw.execute(
      'SELECT "id", "email", "password_hash", "display_name", "balance", '
      '"created_at", "updated_at", "deleted_at", "version" '
      'FROM "public"."users" WHERE "email" = \$1 AND "deleted_at" IS NULL '
      'LIMIT 1',
      parameters: [seedEmail],
    );
    for (final row in result) {
      row.toColumnMap();
    }
  });

  // 3. Single-row insert: ORM vs raw driver.
  var ormInsertSeq = 0;
  await measureDb('insert_orm', 30, 200, (i) async {
    final seq = ormInsertSeq++;
    await Users.insert(
      UserInsert(
        email: 'bench-orm-$seq@example.com',
        passwordHash: 'h',
        displayName: 'Bench',
        balance: Decimal.zero,
      ),
    );
  }, inOrm: true);
  var rawInsertSeq = 0;
  await measureDb('insert_raw', 30, 200, (i) async {
    final seq = rawInsertSeq++;
    final now = DateTime.now().toUtc();
    final inserted = await raw.execute(
      'INSERT INTO "public"."users" '
      '("id", "email", "password_hash", "display_name", "balance", '
      '"created_at", "version") VALUES (\$1, \$2, \$3, \$4, \$5, \$6, \$7) '
      'RETURNING *',
      parameters: [
        5000000000000 + seq,
        'bench-raw-$seq@example.com',
        'h',
        'Bench',
        '0',
        now,
        0,
      ],
    );
    for (final row in inserted) {
      row.toColumnMap();
    }
  });

  // 4. Batch insert 10k rows: ORM vs raw multi-row.
  await raw.execute('TRUNCATE TABLE "public"."users"');
  final ormRows = [
    for (var i = 0; i < 10000; i++)
      UserInsert(
        email: 'batch-orm-$i@example.com',
        passwordHash: 'h',
        displayName: 'Batch',
        balance: Decimal.zero,
      ),
  ];
  {
    final sw = Stopwatch()..start();
    final inserted = await orm.run(
      (db) => Users.insertAll(ormRows, batchSize: 500),
    );
    sw.stop();
    print(
      'batch_insert_orm_10k | rows=${inserted.length} '
      'ms=${sw.elapsedMilliseconds} '
      'rows/s=${(10000 / (sw.elapsedMicroseconds / 1e6)).toStringAsFixed(0)}',
    );
  }
  await raw.execute('TRUNCATE TABLE "public"."users"');
  {
    final sw = Stopwatch()..start();
    final now = DateTime.now().toUtc();
    for (var start = 0; start < 10000; start += 500) {
      final end = start + 500 > 10000 ? 10000 : start + 500;
      final params = <Object?>[];
      final values = <String>[];
      for (var i = start; i < end; i++) {
        final base = params.length;
        values.add(
          '(\$${base + 1},\$${base + 2},\$${base + 3},\$${base + 4},'
          '\$${base + 5},\$${base + 6},\$${base + 7})',
        );
        params.addAll([
          6000000000000 + i,
          'batch-raw-$i@example.com',
          'h',
          'Batch',
          '0',
          now,
          0,
        ]);
      }
      final result = await raw.execute(
        'INSERT INTO "public"."users" '
        '("id", "email", "password_hash", "display_name", "balance", '
        '"created_at", "version") VALUES ${values.join(', ')} RETURNING *',
        parameters: params,
      );
      for (final row in result) {
        row.toColumnMap();
      }
    }
    sw.stop();
    print(
      'batch_insert_raw_10k | rows=10000 ms=${sw.elapsedMilliseconds} '
      'rows/s=${(10000 / (sw.elapsedMicroseconds / 1e6)).toStringAsFixed(0)}',
    );
  }

  await raw.close();
  await orm.close();
}
