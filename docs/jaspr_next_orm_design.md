# jaspr_next_orm 设计 v3

> 决策：**完全自研**，不依赖 loxia。
> 数据库：**PostgreSQL 17+ 与 SQLite 3.39+**（通过 `SqlDialect` / `DatabaseDriver` 抽象）。
> API 风格：**`Users.where(...)` 类型安全 gateway**。
> 硬性要求：**业务代码不写 SQL**；**隐藏字段（密码等）默认不输出**。
> 状态：M1–M5 与 M6 核心（session / 事务 / 缓存标签 / 错误映射 / 配置期只读）已实现；剩余缺口见下方“尚未开始”。
> v1 loxia 评估：`docs/loxia_evaluation.md`。

## 实现状态（M1）

已完成：

- 注解：`@Table`、`@Id`（默认 Snowflake）、`@Column`、`@Hidden`、时间戳、`@Version`
- `build_runner` 生成：表对象、typed 列、`Insert`/`Patch`、`fromRow`、`toJson`
- PostgreSQL 驱动（连接池、错误映射）与 SQLite 驱动（单连接、WAL、文件锁）
- 单表 `where / orderBy / limit / offset / select / count / firstOrNull`
- `insert / insertAll（顺序实现）/ update / delete`（软删除）
- `orm.run` 请求级 Zone session、`orm.transaction`
- `orm.sync` 建表与补列
- 集成测试：`examples/orm_basic`（PostgreSQL 与 SQLite；共 102 个测试）

M2 已完成：

- 两表 join：`join / leftJoin / rightJoin / fullJoin / crossJoin`，支持自连接别名
- 聚合：`count / countDistinct / sum / avg / min / max` + `groupBy / having`
- `IN` 子查询、相关 `EXISTS / NOT EXISTS`
- 窗口函数：`rowNumber / rank / denseRank / lag / lead` + `.over(...)`
- `FOR UPDATE / FOR SHARE`、`DISTINCT`
- typed 投影：`select / select2 / select3 / select4`

M3 已完成：

- 多行批量插入（按参数预算切块）
- upsert / `ON CONFLICT` / `DO NOTHING`
- 乐观锁 `expectVersion` + `OrmOptimisticLockException`
- 主键游标分页 `cursorPage`（Snowflake 主键）
- 偏移分页 `paginate(page, pageSize)`（含 `total / totalPages / hasNext / hasPrevious`）

M6（最小版）已完成：

- `orm.wrap(handler)`：每个请求一个 Zone session
- `ctx.db` 扩展、`orm.services(ctx)`、`serveWithOrm(...)`
- 构建期 `JASPR_NEXT_PRERENDER_OUT` 自动只读

M4 已完成：

- 复合主键（多列 `@Id(assigned)`、命名 record `findByPk`）
- PG array（`textArray / bigintArray / uuidArray`）
- `inet`（读取走 `host(col)`）
- 范围类型（`int4range / tstzrange`，使用 postgres 包 `Range`）
- 枚举（默认存 `name` 文本列；`@Enumerated(EnumType.native)` 使用 PostgreSQL 原生 enum 类型）
- 参数类型提示（`Sql(sql, types: ...)`）解决 Range 驱动无法推断的问题

M5 已完成：

- `Migration` / `MigrationContext` 类型化迁移操作（createTable/dropTable/addColumn/dropColumn/alterColumn）
- 迁移历史表 `_nj_orm_migrations`、按版本执行、每迁移一个事务、缺失版本检测
- `Orm.migrate(dryRun)`、`migrationStatus()`、`resetDatabase()`
- `Orm.generateMigrations()`：元数据快照 diff、生成 Dart 迁移文件、生成 `migrations.g.dart` 聚合文件
- `Orm.runCli()`：`generate / migrate / status / rollback / reset`
- `jaspr_next db ...` 命令转发到应用的 `lib/db.dart`

0.1 明确不做（不常用，后续按需再评估）：自定义 `Codec` 注解、CTE / 集合运算、超过四表的 join、JSONB 路径 / 数组 / 全文谓词、通用索引/约束注解（仅提供 pgvector 的 `@VectorIndex`）、`update/delete ... returning`、多列 keyset 游标（`cursorPage` 仅支持单主键）、连接池/超时配置与查询日志。

向量（pgvector）已完成：

- `Vector` 类型（float32 量化、JSON、文本/二进制解码），`@Column.vector(dimensions:)` / `@Column(type: ColumnType.vector, dimensions:)` → `vector(n)`
- 距离表达式与排序：`l2DistanceTo`（`<->`）、`cosineDistanceTo`（`<=>`）、`innerProductDistanceTo`（`<#>`）、`l1DistanceTo`（`<+>`），任意表达式支持 `.asc()/.desc()`
- `@VectorIndex(metric, method: hnsw | ivfflat, m, efConstruction, lists)`，生成 `IndexSpec`；schema 快照与迁移 diff 支持创建/删除/重建索引
- `orm.sync()` / 迁移自动 `CREATE EXTENSION IF NOT EXISTS vector`，提供 `ctx.ensureVectorExtension()`；维度变更的 `alterColumn` 明确报错
- 事务内 `setVectorSearchOptions(efSearch, ivfflatProbes)`（`SET LOCAL`）
- 约束：v1 仅支持 `vector(n)`；HNSW/IVFFlat 向量索引最多 2000 维；暂不包含 `halfvec` / `sparsevec` / `bit`

