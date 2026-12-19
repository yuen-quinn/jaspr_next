# jaspr_next_orm

Type-safe PostgreSQL and SQLite ORM for jaspr_next. **Application code never writes SQL.**

Current slice: **M1–M5 + M6 core**:

- single-table CRUD, Snowflake default ids, `@Hidden`, `sync` (debug only), request-scoped sessions
- typed two- to four-table joins (`join/leftJoin/...` chained), aggregates (`count/sum/avg/min/max`), `group by/having`
- joined `UPDATE` / `DELETE` targeting the root table (join filters, soft delete, optimistic lock)
- `IN` subqueries, correlated `EXISTS`
- window functions (`rowNumber`, `rank`, `lag`...)
- `FOR UPDATE / FOR SHARE` (PostgreSQL)
- typed projections (`select`, `select2`, `select3`, `select4`)
- batch insert, upsert, optimistic locking, cursor and offset pagination
- jaspr_next `ctx.db`, `ctx.db.transaction` (isolation / read-only / savepoints / retry),
  `ctx.db.cachedFor`, `cacheTags` invalidation after commit, `orm.configure`, `orm.serveWithOrm`
- ORM-to-HTTP error mapping (`mapOrmErrorToHttp`) for API routes, actions and pages
- composite primary keys, arrays / `inet` / ranges, enums (text and native PostgreSQL enum types;
  SQLite stores arrays as JSON text, `inet` as text, and native enums as text + CHECK)
- pgvector (PostgreSQL only): `Vector` columns (`vector(n)`), distance expressions and ordering,
  HNSW/IVFFlat `@VectorIndex`, automatic extension management and schema/migration diffing
- relations: `@ManyToOne`, `@OneToMany`, `@OneToOne`, `@ManyToMany`; nested/filtered `include`,
  generated lazy loaders (`loadPosts()` / `loadAuthor()` ...), cascade save (`save(entity, cascade: true)`),
  and relation graph predicates (`any` / `none` / `every`)
- migrations: schema snapshot diff, generated Dart migrations, cross-process locked runner,
  checksum verification, destructive-operation guard, rollback, typed data migrations,
  `jaspr_next db` CLI
- diagnostics: `toSqlWithParams()` (hidden values redacted), `explain()`

