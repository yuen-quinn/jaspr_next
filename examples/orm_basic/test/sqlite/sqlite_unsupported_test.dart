import 'dart:io';

import 'package:jaspr_next_orm/jaspr_next_orm.dart';
import 'package:orm_basic/models/document.dart';
import 'package:orm_basic/models/feature_record.dart';
import 'package:orm_basic/models/post.dart';
import 'package:orm_basic/models/sqlite_record.dart';
import 'package:orm_basic/models/user.dart';
import 'package:test/test.dart';

final class _OtherSchemaTable implements TableMetadata {
  _OtherSchemaTable() {
    _id = ColumnRef<int>(
      name: 'id',
      sqlType: SqlType.bigint,
      tableName: 'schema_records',
      schema: 'other',
      primaryKey: true,
      idStrategy: IdStrategy.snowflake,
    );
  }

  late final ColumnRef<int> _id;

  @override
  String get name => 'schema_records';

  @override
  String? get schema => 'other';

  @override
  String get qualifiedName => 'other.schema_records';

  @override
  List<ColumnRef<dynamic>> get columns => [_id];

  @override
  List<ColumnRef<dynamic>> get primaryKey => [_id];

  @override
  ColumnRef<dynamic>? get versionColumn => null;

  @override
  ColumnRef<dynamic>? get createdAtColumn => null;

  @override
  ColumnRef<dynamic>? get updatedAtColumn => null;

  @override
  ColumnRef<dynamic>? get deletedAtColumn => null;

  @override
  bool get hasSoftDelete => false;

  @override
  List<IndexSpec> get indexes => const [];
}

void main() {
  Orm buildOrm(List<TableMetadata> tables) => Orm(
    OrmConfig(
      database: SqliteDatabase.memory(),
      tables: tables,
      snowflake: const SnowflakeConfig(nodeId: 5),
      debug: true,
    ),
  );

  test(
    'postgres-only vector models are rejected when opening SQLite',
    () async {
      final orm = buildOrm([Documents]);
      await expectLater(orm.open(), throwsA(isA<OrmUnsupportedFeature>()));
      await orm.close();
    },
  );

  test('range columns are rejected when opening SQLite', () async {
    final orm = buildOrm([FeatureRecords]);
    await expectLater(orm.open(), throwsA(isA<OrmUnsupportedFeature>()));
    await orm.close();
  });

  test('non-public schemas are rejected when opening SQLite', () async {
    final orm = buildOrm([_OtherSchemaTable()]);
    await expectLater(orm.open(), throwsA(isA<OrmUnsupportedFeature>()));
    await orm.close();
  });

  test('FOR UPDATE is rejected', () async {
    final orm = buildOrm([Users]);
    await orm.open();
    await orm.sync();
    try {
      await expectLater(
        orm.run((db) => Users.where((u) => u.id.eq(1)).forUpdate().toList()),
        throwsA(isA<OrmUnsupportedFeature>()),
      );
    } finally {
      await orm.close();
    }
  });

  test('EXPLAIN ANALYZE is rejected', () async {
    final orm = buildOrm([Users]);
    await orm.open();
    await orm.sync();
    try {
      await expectLater(
        orm.run((db) => Users.where((u) => u.id.eq(1)).explain(analyze: true)),
        throwsA(isA<OrmUnsupportedFeature>()),
      );
    } finally {
      await orm.close();
    }
  });

  test('vector search options are rejected', () async {
    final orm = buildOrm([Users]);
    await orm.open();
    await orm.sync();
    try {
      await expectLater(
        orm.transaction((tx) async {
          await tx.setVectorSearchOptions(efSearch: 10);
        }),
        throwsA(isA<OrmUnsupportedFeature>()),
      );
    } finally {
      await orm.close();
    }
  });

  test('adding a UNIQUE column is rejected', () async {
    final orm = buildOrm([Users]);
    expect(
      () => orm.dialect.addColumnSql(
        'users',
        const ColumnSchema(
          name: 'nickname',
          sqlType: 'text',
          nullable: true,
          unique: true,
        ),
      ),
      throwsA(isA<OrmUnsupportedFeature>()),
    );
  });

  test('production Snowflake check only applies to Snowflake ids', () async {
    final autoIncrement = Orm(
      OrmConfig(
        database: SqliteDatabase.memory(),
        tables: [SqliteRecords],
        debug: false,
      ),
    );
    await autoIncrement.open();
    await autoIncrement.close();

    final nodeConfigured =
        Platform.environment['NJ_ORM_NODE_ID']?.trim().isNotEmpty ?? false;
    if (!nodeConfigured) {
      final snowflake = Orm(
        OrmConfig(
          database: SqliteDatabase.memory(),
          tables: [Users],
          debug: false,
        ),
      );
      await expectLater(snowflake.open(), throwsA(isA<StateError>()));
      await snowflake.close();
    }
  });

  test('queries still work after rejected features', () async {
    final orm = buildOrm([Users, Posts]);
    await orm.open();
    await orm.sync();
    try {
      final user = await orm.run(
        (db) => Users.insert(
          UserInsert(
            email: 'ok@example.com',
            passwordHash: 'h',
            displayName: 'OK',
            balance: Decimal.zero,
          ),
        ),
      );
      expect(await orm.run((db) => Users.findByPk(user.id)), isNotNull);
    } finally {
      await orm.close();
    }
  });
}