表前缀已完成：

- `OrmConfig.tablePrefix`：逻辑表名/索引名在方言层统一加前缀，覆盖查询、join、子查询、关系与多对多中间表、CRUD/upsert、`sync`、迁移 DDL、迁移历史表、向量索引名与 `resetDatabase()`
- 实体、生成网关、schema 快照与生成迁移代码保持逻辑表名，前缀在运行期应用；已有数据库修改前缀需手工迁移
- 校验前缀不得包含引号、点号或空白字符

已补齐（M6 收口）：
- `ctx.db.transaction`：隔离级别、readOnly、嵌套 `SAVEPOINT`、可重试异常自动重试
- `OrmConfig.cacheTags` + 提交后 `revalidateTag`；回滚不失效；`ctx.db.cachedFor`
- `serveWithOrm` 自动注册 ORM services；`orm.configure(config)`
- `mapOrmErrorToHttp`：唯一键/外键/乐观锁 → 409，NOT NULL/CHECK → 400，序列化/死锁/连接/超时 → 503
- 迁移：advisory lock、checksum 校验、`rollback`、`--allow-destructive`、`MigrationContext.query`
- 诊断：`toSqlWithParams()` 隐藏列脱敏、`explain()`
- 关联查询：`Query3` / `Query4` 三表与四表 join（链式 `join/leftJoin/...`）；join 上的 `update/delete` 作用于根表（经主键子查询保留 left/window 语义、软删除与乐观锁）
- 关系：`@ManyToOne` / `@OneToMany` / `@OneToOne` / `@ManyToMany` 声明；嵌套与过滤 `include`；生成 `load<Relation>()` 懒加载；`save(entity, cascade: true)` 级联保存；`any/none/every` 关系图谓词

> 当前 `Orm.driver` 仍暴露给测试/CLI 做建库和清理；业务代码不应使用。

---

## 1. 结论先行

| 决策 | 选择 |
| --- | --- |
| 数据库 | PostgreSQL 17+ 与 SQLite 3.39+ |
| 是否支持 SQLite/MySQL | SQLite 已支持；MySQL 暂不支持 |
| 业务代码写 SQL | **不允许**；公共 API 没有 raw SQL |
| 迁移 | 元数据驱动 DDL + Dart 迁移 DSL，同样不写 SQL |
| 主键 | 单列 `int` 的 `@Id()` **默认 Snowflake** |
| 查询入口 | `Users.where((u) => ...)`、`Users.join(...)` 等生成 gateway |
| Session | 请求级 Zone session；事务内自动切换连接 |
| 隐藏字段 | `@Hidden()`：不进入 JSON、日志脱敏、错误信息不输出 |
| 包结构 | 运行时 + 独立 codegen + CLI |

一句话：

```
Users.where(...) → 类型安全 AST → SQL（PostgreSQL / SQLite）→ 驱动
                         ↑
                 不暴露任何 SQL 字符串给业务代码
```

---

## 2. 目标与非目标

### 2.1 目标

1. **不写 SQL**：过滤、join、聚合、子查询、CTE、upsert、锁、分页、迁移，全部 Dart DSL。
2. **类型安全**：列、谓词、join、投影、insert/patch 由生成代码提供编译期类型。
3. **复杂查询**：任意 join、子查询、`EXISTS`、聚合、`GROUP BY/HAVING`、窗口、CTE、集合运算、`FOR UPDATE`。
4. **写入与并发**：批量插入、upsert、`RETURNING`、乐观锁、悲观锁、事务隔离、序列化冲突重试。
5. **精确类型**：`numeric/decimal`、`bigint`、`date/time/timestamptz`、PG array/range/inet、JSONB、自定义 codec。
6. **复合主键**：多列 `@Id`，生成的复合 key 与 `findByPk`。
7. **默认 Snowflake**：单列 `int` 主键零配置；插入前生成；JSON 输出字符串避免 JS 精度丢失。
8. **隐藏字段**：密码、token、内部标记不进入 `toJson()`，不出现在日志/错误里。
9. **jaspr_next 原生**：`ctx.db`、请求级 session、缓存标签失效、错误映射、构建期只读。
10. **可测试**：Postgres 集成测试、SQL 编译 golden test、生成代码 golden test。

### 2.2 非目标（0.1）

- 不做 MySQL。
- 不做读写分离、多租户路由、分库分表、分布式事务。
- 不做 Identity Map、懒加载代理、跨请求一级缓存。
- 不做 ActiveRecord 隐式 flush。
- 不做 Web Studio。
- 不做数据库反向生成实体。
- 不开放 raw SQL 逃生口（如果 DSL 缺能力，补 DSL，而不是让业务写 SQL）。

---

## 3. 包布局与依赖

