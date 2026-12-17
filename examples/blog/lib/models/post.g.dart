// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'post.dart';

// **************************************************************************
// OrmGenerator
// **************************************************************************

// ignore_for_file: non_constant_identifier_names
final class $PostsColumns {
  $PostsColumns({this.alias}) {
    id = ColumnRef<int>(
      name: 'id',
      sqlType: SqlType.bigint,
      tableName: 'posts',
      schema: 'public',
      alias: alias,
      primaryKey: true,
      idStrategy: IdStrategy.snowflake,
    );
    slug = ColumnRef<String>(
      name: 'slug',
      sqlType: SqlType.varchar(200),
      tableName: 'posts',
      schema: 'public',
      alias: alias,
      unique: true,
    );
    title = ColumnRef<String>(
      name: 'title',
      sqlType: SqlType.varchar(200),
      tableName: 'posts',
      schema: 'public',
      alias: alias,
    );
    summary = ColumnRef<String>(
      name: 'summary',
      sqlType: SqlType.varchar(500),
      tableName: 'posts',
      schema: 'public',
      alias: alias,
    );
    body = ColumnRef<String>(
      name: 'body',
      sqlType: SqlType.text,
      tableName: 'posts',
      schema: 'public',
      alias: alias,
    );
    createdAt = ColumnRef<DateTime>(
      name: 'created_at',
      sqlType: SqlType.timestamptz,
      tableName: 'posts',
      schema: 'public',
      alias: alias,
      createdAt: true,
    );
  }

  final String? alias;

  late final ColumnRef<int> id;

  late final ColumnRef<String> slug;

  late final ColumnRef<String> title;

  late final ColumnRef<String> summary;

  late final ColumnRef<String> body;

  late final ColumnRef<DateTime> createdAt;

  List<ColumnRef<dynamic>> get all => [
    id,
    slug,
    title,
    summary,
    body,
    createdAt,
  ];
}

final class $PostsTable extends DbTable<Post, $PostsTable, $PostsColumns> {
  $PostsTable({String? alias}) : this._($PostsColumns(alias: alias));

  $PostsTable._(this.cols)
    : super(
        name: 'posts',
        schema: 'public',
        alias: cols.alias,
        columns: cols.all,
      );

  @override
  final $PostsColumns cols;

  @override
  $PostsTable get self => this;

  @override
  $PostsTable as(String alias) => $PostsTable(alias: alias);

  Future<Post?> findByPk(int id) => where((row) => row.id.eq(id)).firstOrNull();

  Future<Post> save(Post entity, {bool cascade = false, OrmSession? session}) =>
      (session ?? OrmSession.current)
          .saveEntity<Post, $PostsTable, $PostsColumns>(
            this,
            entity,
            toInsert: $PostInsertOf,
            toPatch: $PostPatchOf,
            primaryKeyValues: $PostPkValues,
            cascade: cascade,
            session: session,
          );

  @override
  Post fromRow(Map<String, Object?> row) => Post(
    id: cols.id.decode(row['id']),
    slug: cols.slug.decode(row['slug']),
    title: cols.title.decode(row['title']),
    summary: cols.summary.decode(row['summary']),
    body: cols.body.decode(row['body']),
    createdAt: cols.createdAt.decode(row['created_at']),
  );
}

final Posts = $PostsTable();

PostInsert $PostInsertOf(Post e) =>
    PostInsert(slug: e.slug, title: e.title, summary: e.summary, body: e.body);
PostPatch $PostPatchOf(Post e) => PostPatch(
  slug: Optional.set(e.slug),
  title: Optional.set(e.title),
  summary: Optional.set(e.summary),
  body: Optional.set(e.body),
);
List<Object?> $PostPkValues(Post e) => <Object?>[e.id];

final class PostInsert implements InsertDto<Post> {
  const PostInsert({
    required this.slug,
    required this.title,
    required this.summary,
    required this.body,
  });

  final String slug;
  final String title;
  final String summary;
  final String body;

  @override
  Map<String, Object?> toRow() => {
    'slug': slug,
    'title': title,
    'summary': summary,
    'body': body,
  };
}

final class PostPatch implements PatchDto<Post> {
  const PostPatch({this.slug, this.title, this.summary, this.body});

  final Optional<String>? slug;
  final Optional<String>? title;
  final Optional<String>? summary;
  final Optional<String>? body;

  @override
  Map<String, Object?> toRow() {
    final row = <String, Object?>{};
    if (slug != null) {
      row['slug'] = slug!.isNull ? null : slug!.value;
    }
    if (title != null) {
      row['title'] = title!.isNull ? null : title!.value;
    }
    if (summary != null) {
      row['summary'] = summary!.isNull ? null : summary!.value;
    }
    if (body != null) {
      row['body'] = body!.isNull ? null : body!.value;
    }
    return row;
  }
}

extension PostOrmJson on Post {
  Map<String, Object?> toJson() {
    return <String, Object?>{
      'id': id.toString(),
      'slug': slug,
      'title': title,
      'summary': summary,
      'body': body,
      'created_at': createdAt.toUtc().toIso8601String(),
    };
  }
}
