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
    authorId = ColumnRef<int>(
      name: 'author_id',
      sqlType: SqlType.bigint,
      tableName: 'posts',
      schema: 'public',
      alias: alias,
    );
    title = ColumnRef<String>(
      name: 'title',
      sqlType: SqlType.varchar(200),
      tableName: 'posts',
      schema: 'public',
      alias: alias,
    );
    published = ColumnRef<bool>(
      name: 'published',
      sqlType: SqlType.boolean,
      tableName: 'posts',
      schema: 'public',
      alias: alias,
    );
    views = ColumnRef<int>(
      name: 'views',
      sqlType: SqlType.bigint,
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
    author = RelationRef<Post, User, $UsersColumns>(
      name: 'author',
      kind: RelationKind.manyToOne,
      isInverse: false,
      isMany: false,
      sourceColumn: 'author_id',
      targetColumn: 'id',
      sourceAlias: alias,
      through: null,
      throughSourceColumn: null,
      throughTargetColumn: null,
      sourceTable: () => Posts,
      targetTable: () => Users,
      childCols: () => Users.cols,
      sourceValue: (e) => (e as Post).authorId,
      targetValue: (e) => (e as User).id,
      readValue: (e) => (e as Post).author,
      attachValue: (e, v) => $PostAttachAuthor(e as Post, v),
      setSourceForeignKey: (e, k) => $PostSetAuthorSource(e as Post, k),
      setTargetForeignKey: null,
      targetSave: (child, {bool cascade = false, Object? session}) async =>
          Users.save(
            child as User,
            cascade: cascade,
            session: session as dynamic,
          ),
    );
    comments = RelationRef<Post, Comment, $CommentsColumns>(
      name: 'comments',
      kind: RelationKind.oneToMany,
      isInverse: true,
      isMany: true,
      sourceColumn: 'id',
      targetColumn: 'post_id',
      sourceAlias: alias,
      through: null,
      throughSourceColumn: null,
      throughTargetColumn: null,
      sourceTable: () => Posts,
      targetTable: () => Comments,
      childCols: () => Comments.cols,
      sourceValue: (e) => (e as Post).id,
      targetValue: (e) => (e as Comment).postId,
      readValue: (e) => (e as Post).comments,
      attachValue: (e, v) => $PostAttachComments(e as Post, v),
      setSourceForeignKey: null,
      setTargetForeignKey: (c, k) => $PostSetCommentsTarget(c as Comment, k),
      targetSave: (child, {bool cascade = false, Object? session}) async =>
          Comments.save(
            child as Comment,
            cascade: cascade,
            session: session as dynamic,
          ),
    );
    tags = RelationRef<Post, Tag, $TagsColumns>(
      name: 'tags',
      kind: RelationKind.manyToMany,
      isInverse: true,
      isMany: true,
      sourceColumn: 'id',
      targetColumn: 'id',
      sourceAlias: alias,
      through: 'post_tags',
      throughSourceColumn: 'post_id',
      throughTargetColumn: 'tag_id',
      sourceTable: () => Posts,
      targetTable: () => Tags,
      childCols: () => Tags.cols,
      sourceValue: (e) => (e as Post).id,
      targetValue: (e) => (e as Tag).id,
      readValue: (e) => (e as Post).tags,
      attachValue: (e, v) => $PostAttachTags(e as Post, v),
      setSourceForeignKey: null,
      setTargetForeignKey: null,
      targetSave: (child, {bool cascade = false, Object? session}) async =>
          Tags.save(
            child as Tag,
            cascade: cascade,
            session: session as dynamic,
          ),
    );
  }

  final String? alias;

  late final ColumnRef<int> id;

  late final ColumnRef<int> authorId;

  late final ColumnRef<String> title;

  late final ColumnRef<bool> published;

  late final ColumnRef<int> views;

  late final ColumnRef<DateTime> createdAt;

  late final RelationRef<Post, User, $UsersColumns> author;

  late final RelationRef<Post, Comment, $CommentsColumns> comments;

  late final RelationRef<Post, Tag, $TagsColumns> tags;

  List<ColumnRef<dynamic>> get all => [
    id,
    authorId,
    title,
    published,
    views,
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
  @override
  List<RelationRef<dynamic, dynamic, dynamic>> get relations => [
    cols.author,
    cols.comments,
    cols.tags,
  ];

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
    authorId: cols.authorId.decode(row['author_id']),
    title: cols.title.decode(row['title']),
    published: cols.published.decode(row['published']),
    views: cols.views.decode(row['views']),
    createdAt: cols.createdAt.decode(row['created_at']),
  );
}