```text
packages/
  jaspr_next_orm/
    lib/
      jaspr_next_orm.dart
      orm.dart                 # 实体文件用的注解/基础类型
      jaspr_next.dart          # RequestContext / middleware / 缓存
      src/
        annotations/
        metadata/              # Table、Column、Relation、Index、Check
        sql/                   # AST、表达式、SELECT/INSERT/UPDATE/DELETE
        dialect/               # PostgresDialect
        driver/                # postgres 驱动
        runtime/               # Orm、OrmSession、Transaction、Snowflake、错误
        types/                 # Decimal、array、range、inet、codec
        schema/                # DDL DSL、diff、migration runner
        jaspr_next/
    test/
  jaspr_next_orm_codegen/      # build_runner 生成器
  jaspr_next_orm_cli/          # jaspr_next orm 命令
  jaspr_next_orm_test/         # 测试辅助
```

运行时依赖：

```yaml
environment:
  sdk: '>=3.8.0 <4.0.0'
dependencies:
  postgres: ^3.7.0
  decimal: ^3.0.0
  uuid: ^4.5.0
  collection: ^1.19.0
  meta: ^1.16.0
  jaspr_next:
    path: ../jaspr_next
```

生成器依赖：

```yaml
dependencies:
  analyzer: '>=13.0.0 <15.0.0'
  build: ^4.0.0
  source_gen: ^4.2.0
  code_builder: ^4.13.0
  dart_style: ^3.1.0
```

> 方言层通过 `SqlDialect` 隔离：PostgreSQL 使用 `$n`，SQLite 使用 `?`；MySQL 的反引号等差异不在当前范围内。

---

## 4. 实体与隐藏字段

### 4.1 标注

| 注解 | 作用 |
| --- | --- |
| `@Table(name, schema)` | 声明表 |
| `@Id({strategy})` | 主键；`int` 默认 Snowflake |
| `@SnowflakeId()` | `@Id(strategy: IdStrategy.snowflake)` |
| `@Column({...})` | 普通列 |
| `@Hidden()` | 不进入 JSON；日志脱敏；错误不输出 |
| `@CreatedAt / @UpdatedAt / @DeletedAt` | 时间戳 / 软删除 |
| `@Version()` | 乐观锁 |
| `@Index / @Unique / @Check` | 索引 / 唯一 / 检查约束 |
| `@ManyToOne / @OneToMany / @OneToOne / @ManyToMany` | 关系 |
| `@Enumerated` / `@ConvertWith` / `@JsonColumn` | 枚举 / 自定义 codec / JSONB |

### 4.2 示例

```dart
// lib/models/user.dart
import 'package:jaspr_next_orm/orm.dart';
import 'package:decimal/decimal.dart';

part 'user.g.dart';

@Table('users', schema: 'public')
class User {
  const User({
    required this.id,
    required this.email,
    required this.displayName,
    required this.balance,
    required this.createdAt,
    this.updatedAt,
    this.deletedAt,
    this.version = 0,
    this.posts = const [],
  });

  @Id() // 单列 int => Snowflake
  final int id;

  @Column(unique: true, length: 320)
  final String email;

  @Hidden()
  @Column(length: 255)
  final String passwordHash;

  @Column(length: 120)
  final String displayName;

  @Column.numeric(precision: 12, scale: 2)
  final Decimal balance;

  @CreatedAt()
  final DateTime createdAt;

  @UpdatedAt()
  final DateTime? updatedAt;

  @DeletedAt()
  final DateTime? deletedAt;

  @Version()
  final int version;

  @OneToMany(mappedBy: 'author')
  final List<Post> posts;
}
```

### 4.3 `@Hidden` 的语义

`@Hidden()` 默认：

1. **不进入 `toJson()`**：生成的 JSON 只有 `id / email / displayName / balance / ...`，没有 `passwordHash`。
2. **不进入嵌套序列化**：关系对象如果被显式序列化，内部的隐藏字段同样被跳过。
3. **日志脱敏**：查询日志里该列的参数显示为 `***`。
4. **错误脱敏**：唯一键/Check 错误不会回显隐藏列的值。
5. **不提供公共 opt-out**：没有 `toJson(includeHidden: true)`；内部任务直接读字段，不通过 JSON。

仍然允许：

- 查询：`Users.where((u) => u.passwordHash.eq(hash))`；
- 服务端读取：`user.passwordHash`；
- 写入：`UserInsert(passwordHash: hash, ...)`；
- 迁移：列正常建表。

建议配合：

```dart
// 注册时显式构造，不从请求 JSON 批量绑定
final user = await Users.insert(UserInsert(
  email: body.requireString('email'),
  passwordHash: hash(body.requireString('password')),
  displayName: body.requireString('displayName'),
  balance: Decimal.zero,
));
```

如果后续需要防 mass-assignment，可加 `@Hidden(writable: false)`，让生成的 `Insert/Patch.fromJson` 跳过该字段；0.1 先不做，因为 jaspr_next 本身没有自动 JSON→DTO 绑定。

### 4.4 JSON 规则

```dart
user.toJson();
// {
//   "id": "9007199254740993",   // Snowflake 输出字符串
//   "email": "a@x.com",
//   "displayName": "Alex",
//   "balance": "12.50",          // Decimal 输出字符串
//   "createdAt": "2026-12-17T08:00:00.000Z",
//   "version": 0
// }
// passwordHash 永远不出现
```

- 关系字段默认**不**进入 `toJson()`，避免循环引用和隐藏字段间接泄漏；需要嵌套输出时显式 `select` 投影或用生成的 DTO。
- `fromJson()` 只接受非隐藏字段；隐藏字段只能由服务端代码显式构造。
- Snowflake ID 输出字符串；`fromJson()` 同时接受 `int` 和 `String`。

