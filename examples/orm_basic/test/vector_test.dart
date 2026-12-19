import 'dart:io';
import 'dart:math' as math;

import 'package:jaspr_next_orm/jaspr_next_orm.dart';
import 'package:orm_basic/models/document.dart';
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
        tables: [Documents],
        snowflake: const SnowflakeConfig(nodeId: 7),
        debug: true,
      ),
    );
    await orm.open();
    await orm.driver.execute(
      'DROP TABLE IF EXISTS "public"."documents" CASCADE',
    );
  });

  setUp(() async {
    await orm.driver.execute(
      'DROP TABLE IF EXISTS "public"."documents" CASCADE',
    );
    await orm.sync();
  });

  tearDownAll(() async {
    await orm.driver.execute(
      'DROP TABLE IF EXISTS "public"."documents" CASCADE',
    );
    await orm.close();
  });

  test('sync creates vector columns, extension and indexes', () async {
    final columns = await orm.driver.query(
      'SELECT column_name, udt_name FROM information_schema.columns '
      "WHERE table_schema = 'public' AND table_name = 'documents' "
      "AND column_name IN ('embedding', 'secondary') ORDER BY column_name",
    );
    expect(
      {for (final row in columns) row['column_name']: row['udt_name']},
      {'embedding': 'vector', 'secondary': 'vector'},
    );

    final extension = await orm.driver.query(
      "SELECT 1 FROM pg_extension WHERE extname = 'vector'",
    );
    expect(extension, hasLength(1));

    final indexes = await orm.driver.query(
      'SELECT indexname, indexdef FROM pg_indexes '
      "WHERE schemaname = 'public' AND tablename = 'documents' "
      'ORDER BY indexname',
    );
    final defs = {for (final row in indexes) row['indexname']: row['indexdef']};
    expect(defs['documents_embedding_idx'], contains('USING hnsw'));
    expect(defs['documents_embedding_idx'], contains('vector_cosine_ops'));
    expect(defs['documents_secondary_ivfflat_idx'], contains('USING ivfflat'));
  });

  test('vector columns round-trip through insert, select, patch and JSON', () {
    return orm.run((db) async {
      final created = await Documents.insert(
        DocumentInsert(
          title: 'first',
          embedding: Vector([0.1, 0.5, -2]),
          secondary: Vector([1, 2]),
        ),
      );
      expect(created.embedding, Vector([0.1, 0.5, -2]));
      expect(created.secondary, Vector([1, 2]));
      expect(created.toJson()['embedding'], [0.10000000149011612, 0.5, -2.0]);
      expect(created.toJson()['secondary'], [1.0, 2.0]);

      final found = await Documents.findByPk(created.id);
      expect(found?.embedding, created.embedding);
      expect(found?.secondary, created.secondary);

      await Documents.where((d) => d.id.eq(created.id)).update(
        DocumentPatch(
          title: Optional.set('updated'),
          embedding: Optional.set(Vector([0, 1, 0])),
          secondary: Optional.nullValue(),
        ),
      );
      final patched = await Documents.findByPk(created.id);
      expect(patched?.title, 'updated');
      expect(patched?.embedding, Vector([0, 1, 0]));
      expect(patched?.secondary, isNull);

      final rows = await Documents.all().toList();
      expect(rows.single.embedding, Vector([0, 1, 0]));
    });
  });

  test('distance expressions filter, order and project', () {
    return orm.run((db) async {
      await Documents.insertAll([
        DocumentInsert(title: 'A', embedding: Vector([1, 0, 0])),
        DocumentInsert(title: 'B', embedding: Vector([0, 1, 0])),
        DocumentInsert(title: 'C', embedding: Vector([1, 1, 0])),
      ]);
      final query = Vector([1, 0, 0]);

      final byL2 = await Documents.all()
          .orderBy((d) => d.embedding.l2DistanceTo(query).asc())
          .orderBy((d) => d.title.asc())
          .select2((d) => (d.title, d.embedding.l2DistanceTo(query)))
          .toList();
      expect(byL2.map((row) => row.$1), ['A', 'C', 'B']);
      expect(byL2[0].$2, closeTo(0, 1e-6));
      expect(byL2[1].$2, closeTo(1, 1e-6));
      expect(byL2[2].$2, closeTo(math.sqrt2, 1e-6));

      final closeByCosine = await Documents.where(
        (d) => d.embedding.cosineDistanceTo(query).lt(0.5),
      ).orderBy((d) => d.embedding.cosineDistanceTo(query).asc()).toList();
      expect(closeByCosine.map((d) => d.title), ['A', 'C']);

      final byL1 = await Documents.all()
          .orderBy((d) => d.embedding.l1DistanceTo(query).asc())
          .orderBy((d) => d.title.asc())
          .select((d) => d.title)
          .toList();
      expect(byL1, ['A', 'C', 'B']);

      final byInnerProduct = await Documents.all()
          .orderBy((d) => d.embedding.innerProductDistanceTo(query).asc())
          .orderBy((d) => d.title.asc())
          .select2((d) => (d.title, d.embedding.innerProductDistanceTo(query)))
          .toList();
      expect(byInnerProduct.map((row) => row.$1), ['A', 'C', 'B']);
      expect(byInnerProduct[0].$2, closeTo(-1, 1e-6));
      expect(byInnerProduct[1].$2, closeTo(-1, 1e-6));
      expect(byInnerProduct[2].$2, closeTo(0, 1e-6));

      final nearest = await Documents.all()
          .orderBy(
            (d) => d.embedding
                .distanceTo(query, metric: VectorMetric.cosine)
                .asc(),
          )
          .limit(2)
          .toList();
      expect(nearest.map((d) => d.title), ['A', 'C']);

      final sql = Documents.all()
          .orderBy((d) => d.embedding.cosineDistanceTo(query).asc())
          .toSql(session: db);
      expect(sql, contains('<=>'));
      expect(sql, contains('::vector'));

      final nullableMatch = await Documents.where(
        (d) => d.secondary.l2DistanceTo(Vector([1, 2])).lt(0.5),
      ).toList();
      expect(nullableMatch, isEmpty);
    });
  });

  test('rejects query vectors with the wrong dimension', () {
    return orm.run((db) async {
      expect(
        () => Documents.all().where(
          (d) => d.embedding.cosineDistanceTo(Vector([1, 0])).lt(0.5),
        ),
        throwsArgumentError,
      );
    });
  });

  test(
    'schema snapshot preserves vector metadata and generated migrations',
    () async {
      final schema = TableSchema.fromMetadata(Documents);
      expect(schema.requiresVectorExtension, isTrue);
      expect(
        schema.columns
            .firstWhere((c) => c.name == 'embedding')
            .vectorDimensions,
        3,
      );
      expect(schema.indexes.map((i) => i.name), [
        'documents_embedding_idx',
        'documents_secondary_ivfflat_idx',
      ]);
      final roundTripped = TableSchema.fromJson(schema.toJson());
      expect(roundTripped.indexes, schema.indexes);
      expect(
        roundTripped.columns
            .firstWhere((c) => c.name == 'secondary')
            .vectorDimensions,
        2,
      );

      final temp = await Directory.systemTemp.createTemp('nj_orm_vector_');
      addTearDown(() => temp.delete(recursive: true));
      final path = await orm.generateMigrations(
        outDir: '${temp.path}/migrations',
        snapshotFile: '${temp.path}/schema.json',
      );
      expect(path, isNotNull);
      final source = await File(path!).readAsString();
      expect(source, contains('ctx.ensureVectorExtension()'));
      expect(source, contains('documents_embedding_idx'));
      expect(source, contains('vector(3)'));
    },
  );

  test(
    'migration DSL creates indexes, rejects dimension changes and sync repairs',
    () async {
      final ctx = MigrationContext.internalWithOptions(
        orm.driver,
        allowDestructive: true,
      );
      await ctx.dropIndex('documents_embedding_idx', schema: 'public');
      final afterDrop = await orm.driver.query(
        r'SELECT 1 FROM pg_indexes WHERE indexname = $1',
        ['documents_embedding_idx'],
      );
      expect(afterDrop, isEmpty);

      await orm.sync();
      final afterSync = await orm.driver.query(
        r'SELECT 1 FROM pg_indexes WHERE indexname = $1',
        ['documents_embedding_idx'],
      );
      expect(afterSync, hasLength(1));

      await expectLater(
        ctx.alterColumn(
          'documents',
          const ColumnSchema(name: 'embedding', sqlType: 'vector(4)'),
          schema: 'public',
        ),
        throwsA(
          isA<StateError>().having(
            (error) => error.message,
            'message',
            contains('cannot cast between vector dimensions'),
          ),
        ),
      );
    },
  );

  test(
    'migration DSL createTable enables vector and creates indexes',
    () async {
      await orm.driver.execute(
        'DROP TABLE IF EXISTS "public"."documents" CASCADE',
      );
      final schema = TableSchema.fromMetadata(Documents);
      final ctx = MigrationContext.internalWithOptions(orm.driver);
      await ctx.createTable(schema);
      final inserted = await orm.run(
        (db) => Documents.insert(
          DocumentInsert(title: 'migrated', embedding: Vector([1, 0, 0])),
        ),
      );
      expect(inserted.embedding, Vector([1, 0, 0]));
      final indexes = await orm.driver.query(
        'SELECT indexname FROM pg_indexes '
        "WHERE schemaname = 'public' AND tablename = 'documents'",
      );
      expect(
        indexes.map((row) => row['indexname']),
        containsAll([
          'documents_embedding_idx',
          'documents_secondary_ivfflat_idx',
        ]),
      );
    },
  );

  test('vector search tuning is transaction-local', () async {
    await expectLater(
      orm.session.setVectorSearchOptions(efSearch: 50),
      throwsA(isA<StateError>()),
    );
    await orm.transaction((tx) async {
      await tx.setVectorSearchOptions(efSearch: 50, ivfflatProbes: 7);
      final rows = await tx.executor.query(
        "SELECT current_setting('hnsw.ef_search') AS ef, "
        "current_setting('ivfflat.probes') AS probes",
      );
      expect(rows.single['ef'], '50');
      expect(rows.single['probes'], '7');
    });
    final after = await orm.driver.query(
      "SELECT current_setting('hnsw.ef_search', true) AS ef",
    );
    expect(after.single['ef'], isNot('50'));
  });

  test('sync keeps an up-to-date index instead of rebuilding it', () async {
    final before = await orm.driver.query(
      r'SELECT oid::bigint AS oid FROM pg_class WHERE relname = $1',
      ['documents_embedding_idx'],
    );
    await orm.sync();
    final after = await orm.driver.query(
      r'SELECT oid::bigint AS oid FROM pg_class WHERE relname = $1',
      ['documents_embedding_idx'],
    );
    expect(after.single['oid'], before.single['oid']);
  });

  test('generateMigrations diffs added and removed vector indexes', () async {
    final temp = await Directory.systemTemp.createTemp('nj_orm_vector_diff_');
    addTearDown(() => temp.delete(recursive: true));
    final snapshot = '${temp.path}/schema.json';
    final outDir = '${temp.path}/migrations';

    await orm.generateMigrations(outDir: outDir, snapshotFile: snapshot);

    final added = Orm(
      OrmConfig(
        database: const PostgresDatabase('postgresql://unused'),
        tables: [_DocumentsWithExtraIndex()],
        debug: true,
      ),
    );
    final addedFile = await added.generateMigrations(
      outDir: outDir,
      snapshotFile: snapshot,
    );
    final addedSource = await File(addedFile!).readAsString();
    expect(addedSource, contains('ctx.createIndex(IndexSpec.fromJson('));
    expect(addedSource, contains("table: 'documents', schema: 'public'"));
    expect(addedSource, contains('dimensions: 3'));
    expect(addedSource, contains("ctx.dropIndex('documents_embedding_l2_idx'"));

    final removedFile = await orm.generateMigrations(
      outDir: outDir,
      snapshotFile: snapshot,
    );
    final removedSource = await File(removedFile!).readAsString();
    expect(
      removedSource,
      contains("ctx.dropIndex('documents_embedding_l2_idx'"),
    );
    expect(removedSource, contains('ctx.createIndex(IndexSpec.fromJson('));
  });
}

final class _DocumentsWithExtraIndex implements TableMetadata {
  @override
  String get name => Documents.name;
  @override
  String? get schema => Documents.schema;
  @override
  String get qualifiedName => Documents.qualifiedName;
  @override
  List<ColumnRef> get columns => Documents.columns;
  @override
  List<ColumnRef> get primaryKey => Documents.primaryKey;
  @override
  ColumnRef? get versionColumn => Documents.versionColumn;
  @override
  ColumnRef? get createdAtColumn => Documents.createdAtColumn;
  @override
  ColumnRef? get updatedAtColumn => Documents.updatedAtColumn;
  @override
  ColumnRef? get deletedAtColumn => Documents.deletedAtColumn;
  @override
  bool get hasSoftDelete => Documents.hasSoftDelete;
  @override
  List<IndexSpec> get indexes => [
    ...Documents.indexes,
    const IndexSpec(
      name: 'documents_embedding_l2_idx',
      column: 'embedding',
      metric: VectorMetric.l2,
    ),
  ];
}