final Posts = $PostsTable();

PostInsert $PostInsertOf(Post e) => PostInsert(
  authorId: e.authorId,
  title: e.title,
  published: e.published,
  views: e.views,
);
PostPatch $PostPatchOf(Post e) => PostPatch(
  authorId: Optional.set(e.authorId),
  title: Optional.set(e.title),
  published: Optional.set(e.published),
  views: Optional.set(e.views),
);
List<Object?> $PostPkValues(Post e) => <Object?>[e.id];

Post $PostAttachAuthor(Post e, Object? value) => Post(
  id: e.id,
  authorId: e.authorId,
  title: e.title,
  published: e.published,
  views: e.views,
  createdAt: e.createdAt,
  author: value as User?,
  comments: e.comments,
  tags: e.tags,
);
Post $PostSetAuthorSource(Post e, Object? key) => Post(
  id: e.id,
  authorId: key as int,
  title: e.title,
  published: e.published,
  views: e.views,
  createdAt: e.createdAt,
  author: e.author,
  comments: e.comments,
  tags: e.tags,
);
Post $PostAttachComments(Post e, Object? value) => Post(
  id: e.id,
  authorId: e.authorId,
  title: e.title,
  published: e.published,
  views: e.views,
  createdAt: e.createdAt,
  author: e.author,
  comments: (value as List).cast<Comment>(),
  tags: e.tags,
);
Comment $PostSetCommentsTarget(Comment e, Object? key) => Comment(
  id: e.id,
  postId: key as int,
  authorId: e.authorId,
  body: e.body,
  createdAt: e.createdAt,
  post: e.post,
  author: e.author,
);
Post $PostAttachTags(Post e, Object? value) => Post(
  id: e.id,
  authorId: e.authorId,
  title: e.title,
  published: e.published,
  views: e.views,
  createdAt: e.createdAt,
  author: e.author,
  comments: e.comments,
  tags: (value as List).cast<Tag>(),
);

extension $PostRelations on Post {
  Future<User?> loadAuthor({OrmSession? session}) async =>
      (await (session ?? OrmSession.current).loadRelationOne(
            this,
            Posts.cols.author,
          ))
          as User?;

  Future<List<Comment>> loadComments({OrmSession? session}) async {
    final rows = await (session ?? OrmSession.current).loadRelationMany(
      this,
      Posts.cols.comments,
    );
    return rows.cast<Comment>();
  }

  Future<List<Tag>> loadTags({OrmSession? session}) async {
    final rows = await (session ?? OrmSession.current).loadRelationMany(
      this,
      Posts.cols.tags,
    );
    return rows.cast<Tag>();
  }
}

final class PostInsert implements InsertDto<Post> {
  const PostInsert({
    required this.authorId,
    required this.title,
    required this.published,
    required this.views,
  });

  final int authorId;
  final String title;
  final bool published;
  final int views;

  @override
  Map<String, Object?> toRow() => {
    'author_id': authorId,
    'title': title,
    'published': published,
    'views': views,
  };
}

final class PostPatch implements PatchDto<Post> {
  const PostPatch({this.authorId, this.title, this.published, this.views});

  final Optional<int>? authorId;
  final Optional<String>? title;
  final Optional<bool>? published;
  final Optional<int>? views;

  @override
  Map<String, Object?> toRow() {
    final row = <String, Object?>{};
    if (authorId != null) {
      row['author_id'] = authorId!.isNull ? null : authorId!.value;
    }
    if (title != null) {
      row['title'] = title!.isNull ? null : title!.value;
    }
    if (published != null) {
      row['published'] = published!.isNull ? null : published!.value;
    }
    if (views != null) {
      row['views'] = views!.isNull ? null : views!.value;
    }
    return row;
  }
}

extension PostOrmJson on Post {
  Map<String, Object?> toJson() {
    return <String, Object?>{
      'id': id.toString(),
      'author_id': authorId,
      'title': title,
      'published': published,
      'views': views,
      'created_at': createdAt.toUtc().toIso8601String(),
    };
  }
}