---

## 5. 代码生成

### 5.1 生成内容

每个 `@Table` 生成：

1. `$UsersTable`：表元数据 + typed 列；
2. `Users`：全局 gateway（`Users.where(...)`）；
3. `UserInsert` / `UserPatch`；
4. `fromRow / toRow / toJson / fromJson`；
5. `Relation` 字段；
6. 枚举、Decimal、数组、范围、JSON 的 codec；
7. 可选 projection 类。

### 5.2 生成的表对象

```dart
final class $UsersTable extends Table<User, $UsersTable> {
  $UsersTable({String? alias}) : super('users', schema: 'public', alias: alias) {
    id = column<int>('id', SqlType.bigint, hidden: false);
    email = column<String>('email', SqlType.varchar(320));
    passwordHash = column<String>('password_hash', SqlType.varchar(255), hidden: true);
    displayName = column<String>('display_name', SqlType.varchar(120));
    balance = column<Decimal>('balance', SqlType.numeric(12, 2));
    createdAt = column<DateTime>('created_at', SqlType.timestamptz);
    updatedAt = column<DateTime?>('updated_at', SqlType.timestamptz);
    deletedAt = column<DateTime?>('deleted_at', SqlType.timestamptz);
    version = column<int>('version', SqlType.integer);
    posts = hasMany(Posts, localColumn: id, foreignColumn: Posts.authorId);
  }

  late final ColumnRef<int> id;
  late final ColumnRef<String> email;
  late final ColumnRef<String> passwordHash; // hidden，但仍可查询
  late final ColumnRef<String> displayName;
  late final ColumnRef<Decimal> balance;
  late final ColumnRef<DateTime> createdAt;
  late final ColumnRef<DateTime?> updatedAt;
  late final ColumnRef<DateTime?> deletedAt;
  late final ColumnRef<int> version;
  late final Relation<User, List<Post>> posts;

  @override
  $UsersTable get self => Users;

  @override
  $UsersTable as(String alias) => $UsersTable(alias: alias);
}

final Users = $UsersTable();
```

### 5.3 生成 JSON

```dart
Map<String, Object?> userToJson(User u) => {
  'id': u.id.toString(),          // Snowflake -> string
  'email': u.email,
  'display_name': u.displayName,
  'balance': u.balance.toString(),
  'created_at': u.createdAt.toUtc().toIso8601String(),
  if (u.updatedAt != null) 'updated_at': u.updatedAt!.toUtc().toIso8601String(),
  'version': u.version,
  // password_hash 不生成
};
```

生成器规则：

- 任何 `hidden: true` 的列不进入 `toJson`；
- 关联对象不默认递归；
- `toRow()` 包含所有列（数据库需要）；
- `fromRow()` 解码所有列；
- 生成器对 `@Hidden` 字段在日志/错误格式化中输出 `***`。

---

## 6. 查询 DSL（不写 SQL）

### 6.1 基础

```dart
final users = await Users.where((u) =>
    u.email.ilike('%@example.com') &
    u.deletedAt.isNull() &
    u.version.gte(1)
).toList();
```

支持：

- 比较：`eq / ne / gt / gte / lt / lte`
- 集合：`inList / notIn / inSubquery / notInSubquery`
- 范围：`between / notBetween`
- 文本：`like / ilike / startsWith / endsWith / contains`
- 空值：`isNull / isNotNull`
- 逻辑：`& / | / ~`
- 列比较：`u.id.eq(p.authorId)`
- 数组：`u.tags.contains('dart')`、`u.tags.overlaps(['dart'])`
- JSONB：`u.metadata.path('theme').eq('dark')`
- 全文：`u.title.matchTsQuery('dart & orm')`

**没有 `raw()`**。DSL 缺什么，就补 DSL。

### 6.2 选择与投影

```dart
// 完整实体
final posts = await Posts.where((p) => p.published.eq(true)).toList();

// 单列
final emails = await Users.select((u) => u.email).toList(); // List<String>

// 多列（位置记录）
final rows = await Users.select2((u) => (u.id, u.email)).toList();
// List<(int, String)>

// 聚合
final stats = await Posts
    .select3((p) => (p.authorId, count(p.id), avg(p.views)))
    .groupBy((p) => [p.authorId])
    .having((p) => count(p.id).gt(10))
    .toList();
// List<(int, int, double?)>
```

> `select` 不会自动把隐藏列排除；隐藏只影响 JSON/日志。需要公开投影时显式选择需要的列：
> `Users.select3((u) => (u.id, u.email, u.displayName))`。

### 6.3 Join

```dart
final rows = await Users
    .join(Posts, on: (u, p) => u.id.eq(p.authorId))
    .where((u, p) => u.email.ilike('%@example.com') & p.published.eq(true))
    .select2((u, p) => (u, p.title))
    .toList();
```

- 支持 `join / leftJoin / rightJoin / fullJoin / crossJoin`；
- `Query2 / Query3 / Query4` 泛型保证 `(u, p)` 上列的类型；
- 自连接：

```dart
final manager = Users.as('manager');
final rows = await Users
    .join(manager, on: (u, m) => u.managerId.eq(m.id))
    .select2((u, m) => (u.displayName, m.displayName))
    .toList();
```

