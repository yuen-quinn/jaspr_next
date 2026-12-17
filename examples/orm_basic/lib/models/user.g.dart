// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'user.dart';

// **************************************************************************
// OrmGenerator
// **************************************************************************

// ignore_for_file: non_constant_identifier_names
final class $UsersColumns {
  $UsersColumns({this.alias}) {
    id = ColumnRef<int>(
      name: 'id',
      sqlType: SqlType.bigint,
      tableName: 'users',
      schema: 'public',
      alias: alias,
      primaryKey: true,
      idStrategy: IdStrategy.snowflake,
    );
    email = ColumnRef<String>(
      name: 'email',
      sqlType: SqlType.varchar(320),
      tableName: 'users',
      schema: 'public',
      alias: alias,
      unique: true,
    );
    passwordHash = ColumnRef<String>(
      name: 'password_hash',
      sqlType: SqlType.varchar(255),
      tableName: 'users',
      schema: 'public',
      alias: alias,
      hidden: true,
    );
    displayName = ColumnRef<String>(
      name: 'display_name',
      sqlType: SqlType.varchar(120),
      tableName: 'users',
      schema: 'public',
      alias: alias,
    );
    balance = ColumnRef<Decimal>(
      name: 'balance',
      sqlType: SqlType.numeric(12, 2),
      tableName: 'users',
      schema: 'public',
      alias: alias,
    );
    createdAt = ColumnRef<DateTime>(
      name: 'created_at',
      sqlType: SqlType.timestamptz,
      tableName: 'users',
      schema: 'public',
      alias: alias,
      createdAt: true,
    );
    updatedAt = ColumnRef<DateTime?>(
      name: 'updated_at',
      sqlType: SqlType.timestamptz,
      tableName: 'users',
      schema: 'public',
      alias: alias,
      nullable: true,
      updatedAt: true,
    );
    deletedAt = ColumnRef<DateTime?>(
      name: 'deleted_at',
      sqlType: SqlType.timestamptz,
      tableName: 'users',
      schema: 'public',
      alias: alias,
      nullable: true,
      deletedAt: true,
    );
    version = ColumnRef<int>(
      name: 'version',
      sqlType: SqlType.bigint,
      tableName: 'users',
      schema: 'public',
      alias: alias,
      version: true,
    );
    posts = RelationRef<User, Post, $PostsColumns>(
      name: 'posts',
      kind: RelationKind.oneToMany,
      isInverse: true,
      isMany: true,
      sourceColumn: 'id',
      targetColumn: 'author_id',
      sourceAlias: alias,
      through: null,
      throughSourceColumn: null,
      throughTargetColumn: null,
      sourceTable: () => Users,
      targetTable: () => Posts,
      childCols: () => Posts.cols,
      sourceValue: (e) => (e as User).id,
      targetValue: (e) => (e as Post).authorId,
      readValue: (e) => (e as User).posts,
      attachValue: (e, v) => $UserAttachPosts(e as User, v),
      setSourceForeignKey: null,
      setTargetForeignKey: (c, k) => $UserSetPostsTarget(c as Post, k),
      targetSave: (child, {bool cascade = false, Object? session}) async =>
          Posts.save(
            child as Post,
            cascade: cascade,
            session: session as dynamic,
          ),
    );
    profile = RelationRef<User, Profile, $ProfilesColumns>(
      name: 'profile',
      kind: RelationKind.oneToOne,
      isInverse: true,
      isMany: false,
      sourceColumn: 'id',
      targetColumn: 'user_id',
      sourceAlias: alias,
      through: null,
      throughSourceColumn: null,
      throughTargetColumn: null,
      sourceTable: () => Users,
      targetTable: () => Profiles,
      childCols: () => Profiles.cols,
      sourceValue: (e) => (e as User).id,
      targetValue: (e) => (e as Profile).userId,
      readValue: (e) => (e as User).profile,
      attachValue: (e, v) => $UserAttachProfile(e as User, v),
      setSourceForeignKey: null,
      setTargetForeignKey: (c, k) => $UserSetProfileTarget(c as Profile, k),
      targetSave: (child, {bool cascade = false, Object? session}) async =>
          Profiles.save(
            child as Profile,
            cascade: cascade,
            session: session as dynamic,
          ),
    );
  }

  final String? alias;

  late final ColumnRef<int> id;

  late final ColumnRef<String> email;

  late final ColumnRef<String> passwordHash;

  late final ColumnRef<String> displayName;

  late final ColumnRef<Decimal> balance;

  late final ColumnRef<DateTime> createdAt;

  late final ColumnRef<DateTime?> updatedAt;

  late final ColumnRef<DateTime?> deletedAt;

  late final ColumnRef<int> version;

  late final RelationRef<User, Post, $PostsColumns> posts;

  late final RelationRef<User, Profile, $ProfilesColumns> profile;

  List<ColumnRef<dynamic>> get all => [
    id,
    email,
    passwordHash,
    displayName,
    balance,
    createdAt,
    updatedAt,
    deletedAt,
    version,
  ];
}

final class $UsersTable extends DbTable<User, $UsersTable, $UsersColumns> {
  $UsersTable({String? alias}) : this._($UsersColumns(alias: alias));

