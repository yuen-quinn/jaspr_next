// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'document.dart';

// **************************************************************************
// OrmGenerator
// **************************************************************************

// ignore_for_file: non_constant_identifier_names
final class $DocumentsColumns {
  $DocumentsColumns({this.alias}) {
    id = ColumnRef<int>(
      name: 'id',
      sqlType: SqlType.bigint,
      tableName: 'documents',
      schema: 'public',
      alias: alias,
      primaryKey: true,
      idStrategy: IdStrategy.snowflake,
    );
    title = ColumnRef<String>(
      name: 'title',
      sqlType: SqlType.varchar(100),
      tableName: 'documents',
      schema: 'public',
      alias: alias,
    );
    embedding = ColumnRef<Vector>(
      name: 'embedding',
      sqlType: SqlType.vector(3),
      tableName: 'documents',
      schema: 'public',
      alias: alias,
    );
    secondary = ColumnRef<Vector?>(
      name: 'secondary',
      sqlType: SqlType.vector(2),
      tableName: 'documents',
      schema: 'public',
      alias: alias,
      nullable: true,
    );
  }

  final String? alias;

  late final ColumnRef<int> id;

  late final ColumnRef<String> title;

  late final ColumnRef<Vector> embedding;

  late final ColumnRef<Vector?> secondary;

  List<ColumnRef<dynamic>> get all => [id, title, embedding, secondary];
}

final class $DocumentsTable
    extends DbTable<Document, $DocumentsTable, $DocumentsColumns> {
  $DocumentsTable({String? alias}) : this._($DocumentsColumns(alias: alias));

  $DocumentsTable._(this.cols)
    : super(
        name: 'documents',
        schema: 'public',
        alias: cols.alias,
        columns: cols.all,
      );

  @override
  final $DocumentsColumns cols;

  @override
  $DocumentsTable get self => this;

  @override
  $DocumentsTable as(String alias) => $DocumentsTable(alias: alias);
  @override
  List<IndexSpec> get indexes => [
    IndexSpec(
      name: 'documents_embedding_idx',
      column: 'embedding',
      method: VectorIndexMethod.hnsw,
      metric: VectorMetric.cosine,
      m: 16,
      efConstruction: 64,
      lists: 100,
    ),
    IndexSpec(
      name: 'documents_secondary_ivfflat_idx',
      column: 'secondary',
      method: VectorIndexMethod.ivfflat,
      metric: VectorMetric.l2,
      m: 16,
      efConstruction: 64,
      lists: 1,
    ),
  ];

  Future<Document?> findByPk(int id) =>
      where((row) => row.id.eq(id)).firstOrNull();

  Future<Document> save(
    Document entity, {
    bool cascade = false,
    OrmSession? session,
  }) => (session ?? OrmSession.current)
      .saveEntity<Document, $DocumentsTable, $DocumentsColumns>(
        this,
        entity,
        toInsert: $DocumentInsertOf,
        toPatch: $DocumentPatchOf,
        primaryKeyValues: $DocumentPkValues,
        cascade: cascade,
        session: session,
      );

  @override
  Document fromRow(Map<String, Object?> row) => Document(
    id: cols.id.decode(row['id']),
    title: cols.title.decode(row['title']),
    embedding: cols.embedding.decode(row['embedding']),
    secondary: cols.secondary.decode(row['secondary']),
  );
}

final Documents = $DocumentsTable();

DocumentInsert $DocumentInsertOf(Document e) => DocumentInsert(
  title: e.title,
  embedding: e.embedding,
  secondary: e.secondary,
);
DocumentPatch $DocumentPatchOf(Document e) => DocumentPatch(
  title: Optional.set(e.title),
  embedding: Optional.set(e.embedding),
  secondary: Optional.set(e.secondary),
);
List<Object?> $DocumentPkValues(Document e) => <Object?>[e.id];

final class DocumentInsert implements InsertDto<Document> {
  const DocumentInsert({
    required this.title,
    required this.embedding,
    this.secondary,
  });

  final String title;
  final Vector embedding;
  final Vector? secondary;

  @override
  Map<String, Object?> toRow() => {
    'title': title,
    'embedding': embedding,
    if (secondary != null) 'secondary': secondary,
  };
}

final class DocumentPatch implements PatchDto<Document> {
  const DocumentPatch({this.title, this.embedding, this.secondary});

  final Optional<String>? title;
  final Optional<Vector>? embedding;
  final Optional<Vector?>? secondary;

  @override
  Map<String, Object?> toRow() {
    final row = <String, Object?>{};
    if (title != null) {
      row['title'] = title!.isNull ? null : title!.value;
    }
    if (embedding != null) {
      row['embedding'] = embedding!.isNull ? null : embedding!.value;
    }
    if (secondary != null) {
      row['secondary'] = secondary!.isNull ? null : secondary!.value;
    }
    return row;
  }
}

extension DocumentOrmJson on Document {
  Map<String, Object?> toJson() {
    return <String, Object?>{
      'id': id.toString(),
      'title': title,
      'embedding': embedding.toJson(),
      if (secondary != null) 'secondary': secondary!.toJson(),
    };
  }
}