### 6.4 子查询 / EXISTS

```dart
final activeUserIds = Users
    .select((u) => u.id)
    .where((u) => u.deletedAt.isNull());

final posts = await Posts
    .where((p) => p.authorId.inSubquery(activeUserIds))
    .toList();

final usersWithPosts = await Users
    .where((u) => exists(Posts.where((p) => p.authorId.eq(u.id))))
    .toList();
```

### 6.5 聚合 / 窗口 / CTE

```dart
// 聚合 + group/having
final rows = await Posts
    .select3((p) => (p.authorId, count(p.id), max(p.createdAt)))
    .groupBy((p) => [p.authorId])
    .having((p) => count(p.id).gte(5))
    .orderBy((p) => count(p.id).desc())
    .toList();

// 窗口
final ranked = await Posts
    .select3((p) => (
      p.id,
      rowNumber().over(partitionBy: [p.authorId], orderBy: [p.createdAt.desc()]),
      sum(p.views).over(partitionBy: [p.authorId]),
    ))
    .toList();

// CTE
final recent = db.withCte(
  'recent_posts',
  Posts.where((p) => p.createdAt.gte(cutoff)).select((p) => p.authorId),
);
final rows = await Users
    .where((u) => u.id.inSubquery(recent))
    .toList();
```

集合运算：`union / unionAll / intersect / except`。

### 6.6 行锁

```dart
await db.transaction((tx) async {
  final user = await Users
      .where((u) => u.id.eq(id))
      .forUpdate(skipLocked: true)
      .firstOrNull();
});
```

### 6.7 诊断

```dart
final q = Posts.where((p) => p.published.eq(true)).orderBy((p) => p.id.desc());

print(q.toSql());
// SELECT ... FROM "posts" WHERE "published" = $1 ORDER BY "id" DESC
// params: [true]  （隐藏列参数会脱敏）

print(await q.explain());
```

`toSql()` / `explain()` 面向调试和日志，业务逻辑不得依赖 SQL 字符串。

---

## 7. 写入与并发

### 7.1 插入

```dart
final user = await Users.insert(UserInsert(
  email: 'a@x.com',
  passwordHash: hash('secret'),
  displayName: 'Alex',
  balance: Decimal.parse('0.00'),
));
// user.id 是 Snowflake

final users = await Users.insertAll([...], batchSize: 500);
```

- Snowflake 在 SQL 前生成；
- 多行 `VALUES`，按 Postgres 参数上限切块；
- `insert` 返回完整实体（`RETURNING *`）。

### 7.2 Upsert

```dart
final users = await Users.upsert(
  [UserInsert(email: 'a@x.com', ...)],
  conflict: (u) => [u.email],
  update: (excluded, current) => UserPatch(
    displayName: Optional.set(excluded.displayName),
    balance: Optional.set(excluded.balance),
  ),
);
```

- Postgres 原生 `ON CONFLICT ... DO UPDATE SET ... RETURNING *`；
- `doNothing` 可用；
- 冲突目标必须是主键或唯一约束。

### 7.3 更新 / 删除

```dart
final updated = await Users
    .where((u) => u.id.eq(id))
    .update(UserPatch(displayName: Optional.set('New')))
    .returningEntity()
    .oneOrNull();

final deleted = await Users
    .where((u) => u.id.eq(id))
    .delete()
    .returning((u) => u.id)
    .toList();
```

- `UserPatch` 用 `Optional<T>` 区分“未设置”和“设为 null”；
- 批量 update/delete 默认必须有 `where`；显式 `.allowAllRows()` 才能全表；
- 软删除表默认加 `deleted_at IS NULL`；`.withDeleted()` / `.onlyDeleted()` / `.hardDelete()`。

### 7.4 乐观锁

```dart
final user = await Users
    .where((u) => u.id.eq(id))
    .expectVersion(version)
    .update(UserPatch(displayName: Optional.set('New')))
    .returningEntity()
    .oneOrThrow(); // 0 行 => OrmOptimisticLockException
```

- `@Version` 自动 `SET version = version + 1`；
- `expectVersion` 自动加 `version = $n`；
- 0 行抛 `OrmOptimisticLockException`（映射 409）。

### 7.5 游标分页

```dart
final page = await Posts
    .orderBy((p) => p.createdAt.desc())
    .orderBy((p) => p.id.desc())
    .cursorPage(limit: 20);

final next = await Posts
    .orderBy((p) => p.createdAt.desc())
    .orderBy((p) => p.id.desc())
    .cursorPage(limit: 20, after: page.nextCursor);
```

- Cursor = 排序列值 + 主键，Base64 URL-safe JSON；
- 生成多列 keyset 条件；
- 排序列必须非空；主键作 tie-breaker；
- `Page<T> { items, nextCursor, hasMore }`。

### 7.5.1 偏移分页

```dart
final page = await Posts
    .where((p) => p.published.eq(true))
    .orderBy((p) => p.createdAt.desc())
    .paginate(page: 1, pageSize: 20);

final next = await Posts.all().paginate(page: 2, pageSize: 20);
```

