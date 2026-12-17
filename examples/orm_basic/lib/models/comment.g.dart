// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'comment.dart';

// **************************************************************************
// OrmGenerator
// **************************************************************************

// ignore_for_file: non_constant_identifier_names
final class $CommentsColumns {
  $CommentsColumns({this.alias}) {
    id = ColumnRef<int>(
      name: 'id',
      sqlType: SqlType.bigint,
      tableName: 'comments',
      schema: 'public',
      alias: alias,
      primaryKey: true,
      idStrategy: IdStrategy.snowflake,
    );
    postId = ColumnRef<int>(
      name: 'post_id',
      sqlType: SqlType.bigint,
      tableName: 'comments',
      schema: 'public',
      alias: alias,
    );
    authorId = ColumnRef<int>(
      name: 'author_id',
      sqlType: SqlType.bigint,
      tableName: 'comments',
      schema: 'public',
      alias: alias,
    );
    body = ColumnRef<String>(
      name: 'body',
      sqlType: SqlType.text,
      tableName: 'comments',
      schema: 'public',
      alias: alias,
    );
    createdAt = ColumnRef<DateTime>(
      name: 'created_at',
      sqlType: SqlType.timestamptz,
      tableName: 'comments',
      schema: 'public',
      alias: alias,
      createdAt: true,
    );
    post = RelationRef<Comment, Post, $PostsColumns>(
      name: 'post',
      kind: RelationKind.manyToOne,
      isInverse: false,
      isMany: false,
      sourceColumn: 'post_id',
      targetColumn: 'id',
      sourceAlias: alias,
      through: null,
      throughSourceColumn: null,
      throughTargetColumn: null,
      sourceTable: () => Comments,
      targetTable: () => Posts,
      childCols: () => Posts.cols,
      sourceValue: (e) => (e as Comment).postId,
      targetValue: (e) => (e as Post).id,
      readValue: (e) => (e as Comment).post,
      attachValue: (e, v) => $CommentAttachPost(e as Comment, v),
      setSourceForeignKey: (e, k) => $CommentSetPostSource(e as Comment, k),
      setTargetForeignKey: null,
      targetSave: (child, {bool cascade = false, Object? session}) async =>
          Posts.save(
            child as Post,
            cascade: cascade,
            session: session as dynamic,
          ),
    );
    author = RelationRef<Comment, User, $UsersColumns>(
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
      sourceTable: () => Comments,
      targetTable: () => Users,
      childCols: () => Users.cols,
      sourceValue: (e) => (e as Comment).authorId,
      targetValue: (e) => (e as User).id,
      readValue: (e) => (e as Comment).author,
      attachValue: (e, v) => $CommentAttachAuthor(e as Comment, v),
      setSourceForeignKey: (e, k) => $CommentSetAuthorSource(e as Comment, k),
      setTargetForeignKey: null,
      targetSave: (child, {bool cascade = false, Object? session}) async =>
          Users.save(
            child as User,
            cascade: cascade,
            session: session as dynamic,
          ),
    );
  }

  final String? alias;

  late final ColumnRef<int> id;

  late final ColumnRef<int> postId;

  late final ColumnRef<int> authorId;

  late final ColumnRef<String> body;

  late final ColumnRef<DateTime> createdAt;

  late final RelationRef<Comment, Post, $PostsColumns> post;

  late final RelationRef<Comment, User, $UsersColumns> author;

  List<ColumnRef<dynamic>> get all => [id, postId, authorId, body, createdAt];
}