Deliberately out of scope for 0.1 (uncommon; revisit only if a real app needs them):
CTE / set operations, joins deeper than four tables, JSONB path / array / full-text predicates,
custom `Codec` / `@JsonColumn` / `@Uuid` annotations, general index/constraint
annotations (only pgvector's `@VectorIndex` is provided), `update/delete ... returning`,
multi-column keyset cursors. `cursorPage` stays primary-key-only; joins cover two to four
tables. Vector support covers pgvector `vector(n)` only (`halfvec` / `sparsevec` / `bit`
are not included yet).

## Packages

| Path | Purpose |
| --- | --- |
| `packages/jaspr_next_orm` | Runtime: annotations, metadata, query DSL, PostgreSQL/SQLite drivers, sessions |
| `packages/jaspr_next_orm_codegen` | `build_runner` generator (`@Table` → table/columns/insert/patch/JSON) |
| `examples/orm_basic` | M1 fixture + PostgreSQL and SQLite integration tests |

## Entity

```dart
import 'package:jaspr_next_orm/orm.dart';

part 'user.g.dart';

@Table('users')
class User {
  const User({
    required this.id,
    required this.email,
    required this.passwordHash,
    required this.displayName,
    required this.createdAt,
    this.version = 0,
  });

  @Id() // int single-column primary key => Snowflake
  final int id;

  @Column(unique: true, length: 320)
  final String email;

  @Hidden() // never enters toJson(), redacted in logs
  @Column(length: 255)
  final String passwordHash;

  @Column(length: 120)
  final String displayName;

  @CreatedAt()
  final DateTime createdAt;

  @Version()
  final int version;
}
```

Generate with `build_runner`:

```bash
dart run build_runner build
```

Generated code provides:

- `Users` typed gateway (`Users.where(...)`, `Users.all()`, `Users.select(...)`, `Users.findByPk(...)`)
- `UserInsert` / `UserPatch`
- `User.fromRow`
- `User.toJson()` (hidden columns omitted, Snowflake ids as strings)

## Runtime

```dart
final orm = Orm(
  OrmConfig(
    database: PostgresDatabase('postgresql://user@localhost:5432/app'),
    tables: [Users],
    snowflake: const SnowflakeConfig(nodeId: 1),
  ),
);
await orm.open();
await orm.sync(); // development only

await orm.run((db) async {
  final user = await Users.insert(UserInsert(
    email: 'alex@example.com',
    passwordHash: hash('secret'),
    displayName: 'Alex',
  ));

  print(user.toJson()); // password_hash is absent

  final found = await Users.findByPk(user.id);
  final byEmail = await Users.where((u) => u.email.eq('alex@example.com'))
      .firstOrNull();

  await Users.where((u) => u.id.eq(user.id)).update(
    UserPatch(displayName: Optional.set('Alex Updated')),
  );

  await Users.where((u) => u.id.eq(user.id)).delete(); // soft delete
});
```

`Orm.run` installs a request-scoped `OrmSession` in the current `Zone`. In a
jaspr_next app, the integration layer will wrap each request with the same
mechanism so `Users.where(...)` resolves the current request session
automatically.

### SQLite

```dart
final orm = Orm(
  OrmConfig(
    database: SqliteDatabase('var/app.db'), // or SqliteDatabase.memory()
    tables: [Users, Posts],
    snowflake: const SnowflakeConfig(nodeId: 1), // only needed for Snowflake ids
    debug: true,
  ),
);
await orm.open(); // WAL, busy_timeout, foreign_keys, case_sensitive_like
await orm.sync(); // development only
```

SQLite is a first-class second dialect: single-table CRUD, joins, aggregates,
subqueries, window functions, projections, batch insert, upsert, optimistic
locking, soft delete, pagination, relations and migrations all work. SQLite
requires 3.39 or newer (`package:sqlite3` bundles a current SQLite).

| Feature | SQLite |
| --- | --- |
| CRUD, joins, aggregates, subqueries, windows, CTE-free projections | ✅ |
| Relations (`include`, lazy loading, cascade save) | ✅ |
| `insertAll`, `upsert`, `RETURNING`, optimistic lock, soft delete, pagination | ✅ |
| Migrations (`createTable`, `addColumn`, `dropColumn`, migrate/status/rollback) | ✅ |
| `alterColumn` (type/nullability change) | ❌ use add + backfill + drop |
| pgvector columns / indexes | ❌ PostgreSQL only |
| Range types (`int4range`, `tstzrange`) | ❌ PostgreSQL only |
| `FOR UPDATE` / `FOR SHARE` | ❌ |
| `EXPLAIN ANALYZE` | ❌ `explain()` uses `EXPLAIN QUERY PLAN` |
| Non-`public`/`main` schemas | ❌ |

Storage mapping: `bigint`/`integer`/`boolean`/`timestamptz`/`date` → `INTEGER`,
`double precision` → `REAL`, `numeric` → `NUMERIC`, `bytea` → `BLOB`, `text`/
`varchar`/`uuid`/`inet`/`jsonb`/arrays → `TEXT`. Dates are stored as UTC epoch
milliseconds. `varchar(n)` gets a `CHECK (length(...) <= n)`; native enums become
`TEXT` with a `CHECK (col IN (...))`. SQLite `LIKE` is made case-sensitive to
match PostgreSQL, and `ilike` uses `LOWER()` (ASCII-only; install an ICU build
for full Unicode case folding).

Transactions use one connection and are serialized. File databases use WAL and
a sidecar `.migrate.lock` for cross-process migration coordination. Keep
transactions short: long writes block other queries. `package:sqlite3` is a
synchronous API, so a long-running query blocks the Dart event loop; run heavy
analytics on PostgreSQL or in a separate isolate.

### Table prefix

```dart
final orm = Orm(
  OrmConfig(
    database: PostgresDatabase(env('DATABASE_URL')),
    tables: [Users, Posts],
    tablePrefix: 'app_',
    migrations: generatedMigrations,
  ),
);
```

With `tablePrefix`, all SQL emitted by the ORM targets `app_users`,
`app_posts`, etc. This covers CRUD, joins, subqueries, relations (including
many-to-many join tables), `sync`, migrations, migration history
(`app__nj_orm_migrations`), vector index names, and `resetDatabase()`.
Generated gateways, schema snapshots and generated migration files keep using
logical table names; the prefix is applied at runtime by the dialect. Prefixes
cannot contain quotes, dots or whitespace. Changing a prefix on an existing
database requires a manual table/index rename migration.

## Joins, aggregates and subqueries

```dart
final rows = await Users
    .join(Posts, on: (u, p) => u.id.eq(p.authorId))
    .where((u, p) => p.published.eq(true))
    .select3((u, p) => (u.email, count(p.id), sum(p.views)))
    .groupBy((u, p) => [u.email])
    .having((u, p) => count(p.id).gte(2))
    .orderBy((u, p) => count(p.id).desc())
    .toList();

final aliceIds = Users
    .select((u) => u.id)
    .where((u) => u.email.eq('alice@example.com'));

final posts = await Posts
    .where((p) => p.authorId.inSubquery(aliceIds))
    .toList();

final outer = Users.as('u');
final inner = Posts.as('p');
final active = await outer
    .where((u) => exists(inner.where((p) => p.authorId.eq(u.id))))
    .select((u) => u.email)
    .toList();

final ranked = await Posts
    .select2((p) => (
      p.title,
      rowNumber().over(
        partitionBy: [p.authorId],
        orderBy: [p.views.desc()],
      ),
    ))
    .toList();
```

## Batch, upsert, locking and cursors

```dart
await Users.insertAll([UserInsert(...), UserInsert(...)], batchSize: 500);

final rows = await Users.upsert(
  [UserInsert(email: 'a@x.com', ...)],
  conflict: (u) => [u.email],
  update: (u) => [u.displayName, u.balance],
);

await Users.where((u) => u.id.eq(id))
    .expectVersion(version)
    .update(UserPatch(displayName: Optional.set('New')));

final page = await Users.where((u) => u.deletedAt.isNull())
    .cursorPage(limit: 20);

final next = await Users.all().cursorPage(
  limit: 20,
  after: page.nextCursor,
);

final offsetPage = await Users.all()
    .orderBy((u) => u.id.desc())
    .paginate(page: 1, pageSize: 20);
// offsetPage.items / total / totalPages / hasNext / hasPrevious
```

## jaspr_next integration

```dart
import 'package:jaspr_next_orm/jaspr_next.dart';

final orm = Orm(
  OrmConfig(
    database: PostgresDatabase(env('DATABASE_URL')),
    tables: [Users, Posts],
  ),
);

Future<void> main() async {
  await orm.serveWithOrm(
    config: buildConfig(),
    manifest: buildManifest(),
  );
}
```

`serveWithOrm` wraps every request in an `OrmSession` Zone, configures ORM
services and installs the ORM-to-HTTP error mapper, so pages, API routes and
actions can use `ctx.db` and `Users.where(...)` directly. During `jaspr_next build`
(`JASPR_NEXT_PRERENDER_OUT` set) it runs prerendering inside the ORM wrapper,
closes the pool and returns `null` instead of serving. If you build the
handler yourself, pass `config: orm.configure(config)` to
`createJasprNextHandler` and wrap the handler with `orm.wrap(...)`.

```dart
// cache tags are invalidated after writes commit; rolled-back writes do not invalidate
final orm = Orm(
  OrmConfig(
    database: PostgresDatabase(env('DATABASE_URL')),
    tables: [Users, Posts],
    cacheTags: {Users: {'users'}, Posts: {'posts'}},
  ),
);

final posts = await ctx.db.cachedFor(
  'posts:latest',
  () => Posts.where((p) => p.published.eq(true)).toList(),
  ttl: const Duration(seconds: 30),
);

final user = await ctx.db.transaction(
  (tx) async {
    final created = await Users.insert(UserInsert(...), session: tx);
    await Posts.insert(PostInsert(authorId: created.id, ...), session: tx);
    return created;
  },
  isolation: Isolation.serializable,
  retry: true,
);
```

Errors map to safe HTTP responses: unique/foreign-key/optimistic-lock → 409,
not-null/check → 400, serialization/deadlock/connection/timeout → 503.

`insert` uses `RETURNING` so database defaults/triggers are reflected in the
returned entity. `OrmConfig.debug` also guards `sync()` and Snowflake node-id
validation (`NJ_ORM_NODE_ID`, required in production).

Diagnostics:

```dart
final q = Users.where((u) => u.passwordHash.eq(secret));
final preview = q.toSqlWithParams(session: ctx.db);
// preview.parameters has '***' for hidden columns
print(await q.explain(session: ctx.db));
```

```dart
final page = PageModule(
  load: (ctx) async {
    final posts = await Posts.where((p) => p.published.eq(true)).toList();
    return PostList(posts: posts);
  },
);
```

## Composite keys and database types

```dart
@Table('order_items')
class OrderItem {
  @Id(strategy: IdStrategy.assigned)
  final int orderId;

  @Id(strategy: IdStrategy.assigned)
  final int lineNo;

  @Column()
  final int quantity;
}

final item = await OrderItems.findByPk((orderId: 7, lineNo: 1));
```

```dart
@Column(type: ColumnType.textArray)
final List<String> tags;          // PostgreSQL text[]; SQLite JSON text

@Column(type: ColumnType.inet)
final String ip;                  // PostgreSQL inet (host(ip)); SQLite text

@Column(type: ColumnType.int4Range)
final Range<int> span;            // PostgreSQL only

@Column()
final Role role;                  // enum stored by name (text)

@Enumerated(EnumType.native)
final TaskStatus status;          // PostgreSQL enum type `task_status`
```

## Vectors (pgvector)

Requires the PostgreSQL `vector` extension (pgvector ≥ 0.7). `orm.sync()` and
migrations run `CREATE EXTENSION IF NOT EXISTS vector` automatically when a
table has vector columns or indexes.

```dart
@Column.vector(dimensions: 1536)
@VectorIndex(metric: VectorMetric.cosine) // HNSW by default
final Vector embedding;

// Query:
final q = Vector([/* 1536 floats */]);
final nearest = await Documents
    .where((d) => d.embedding.cosineDistanceTo(q).lt(0.2))
    .orderBy((d) => d.embedding.cosineDistanceTo(q).asc())
    .limit(10)
    .toList();

final scored = await Documents
    .orderBy((d) => d.embedding.l2DistanceTo(q).asc())
    .select2((d) => (d.id, d.embedding.l2DistanceTo(q)))
    .toList();
```

- Distances: `l2DistanceTo` (`<->`), `cosineDistanceTo` (`<=>`),
  `innerProductDistanceTo` (`<#>`), `l1DistanceTo` (`<+>`), or
  `distanceTo(v, metric: VectorMetric.cosine)`.
- Index: `@VectorIndex(name, metric, method, m, efConstruction, lists)`;
  `VectorIndexMethod.hnsw` (default) or `ivfflat`; `vector` indexes support up
  to 2000 dimensions. Schema snapshots diff indexes and generated migrations
  create/drop them.
- Tuning inside a transaction:
  `await tx.setVectorSearchOptions(efSearch: 100, ivfflatProbes: 20);`
  (`SET LOCAL`, never leaks through the pool).
- `Vector` quantizes to float32, decodes pgvector text and binary results, and
  serializes to JSON as a list of numbers.

## Joins, relations and cascade saves

Three- and four-table joins chain from `Query2`:

```dart
final rows = await Users
    .join(Posts, on: (u, p) => u.id.eq(p.authorId))
    .join(Comments, on: (u, p, c) => p.id.eq(c.postId))
    .where((u, p, c) => c.body.contains('hello'))
    .select3((u, p, c) => (u.email, p.title, c.body))
    .toList();
```

Joined `UPDATE` / `DELETE` apply to the root (left) table and use the join as a
key subquery, so outer/soft-delete filters behave like the equivalent SELECT:

```dart
await Users
    .leftJoin(Posts, on: (u, p) => u.id.eq(p.authorId))
    .where((u, p) => p.id.isNull())
    .update(UserPatch(displayName: Optional.set('No posts')));
```

Declare relations on entities (they are skipped by columns/JSON):

```dart
class User {
  // ...
  @OneToMany(mappedBy: 'author')
  final List<Post> posts;

  @OneToOne(mappedBy: 'user')
  final Profile? profile;
}

class Post {
  // ...
  @ManyToOne()
  final User? author;

  @OneToMany(mappedBy: 'post')
  final List<Comment> comments;

  @ManyToMany(through: 'post_tags')
  final List<Tag> tags;
}
```

Nested/filtered include, lazy loaders and relation predicates:

```dart
final user = await Users.where((u) => u.email.eq(email))
    .include((u) => [u.posts.where((p) => p.published.eq(true)).include((p) => [p.comments])])
    .firstOrNull();

final posts = await user!.loadPosts();       // lazy relation loader
final authors = await Posts.where((p) => p.author!.any((u) => u.id.eq(user.id))).toList();

final saved = await Users.save(draftUser, cascade: true); // persists posts/comments/profile
```

Relation fields must be constructor parameters matching their field names (with
`const []` / `null` defaults so `fromRow` can construct entities without loading
relations). `ManyToMany` requires the join table (e.g. `post_tags(post_id, tag_id)`)
to exist.

## Migrations

```dart
// lib/db.dart
import 'orm/migrations.g.dart';

final orm = Orm(
  OrmConfig(
    database: PostgresDatabase(env('DATABASE_URL')),
    tables: [Users, Posts],
    migrations: generatedMigrations,
  ),
);
```

```dart
// lib/db.dart（在 Orm 配置之后追加）
Future<void> main(List<String> args) => orm.runCli(args);
```

```bash
jaspr_next db generate   # diff metadata against .nj_orm/schema.json, write migration
jaspr_next db migrate    # apply pending migrations (--dry-run, --allow-destructive)
jaspr_next db rollback   # revert recent migrations (--steps=N, --allow-destructive)
jaspr_next db status     # show applied / pending versions
jaspr_next db reset --force
```

Generated migrations use the typed DSL (`ctx.createTable`, `ctx.addColumn`, ...);
data migrations can use `ctx.query(Users).where(...).update(...)`.
Migrations are serialized with a PostgreSQL advisory lock (or a sidecar file
lock on SQLite), checksum-verified against applied history, and destructive DDL
(`dropTable`/`dropColumn`/`alterColumn`) requires `--allow-destructive`.
SQLite cannot change a column's type or nullability in place; `alterColumn`
reports an actionable error there. `orm.sync()` remains a development helper and
throws unless `OrmConfig.debug` is true.

## Tests

Unit tests need no database:

```bash
cd packages/jaspr_next_orm
dart test
```

Integration tests use PostgreSQL (fixture) and SQLite (in-memory):

```bash
cd examples/orm_basic
dart pub get
dart run build_runner build
TEST_DATABASE_URL='postgresql://postgres@127.0.0.1:5432/orm_test' dart test
dart test test/sqlite   # SQLite only, no PostgreSQL required
```

The local M1 fixture uses `127.0.0.1:55432/nj_orm_test`.