- `page` 从 1 开始，`pageSize > 0`；
- 返回 `OffsetPage<T> { items, page, pageSize, total, totalPages, hasNext, hasPrevious }`；
- 先执行 `COUNT(*)`，再以 `LIMIT pageSize OFFSET (page - 1) * pageSize` 取当前页；
- 查询上的 `limit(...)` / `offset(...)` 在分页期间被忽略，结束后恢复；
- 越界页返回空 `items`，`total` 仍为符合条件的总行数；
- 需要稳定顺序时请显式 `orderBy(...)`。

### 7.6 事务

```dart
final result = await db.transaction((tx) async {
  final user = await tx.insert(Users, UserInsert(...));
  await tx.insert(Posts, PostInsert(authorId: user.id, ...));
  return user;
}, isolation: Isolation.serializable, retry: true);
```

- 事务内所有 `Users.where(...)` / `tx.insert(...)` 自动使用同一连接（Zone 绑定）；
- 嵌套用 `SAVEPOINT`；
- 支持 `readOnly`、隔离级别、语句超时；
- 序列化失败/死锁可重试整个回调（默认 3 次，指数退避）；
- 提交后才触发缓存失效。

---

## 8. 类型系统（PostgreSQL）

### 8.1 映射

| Dart | PostgreSQL | 说明 |
| --- | --- | --- |
| `bool` | `boolean` | |
| `int` | `bigint` | Snowflake |
| `double` | `double precision` | |
| `Decimal` | `numeric(p,s)` | `package:decimal` |
| `String` | `text / varchar(n)` | |
| `DateTime` | `timestamptz` | 统一 UTC |
| `Uint8List` | `bytea` | |
| `String` + `@Uuid` | `uuid` | |
| `Map/List` + `@JsonColumn` | `jsonb` | 可选 typed codec |
| `List<T>` + `@Column(type: arrayOf(...))` | `T[]` | PG array |
| `PgRange<T>` | `int4range / tsrange / ...` | 范围 |
| `String` + `@Column(type: inet)` | `inet` | 后续 `InetAddress` |

### 8.2 Decimal

```dart
@Column.numeric(precision: 12, scale: 2)
final Decimal balance;
```

- 不使用 `double`；
- JSON 输出字符串；
- 支持 `sum/avg` 聚合；
- 精度/标度写入 DDL。

### 8.3 数组 / 范围 / INET

```dart
@Column(type: SqlType.textArray)
final List<String> tags;

@Column(type: SqlType.int4Range)
final PgRange<int> ageRange;

@Column(type: SqlType.inet)
final String ip;
```

- `List<String>` 默认不是数组，必须显式 `textArray`，避免和 JSONB 混淆；
- `PgRange<T>` 提供 `contains / overlaps / adjacent`；
- 数组支持 `contains / overlaps / any / all` 谓词。

### 8.4 JSONB / 枚举 / 自定义 codec

```dart
@JsonColumn()
final Map<String, Object?> metadata;

@Enumerated(EnumType.name)
@Column()
final Role role;

@ConvertWith(MoneyCodec())
final Money price;
```

```dart
abstract interface class Codec<T> {
  SqlType get sqlType;
  Object? encode(T value);
  T decode(Object? value);
}
```

