import 'dart:convert';
import 'dart:typed_data';

import 'package:jaspr_next_orm/jaspr_next_orm.dart';
import 'package:postgres/postgres.dart' show UndecodedBytes;
import 'package:test/test.dart';

void main() {
  group('Vector', () {
    test('quantizes to float32 and round-trips JSON and text', () {
      final vector = Vector([0.1, 0.5, -2.0]);
      expect(vector.dimension, 3);
      expect(vector.toSqlLiteral(), '[0.10000000149011612,0.5,-2.0]');
      expect(Vector.parse(vector.toSqlLiteral()), vector);
      expect(Vector.fromJson(vector.toJson()), vector);
      expect(vector.toJson(), hasLength(3));
      expect(vector, isNot(Vector([0.1, 0.5, -2.5])));
    });

    test('rejects invalid input and dimension mismatches', () {
      expect(() => Vector(const []), throwsArgumentError);
      expect(() => Vector([double.nan]), throwsArgumentError);
      expect(() => Vector([double.infinity]), throwsArgumentError);
      expect(() => Vector.parse('1,2,3'), throwsFormatException);
      expect(() => Vector.parse('[]'), throwsFormatException);
      expect(
        () => Vector.decodePostgresValue('[1,2]', dimension: 3),
        throwsFormatException,
      );
    });

    test('decodes pgvector binary representation', () {
      final bytes = ByteData(12)
        ..setInt16(0, 2, Endian.big)
        ..setInt16(2, 0, Endian.big)
        ..setFloat32(4, 1.5, Endian.big)
        ..setFloat32(8, -2.0, Endian.big);
      final value = UndecodedBytes(
        typeOid: 0,
        isBinary: true,
        bytes: bytes.buffer.asUint8List(),
        encoding: utf8,
      );
      expect(
        Vector.decodePostgresValue(value, dimension: 2),
        Vector([1.5, -2.0]),
      );
    });

    test('decodes text UndecodedBytes', () {
      final value = UndecodedBytes(
        typeOid: 0,
        isBinary: false,
        bytes: utf8.encode('[1, 2, 3]'),
        encoding: utf8,
      );
      expect(
        Vector.decodePostgresValue(value, dimension: 3),
        Vector([1, 2, 3]),
      );
    });
  });

  group('SqlType.vector', () {
    test('encodes as text and validates dimension', () {
      final type = SqlType.vector(3);
      expect(type.sqlName, 'vector(3)');
      expect(type.vectorDimension, 3);
      expect(type.encode(Vector([1, 2, 3])), '[1.0,2.0,3.0]');
      expect(
        () => type.encode(Vector([1, 2])),
        throwsArgumentError,
      );
      expect(type.decode('[1,2,3]'), Vector([1, 2, 3]));
      expect(() => SqlType.vector(0), throwsArgumentError);
    });

    test('parses vector dimensions from schema type strings', () {
      expect(parseVectorDimensions('vector(1536)'), 1536);
      expect(parseVectorDimensions('vector'), isNull);
      expect(parseVectorDimensions('text'), isNull);
    });
  });

  group('vector index DDL', () {
    const dialect = PostgresDialect();

    test('builds HNSW and IVFFlat index SQL', () {
      const hnsw = IndexSpec(
        name: 'documents_embedding_idx',
        column: 'embedding',
        metric: VectorMetric.cosine,
      );
      expect(
        buildCreateIndexSql(
          table: 'documents',
          schema: 'public',
          index: hnsw,
          dialect: dialect,
          dimension: 3,
        ),
        'CREATE INDEX IF NOT EXISTS "documents_embedding_idx" '
        'ON "public"."documents" USING hnsw '
        '("embedding" vector_cosine_ops) '
        'WITH (m = 16, ef_construction = 64)',
      );

      const ivf = IndexSpec(
        name: 'documents_ivf_idx',
        column: 'embedding',
        metric: VectorMetric.l2,
        method: VectorIndexMethod.ivfflat,
        lists: 50,
      );
      expect(
        buildCreateIndexSql(
          table: 'documents',
          schema: 'public',
          index: ivf,
          dialect: dialect,
          dimension: 3,
        ),
        'CREATE INDEX IF NOT EXISTS "documents_ivf_idx" '
        'ON "public"."documents" USING ivfflat '
        '("embedding" vector_l2_ops) WITH (lists = 50)',
      );
    });

    test('rejects dimensions above the pgvector index limit', () {
      const hnsw = IndexSpec(name: 'idx', column: 'embedding');
      expect(
        () => buildCreateIndexSql(
          table: 'documents',
          index: hnsw,
          dialect: dialect,
          dimension: 2001,
        ),
        throwsArgumentError,
      );
    });
  });
}