  $UsersTable._(this.cols)
    : super(
        name: 'users',
        schema: 'public',
        alias: cols.alias,
        columns: cols.all,
      );

  @override
  final $UsersColumns cols;

  @override
  $UsersTable get self => this;

  @override
  $UsersTable as(String alias) => $UsersTable(alias: alias);
  @override
  List<RelationRef<dynamic, dynamic, dynamic>> get relations => [
    cols.posts,
    cols.profile,
  ];

  Future<User?> findByPk(int id) => where((row) => row.id.eq(id)).firstOrNull();

  Future<User> save(User entity, {bool cascade = false, OrmSession? session}) =>
      (session ?? OrmSession.current)
          .saveEntity<User, $UsersTable, $UsersColumns>(
            this,
            entity,
            toInsert: $UserInsertOf,
            toPatch: $UserPatchOf,
            primaryKeyValues: $UserPkValues,
            cascade: cascade,
            session: session,
          );

  @override
  User fromRow(Map<String, Object?> row) => User(
    id: cols.id.decode(row['id']),
    email: cols.email.decode(row['email']),
    passwordHash: cols.passwordHash.decode(row['password_hash']),
    displayName: cols.displayName.decode(row['display_name']),
    balance: cols.balance.decode(row['balance']),
    createdAt: cols.createdAt.decode(row['created_at']),
    updatedAt: cols.updatedAt.decode(row['updated_at']),
    deletedAt: cols.deletedAt.decode(row['deleted_at']),
    version: cols.version.decode(row['version']),
  );
}

final Users = $UsersTable();

UserInsert $UserInsertOf(User e) => UserInsert(
  email: e.email,
  passwordHash: e.passwordHash,
  displayName: e.displayName,
  balance: e.balance,
);
UserPatch $UserPatchOf(User e) => UserPatch(
  email: Optional.set(e.email),
  passwordHash: Optional.set(e.passwordHash),
  displayName: Optional.set(e.displayName),
  balance: Optional.set(e.balance),
);
List<Object?> $UserPkValues(User e) => <Object?>[e.id];

User $UserAttachPosts(User e, Object? value) => User(
  id: e.id,
  email: e.email,
  passwordHash: e.passwordHash,
  displayName: e.displayName,
  balance: e.balance,
  createdAt: e.createdAt,
  updatedAt: e.updatedAt,
  deletedAt: e.deletedAt,
  version: e.version,
  posts: (value as List).cast<Post>(),
  profile: e.profile,
);
Post $UserSetPostsTarget(Post e, Object? key) => Post(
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
User $UserAttachProfile(User e, Object? value) => User(
  id: e.id,
  email: e.email,
  passwordHash: e.passwordHash,
  displayName: e.displayName,
  balance: e.balance,
  createdAt: e.createdAt,
  updatedAt: e.updatedAt,
  deletedAt: e.deletedAt,
  version: e.version,
  posts: e.posts,
  profile: value as Profile?,
);
Profile $UserSetProfileTarget(Profile e, Object? key) => Profile(
  id: e.id,
  userId: key as int,
  bio: e.bio,
  createdAt: e.createdAt,
  user: e.user,
);

extension $UserRelations on User {
  Future<List<Post>> loadPosts({OrmSession? session}) async {
    final rows = await (session ?? OrmSession.current).loadRelationMany(
      this,
      Users.cols.posts,
    );
    return rows.cast<Post>();
  }

  Future<Profile?> loadProfile({OrmSession? session}) async =>
      (await (session ?? OrmSession.current).loadRelationOne(
            this,
            Users.cols.profile,
          ))
          as Profile?;
}

final class UserInsert implements InsertDto<User> {
  const UserInsert({
    required this.email,
    required this.passwordHash,
    required this.displayName,
    required this.balance,
  });

  final String email;
  final String passwordHash;
  final String displayName;
  final Decimal balance;

  @override
  Map<String, Object?> toRow() => {
    'email': email,
    'password_hash': passwordHash,
    'display_name': displayName,
    'balance': balance,
  };
}

final class UserPatch implements PatchDto<User> {
  const UserPatch({
    this.email,
    this.passwordHash,
    this.displayName,
    this.balance,
  });

  final Optional<String>? email;
  final Optional<String>? passwordHash;
  final Optional<String>? displayName;
  final Optional<Decimal>? balance;

  @override
  Map<String, Object?> toRow() {
    final row = <String, Object?>{};
    if (email != null) {
      row['email'] = email!.isNull ? null : email!.value;
    }
    if (passwordHash != null) {
      row['password_hash'] = passwordHash!.isNull ? null : passwordHash!.value;
    }
    if (displayName != null) {
      row['display_name'] = displayName!.isNull ? null : displayName!.value;
    }
    if (balance != null) {
      row['balance'] = balance!.isNull ? null : balance!.value;
    }
    return row;
  }
}

extension UserOrmJson on User {
  Map<String, Object?> toJson() {
    return <String, Object?>{
      'id': id.toString(),
      'email': email,
      'display_name': displayName,
      'balance': balance.toString(),
      'created_at': createdAt.toUtc().toIso8601String(),
      if (updatedAt != null) 'updated_at': updatedAt!.toUtc().toIso8601String(),
      if (deletedAt != null) 'deleted_at': deletedAt!.toUtc().toIso8601String(),
      'version': version,
    };
  }
}