### 8.5 复合主键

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
```

- `OrderItems.findByPk((orderId: 1, lineNo: 2))`；
- 复合主键不允许 Snowflake / autoIncrement；
- 多列关系后置。

---

## 9. Snowflake ID

### 9.1 位布局

```
0 | 41 bit timestamp(ms) | 10 bit nodeId | 12 bit sequence
```

- epoch 默认 `2024-01-01T00:00:00Z`；
- 单节点每毫秒 4096 个；
- 单调递增，可做游标 tie-breaker；
- 64 位有符号整数，Postgres `bigint`。

### 9.2 配置

```dart
OrmConfig(
  database: PostgresDatabase(url),
  tables: [Users, Posts],
  snowflake: const SnowflakeConfig(
    nodeId: 1,
    epoch: '2024-01-01T00:00:00Z',
    clockBackoff: ClockBackoff.throwError,
  ),
);
```

- `NJ_ORM_NODE_ID` 优先；
- 开发默认 0 并 warning；
- 生产（`debug: false`）未设置直接失败；
- 多实例必须使用不同 nodeId。

### 9.3 JSON 精度

- Snowflake 超过 JS `2^53`；
- `toJson()` 输出字符串；
- `fromJson()` 接受 `int` / `String`；
- API 入参用生成的 `parseId` 或 `int` 解析。

### 9.4 插入协作

- `insert` / `insertAll` 在 SQL 前生成 ID；
- 级联插入父 ID 已可用；
- 复合主键不能用 Snowflake。

---

## 10. 驱动与执行（PostgreSQL / SQLite）

### 10.1 驱动

```dart
final class PostgresDatabase {
  const PostgresDatabase(this.url, {this.maxConnections = 10});
  final String url;
  final int maxConnections;
}
```

- `package:postgres` 的 `Pool`；
- `$1` 占位符；
- 双引号标识符；
- `RETURNING *`、`ON CONFLICT`、`FOR UPDATE`；
- 原生 array / range / inet / jsonb / numeric / uuid / timestamptz；
- 事务从池中固定连接；
- 语句超时、连接超时、慢查询日志。

SQLite 驱动（`SqliteDriver`）：

- `package:sqlite3` 单连接；WAL、`busy_timeout`、`foreign_keys`、`case_sensitive_like`；
- 参数归一化：`bool` → 0/1，`DateTime` → UTC epoch 毫秒，数组/Map → JSON 文本，`Uint8List` → BLOB；
- 事务串行化：`BEGIN IMMEDIATE`（写）/`BEGIN`（只读），嵌套 `SAVEPOINT`；
- 迁移锁：文件旁 `<db>.migrate.lock` 的 OS 文件锁（跨进程），内存库用进程内队列；
- 类型映射：`INTEGER` / `REAL` / `NUMERIC` / `TEXT` / `BLOB`；native enum → `TEXT + CHECK`；
- 不支持：pgvector、range、`FOR UPDATE`、`EXPLAIN ANALYZE`、`ALTER COLUMN TYPE`、非 `public`/`main` schema；在 `open()` 时抛 `OrmUnsupportedFeature`。

### 10.2 执行器职责

- 参数绑定与结果解码；
- 隐藏列参数脱敏；
- 记录写入表集合，供缓存失效；
- 异常归一化；
- 每请求查询数/事务数统计；
- `EXPLAIN`。

### 10.3 错误映射

| 情况 | PG 错误码 | 异常 | HTTP |
| --- | --- | --- | --- |
| 唯一键冲突 | `23505` | `OrmUniqueViolation` | 409 |
| 外键冲突 | `23503` | `OrmForeignKeyViolation` | 409 |
| 非空 | `23502` | `OrmNotNullViolation` | 400 |
| CHECK | `23514` | `OrmCheckViolation` | 400 |
| 序列化失败 | `40001` | `OrmSerializationFailure` | 503（可重试） |
| 死锁 | `40P01` | `OrmDeadlock` | 503（可重试） |
| 连接 | `08xxx` | `OrmConnectionError` | 503 |
| 超时 | `57014` | `OrmTimeout` | 503 |

原始异常保留在 `cause`，生产错误消息不回显隐藏字段。

---

## 11. 迁移（同样不写 SQL）

### 11.1 元数据驱动

`TableMeta` 直接生成：

- `CREATE TABLE`、列类型、NOT NULL、DEFAULT、PK、UNIQUE、CHECK；
- 索引、复合唯一约束；
- 外键、`ON DELETE/UPDATE`；
- Postgres enum 类型（`@Enumerated(EnumType.native)`，随 `sync` / 迁移自动 `CREATE TYPE` / `DROP TYPE`）。

业务代码不出现 SQL 字符串。

### 11.2 开发期 `sync`

```dart
await orm.sync(); // 对比 information_schema 与 metadata，自动执行 DDL
```

- 仅 `debug` 模式；
- 生产禁用。

### 11.3 版本化迁移（Dart DSL）

```dart
final class AddUserBalance extends Migration {
  const AddUserBalance() : super(version: 202612170001);

  @override
  Future<void> up(MigrationContext ctx) async {
    await ctx.addColumn(Users.balance);
    await ctx.createIndex(Users, on: [Users.email], unique: true);
  }

  @override
  Future<void> down(MigrationContext ctx) async {
    await ctx.dropColumn(Users.balance);
  }
}
```

- 数据迁移也用 ORM DSL：`ctx.query(Users).where(...).update(...)`；
- `_nj_orm_migrations(version, name, checksum, applied_at)`；
- 每个迁移一个事务；
- advisory lock 防止多实例并发迁移；
- 校验缺失版本/checksum；
- CLI：`jaspr_next orm generate / migrate / status / reset / seed`；
- baseline：从空 schema 生成第一份迁移。

### 11.4 迁移安全

- 删除表/列、改类型默认需要 `--allow-destructive`；
- 生产 `autoMigrate: false`；
- 生成的迁移必须提交和 review。

---

## 12. jaspr_next 集成

### 12.1 请求级 Session

```dart
final handler = createJasprNextHandler(config: config, manifest: manifest);
final wrapped = orm.wrap(handler); // 每请求创建 session，runZoned 绑定
```

`OrmSession.current` 从 Zone 读取；`Users.where(...)` 默认使用当前 session。

### 12.2 使用

```dart
// page / api / action
final posts = await Posts.where((p) => p.published.eq(true))
    .orderBy((p) => p.createdAt.desc())
    .limit(20)
    .toList();

// 显式 session（测试/工具）
final posts = await Posts.where(...).toList(session: ctx.db);