final class $CommentsTable
    extends DbTable<Comment, $CommentsTable, $CommentsColumns> {
  $CommentsTable({String? alias}) : this._($CommentsColumns(alias: alias));

  $CommentsTable._(this.cols)
    : super(
        name: 'comments',
        schema: 'public',
        alias: cols.alias,
        columns: cols.all,
      );

  @override
  final $CommentsColumns cols;

  @override
  $CommentsTable get self => this;

  @override
  $CommentsTable as(String alias) => $CommentsTable(alias: alias);
  @override
  List<RelationRef<dynamic, dynamic, dynamic>> get relations => [
    cols.post,
    cols.author,
  ];

  Future<Comment?> findByPk(int id) =>
      where((row) => row.id.eq(id)).firstOrNull();

  Future<Comment> save(
    Comment entity, {
    bool cascade = false,
    OrmSession? session,
  }) => (session ?? OrmSession.current)
      .saveEntity<Comment, $CommentsTable, $CommentsColumns>(
        this,
        entity,
        toInsert: $CommentInsertOf,
        toPatch: $CommentPatchOf,
        primaryKeyValues: $CommentPkValues,
        cascade: cascade,
        session: session,
      );

  @override
  Comment fromRow(Map<String, Object?> row) => Comment(
    id: cols.id.decode(row['id']),
    postId: cols.postId.decode(row['post_id']),
    authorId: cols.authorId.decode(row['author_id']),
    body: cols.body.decode(row['body']),
    createdAt: cols.createdAt.decode(row['created_at']),
  );
}

final Comments = $CommentsTable();

CommentInsert $CommentInsertOf(Comment e) =>
    CommentInsert(postId: e.postId, authorId: e.authorId, body: e.body);
CommentPatch $CommentPatchOf(Comment e) => CommentPatch(
  postId: Optional.set(e.postId),
  authorId: Optional.set(e.authorId),
  body: Optional.set(e.body),
);
List<Object?> $CommentPkValues(Comment e) => <Object?>[e.id];

Comment $CommentAttachPost(Comment e, Object? value) => Comment(
  id: e.id,
  postId: e.postId,
  authorId: e.authorId,
  body: e.body,
  createdAt: e.createdAt,
  post: value as Post?,
  author: e.author,
);
Comment $CommentSetPostSource(Comment e, Object? key) => Comment(
  id: e.id,
  postId: key as int,
  authorId: e.authorId,
  body: e.body,
  createdAt: e.createdAt,
  post: e.post,
  author: e.author,
);
Comment $CommentAttachAuthor(Comment e, Object? value) => Comment(
  id: e.id,
  postId: e.postId,
  authorId: e.authorId,
  body: e.body,
  createdAt: e.createdAt,
  post: e.post,
  author: value as User?,
);
Comment $CommentSetAuthorSource(Comment e, Object? key) => Comment(
  id: e.id,
  postId: e.postId,
  authorId: key as int,
  body: e.body,
  createdAt: e.createdAt,
  post: e.post,
  author: e.author,
);

extension $CommentRelations on Comment {
  Future<Post?> loadPost({OrmSession? session}) async =>
      (await (session ?? OrmSession.current).loadRelationOne(
            this,
            Comments.cols.post,
          ))
          as Post?;

  Future<User?> loadAuthor({OrmSession? session}) async =>
      (await (session ?? OrmSession.current).loadRelationOne(
            this,
            Comments.cols.author,
          ))
          as User?;
}

final class CommentInsert implements InsertDto<Comment> {
  const CommentInsert({
    required this.postId,
    required this.authorId,
    required this.body,
  });

  final int postId;
  final int authorId;
  final String body;

  @override
  Map<String, Object?> toRow() => {
    'post_id': postId,
    'author_id': authorId,
    'body': body,
  };
}

final class CommentPatch implements PatchDto<Comment> {
  const CommentPatch({this.postId, this.authorId, this.body});

  final Optional<int>? postId;
  final Optional<int>? authorId;
  final Optional<String>? body;

  @override
  Map<String, Object?> toRow() {
    final row = <String, Object?>{};
    if (postId != null) {
      row['post_id'] = postId!.isNull ? null : postId!.value;
    }
    if (authorId != null) {
      row['author_id'] = authorId!.isNull ? null : authorId!.value;
    }
    if (body != null) {
      row['body'] = body!.isNull ? null : body!.value;
    }
    return row;
  }
}

extension CommentOrmJson on Comment {
  Map<String, Object?> toJson() {
    return <String, Object?>{
      'id': id.toString(),
      'post_id': postId,
      'author_id': authorId,
      'body': body,
      'created_at': createdAt.toUtc().toIso8601String(),
    };
  }
}
