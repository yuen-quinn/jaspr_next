// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'profile.dart';

// **************************************************************************
// OrmGenerator
// **************************************************************************

// ignore_for_file: non_constant_identifier_names
final class $ProfilesColumns {
  $ProfilesColumns({this.alias}) {
    id = ColumnRef<int>(
      name: 'id',
      sqlType: SqlType.bigint,
      tableName: 'profiles',
      schema: 'public',
      alias: alias,
      primaryKey: true,
      idStrategy: IdStrategy.snowflake,
    );
    userId = ColumnRef<int>(
      name: 'user_id',
      sqlType: SqlType.bigint,
      tableName: 'profiles',
      schema: 'public',
      alias: alias,
      unique: true,
    );
    bio = ColumnRef<String>(
      name: 'bio',
      sqlType: SqlType.text,
      tableName: 'profiles',
      schema: 'public',
      alias: alias,
    );
    createdAt = ColumnRef<DateTime>(
      name: 'created_at',
      sqlType: SqlType.timestamptz,
      tableName: 'profiles',
      schema: 'public',
      alias: alias,
      createdAt: true,
    );
    user = RelationRef<Profile, User, $UsersColumns>(
      name: 'user',
      kind: RelationKind.oneToOne,
      isInverse: false,
      isMany: false,
      sourceColumn: 'user_id',
      targetColumn: 'id',
      sourceAlias: alias,
      through: null,
      throughSourceColumn: null,
      throughTargetColumn: null,
      sourceTable: () => Profiles,
      targetTable: () => Users,
      childCols: () => Users.cols,
      sourceValue: (e) => (e as Profile).userId,
      targetValue: (e) => (e as User).id,
      readValue: (e) => (e as Profile).user,
      attachValue: (e, v) => $ProfileAttachUser(e as Profile, v),
      setSourceForeignKey: (e, k) => $ProfileSetUserSource(e as Profile, k),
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

  late final ColumnRef<int> userId;

  late final ColumnRef<String> bio;

  late final ColumnRef<DateTime> createdAt;

  late final RelationRef<Profile, User, $UsersColumns> user;

  List<ColumnRef<dynamic>> get all => [id, userId, bio, createdAt];
}

final class $ProfilesTable
    extends DbTable<Profile, $ProfilesTable, $ProfilesColumns> {
  $ProfilesTable({String? alias}) : this._($ProfilesColumns(alias: alias));

  $ProfilesTable._(this.cols)
    : super(
        name: 'profiles',
        schema: 'public',
        alias: cols.alias,
        columns: cols.all,
      );

  @override
  final $ProfilesColumns cols;

  @override
  $ProfilesTable get self => this;

  @override
  $ProfilesTable as(String alias) => $ProfilesTable(alias: alias);
  @override
  List<RelationRef<dynamic, dynamic, dynamic>> get relations => [cols.user];

  Future<Profile?> findByPk(int id) =>
      where((row) => row.id.eq(id)).firstOrNull();

  Future<Profile> save(
    Profile entity, {
    bool cascade = false,
    OrmSession? session,
  }) => (session ?? OrmSession.current)
      .saveEntity<Profile, $ProfilesTable, $ProfilesColumns>(
        this,
        entity,
        toInsert: $ProfileInsertOf,
        toPatch: $ProfilePatchOf,
        primaryKeyValues: $ProfilePkValues,
        cascade: cascade,
        session: session,
      );

  @override
  Profile fromRow(Map<String, Object?> row) => Profile(
    id: cols.id.decode(row['id']),
    userId: cols.userId.decode(row['user_id']),
    bio: cols.bio.decode(row['bio']),
    createdAt: cols.createdAt.decode(row['created_at']),
  );
}

final Profiles = $ProfilesTable();

ProfileInsert $ProfileInsertOf(Profile e) =>
    ProfileInsert(userId: e.userId, bio: e.bio);
ProfilePatch $ProfilePatchOf(Profile e) =>
    ProfilePatch(userId: Optional.set(e.userId), bio: Optional.set(e.bio));
List<Object?> $ProfilePkValues(Profile e) => <Object?>[e.id];

Profile $ProfileAttachUser(Profile e, Object? value) => Profile(
  id: e.id,
  userId: e.userId,
  bio: e.bio,
  createdAt: e.createdAt,
  user: value as User?,
);
Profile $ProfileSetUserSource(Profile e, Object? key) => Profile(
  id: e.id,
  userId: key as int,
  bio: e.bio,
  createdAt: e.createdAt,
  user: e.user,
);

extension $ProfileRelations on Profile {
  Future<User?> loadUser({OrmSession? session}) async =>
      (await (session ?? OrmSession.current).loadRelationOne(
            this,
            Profiles.cols.user,
          ))
          as User?;
}

final class ProfileInsert implements InsertDto<Profile> {
  const ProfileInsert({required this.userId, required this.bio});

  final int userId;
  final String bio;

  @override
  Map<String, Object?> toRow() => {'user_id': userId, 'bio': bio};
}

final class ProfilePatch implements PatchDto<Profile> {
  const ProfilePatch({this.userId, this.bio});

  final Optional<int>? userId;
  final Optional<String>? bio;

  @override
  Map<String, Object?> toRow() {
    final row = <String, Object?>{};
    if (userId != null) {
      row['user_id'] = userId!.isNull ? null : userId!.value;
    }
    if (bio != null) {
      row['bio'] = bio!.isNull ? null : bio!.value;
    }
    return row;
  }
}

extension ProfileOrmJson on Profile {
  Map<String, Object?> toJson() {
    return <String, Object?>{
      'id': id.toString(),
      'user_id': userId,
      'bio': bio,
      'created_at': createdAt.toUtc().toIso8601String(),
    };
  }
}