// 事务；回调内 Users.where(...) 自动用 tx 连接
final user = await ctx.db.transaction((tx) async {
  return tx.insert(Users, UserInsert(...));
});
```

### 12.3 缓存联动

- 写操作 AST 知道目标表，`OrmSession` 记录写入表；
- 提交后按 `OrmConfig.cacheTags: {Users: {'users'}}` 调用 `revalidateTag`；
- 回滚不失效；
- 事务内 `cachedFor` 抛错。

```dart
final posts = await ctx.db.cachedFor<Post>(
  'posts:latest',
  () => Posts.where((p) => p.published.eq(true)).limit(20).toList(),
  ttl: const Duration(seconds: 30),
);
```

### 12.4 构建期只读

`JASPR_NEXT_PRERENDER_OUT` 存在时 session 只读；任何写操作抛 `OrmReadOnlyException`。

### 12.5 生命周期

`Orm.open()` 在 `bin/server.dart`；`serveWithOrm` 监听信号，关闭 server 后 `orm.close()`。

---

## 13. 测试

- **SQL golden**：每个谓词/join/聚合/窗口/CTE/upsert 的 SQL 与参数；
- **生成代码 golden**：实体 → 生成文件；编译期错误；
- **Snowflake**：位布局/单调性/序列溢出/时钟回拨；
- **隐藏字段**：
  - `toJson()` 不含 `passwordHash`；
  - 嵌套/投影不泄漏；
  - 日志和错误消息脱敏；
- **集成**：真实 PostgreSQL（`TEST_DATABASE_URL`），每个测试事务回滚；
- **并发**：乐观锁冲突、`FOR UPDATE`、序列化重试；
- **jaspr_next e2e**：页面/API/action + `jaspr_next_test`；
- **性能**：insert/batch/join/upsert 对比裸 driver。

> 集成测试同时覆盖 PostgreSQL 与 SQLite：PostgreSQL 使用 `TEST_DATABASE_URL`（CI 启动 Postgres service），SQLite 使用内存库/临时文件，可单独运行 `dart test test/sqlite`。

---

## 14. 里程碑

| 阶段 | 内容 | 验收 |
| --- | --- | --- |
| M0 | 本设计 | 确认 API/隐藏字段/Postgres-only |
| M1 | 注解 + codegen 骨架 + Table/Column + Postgres 驱动 + Snowflake + `sync` + 基础 CRUD + `@Hidden` JSON | 一个 `User` 表跑通 CRUD，密码不出现在 JSON |
| M2 | 查询 DSL：谓词、join、子查询、EXISTS、聚合、group/having、窗口、CTE、锁、投影 | SQL golden + PG 集成测试 |
| M3 | 写入并发：insertAll、upsert、returning、乐观锁、游标、事务/savepoint/重试 | 并发测试 |
| M4 | 类型：Decimal、array/range/inet、JSONB、枚举、codec、复合主键 | 类型 round-trip |
| M5 | 迁移：DDL diff、Dart 迁移 DSL、runner、CLI、baseline、advisory lock | 新库迁移 + 升级 |
| M6 | jaspr_next 集成：`orm.wrap`、`ctx.db`、缓存、错误映射、示例、文档 | e2e 全绿 |

规模预估：运行时 8–10k 行，生成器 4–5k，迁移/CLI 2–3k，测试 3–5k。

---

## 15. 风险与待确认

### 15.1 风险

1. **范围大**：自研 ORM 数月级；严格按 M1→M6 切片。
2. **DSL 完备性**：不开放 SQL 意味着任何复杂查询都必须由 DSL 表达；需要持续补谓词/表达式。
3. **生成器复杂度**：`Query2/3/4` 泛型、记录投影、codec 生成是难点。
4. **Postgres-only 测试成本**：CI 必须提供 PG；本地需要 Docker。
5. **Snowflake 运维**：nodeId 配置错误会导致重复 ID。
6. **JSON 精度**：ID 必须默认字符串，前后端统一。
7. **隐藏字段边界**：显式 `select` 仍能拿到隐藏列；文档要明确“隐藏 ≠ 加密/权限控制”，它只防输出泄漏。
8. **迁移安全**：自动 DDL 需要 review 和破坏性操作开关。

### 15.2 待确认

1. **M1 切片**：是否先做“单表 CRUD + Snowflake + `@Hidden`”，查询 DSL 放 M2？
2. **迁移时机**：M5 之前用 `sync` 开发，是否可以？
3. **隐藏字段是否需要 `writable: false`**（防 mass-assignment）也纳入 0.1？
4. **是否复用工作区 `pubvec/serinus_orm`** 的 Snowflake/typed gateway/迁移模块作为起点？

---

## 16. 公开 API 速览

```dart
// 查询
Users.where((u) => u.email.ilike('%@x.com')).toList();
Users.select2((u) => (u.id, u.email)).toList();
Users.join(Posts, on: (u, p) => u.id.eq(p.authorId)).toList();
Users.where((u) => exists(Posts.where((p) => p.authorId.eq(u.id)))).toList();
Users.select3((u) => (u.id, count(u.id), max(u.createdAt)))
    .groupBy((u) => [u.id])
    .toList();
Users.where((u) => u.id.eq(id)).forUpdate().firstOrNull();
Users.where((u) => u.id.eq(id)).cursorPage(limit: 20, after: cursor);
Users.orderBy((u) => u.id.desc()).paginate(page: 1, pageSize: 20);

// 写入
await Users.insert(UserInsert(...));
await Users.insertAll([...], batchSize: 500);
await Users.upsert([...], conflict: (u) => [u.email], update: ...);
await Users.where((u) => u.id.eq(id)).update(UserPatch(...)).returningEntity().one();
await Users.where((u) => u.id.eq(id)).expectVersion(v).update(patch);
await Users.where((u) => u.id.eq(id)).delete().returning((u) => u.id).toList();

// 事务
await db.transaction((tx) async {
  final user = await tx.insert(Users, UserInsert(...));
  await tx.insert(Posts, PostInsert(authorId: user.id, ...));
}, isolation: Isolation.serializable, retry: true);

// 输出
user.toJson(); // 不含 passwordHash

// 迁移 / 工具
await orm.sync();
await orm.migrate();
```