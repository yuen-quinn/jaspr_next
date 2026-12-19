# jaspr_next 完整使用指南

jaspr_next 是一个面向 Dart + [Jaspr](https://pub.dev/packages/jaspr)（`jaspr 0.24.x`）的 Next.js 风格文件系统后端框架，构建在 `shelf` 之上。本指南覆盖从创建项目、路由约定、渲染、API、Server Actions、中间件、静态生成/ISR、缓存，到 Riverpod、Tailwind、ORM、测试和部署的完整用法。

- 仓库内运行时：`packages/jaspr_next`
- 独立中间件原语：`packages/jaspr_next_middleware`（仅依赖 `shelf`）
- 环境变量：`packages/jaspr_next_env`（Next.js 风格 `.env` 加载与 `env()` 辅助函数）
- CLI：`packages/jaspr_next_cli`（命令名 `jaspr_next`）
- 测试客户端：`packages/jaspr_next_test`
- 示例：`examples/blog`
- ORM：`packages/jaspr_next_orm`、`packages/jaspr_next_orm_codegen`、`examples/orm_basic`

---

## 目录

1. [环境要求](#1-环境要求)
2. [创建与运行项目](#2-创建与运行项目)
3. [CLI 命令速查](#3-cli-命令速查)
4. [项目结构与文件约定](#4-项目结构与文件约定)
5. [配置文件与入口](#5-配置文件与入口)
6. [页面、布局与特殊文件](#6-页面布局与特殊文件)
7. [请求上下文 RequestContext](#7-请求上下文-requestcontext)
8. [API 路由](#8-api-路由)
9. [Server Actions 与渐进增强](#9-server-actions-与渐进增强)
10. [中间件](#10-中间件)
11. [静态生成与 ISR](#11-静态生成与-isr)
12. [缓存](#12-缓存)
13. [类型化路由路径](#13-类型化路由路径)
14. [Riverpod](#14-riverpod)
15. [Tailwind](#15-tailwind)
16. [软导航与 Loading 骨架屏](#16-软导航与-loading-骨架屏)
17. [测试](#17-测试)
18. [构建与部署](#18-构建与部署)
19. [请求处理管线](#19-请求处理管线)
20. [ORM（jaspr_next_orm）](#20-ormjaspr_next_orm)
21. [国际化（i18n）](#21-国际化i18n)
22. [当前限制](#22-当前限制)

---

## 1. 环境要求

- Dart SDK：运行时与模板使用最新 Jaspr 0.24 体系，要求 **Dart 3.13+**（`sdk: ^3.13.0`）。
- 框架依赖 `jaspr_riverpod: ^0.5.0-beta-1`；脚手架依赖 `jaspr: ^0.24.0-beta.3`，需要自定义 provider 时再显式添加 `jaspr_riverpod`。
- Tailwind 构建直接调用系统 PATH 中存在独立的 `tailwindcss` CLI（不再依赖 `jaspr_tailwind` builder）。
- ORM 支持 PostgreSQL 与 SQLite；PostgreSQL 集成测试需要本地/CI 的 PostgreSQL。

---

## 2. 创建与运行项目

在 `packages/jaspr_next_cli` 目录下（或先 `dart pub global activate --source path packages/jaspr_next_cli` 全局激活）执行：

```bash
dart run jaspr_next_cli create my_app --framework-path /path/to/jaspr_next
cd my_app
dart pub get
dart test
dart run jaspr_next_cli dev
```

- 不传 `--framework-path` 时，脚手架使用 GitHub git 依赖：`https://github.com/yuen-quinn/jaspr_next.git`（`ref: main`，`path: packages/jaspr_next*`）。传 `--framework-path` 时本地开发仍使用 path 依赖，同时生成 `pubspec_overrides.docker.yaml`：Docker 构建时 Dockerfile 会把它复制为 `pubspec_overrides.yaml`，改为从框架仓库的 git remote 和生成时的分支拉取框架包（本地 path 在 Docker 构建上下文之外不可见）。
- `create` 拒绝写入非空目录，除非传入 `--force`。
- 目录名会被规范化为合法的 Dart 包名；生成失败时会报告冲突或缺失的模块变量。
- 生成内容（`create` 直接复制仓库中的 `examples/blog` 模板，并重写包名、依赖和 Docker overrides）：
  - `lib/app/` 下的路由树（`page.dart`、`layout.dart`、`loading.dart`、`error.dart`、`not_found.dart`、blog/todos 路由、`(marketing)/about/page.dart`）
  - API 路由 `lib/app/api/posts/route.dart` 与 `lib/app/api/posts/[id]/route.dart`
  - `lib/middleware.dart`：Next.js 风格中间件（`NextResponse.next/redirect`、响应头、cookie、matcher），与 `lib/app/` 同级
  - `lib/data/posts.dart` / `todos.dart`：数据访问函数；`lib/db.dart`（通过 `jaspr_next_env` 的 `env('DATABASE_URL')` 读取配置、缓存标签、`ormSession()`，同时是 `jaspr_next db ...` 的数据库 CLI 入口）
  - `lib/models/post.dart` / `todo.dart` + 预生成的 `.g.dart`、`lib/components/post_list.dart`、`lib/app/todos/actions.dart`
  - 依赖 `jaspr_next_env`、`jaspr_next_orm`、`jaspr: ^0.24.0-beta.3`，开发依赖 `jaspr_next_orm_codegen`、`build_runner`、`lints`
  - 标准 Jaspr 项目文件：`analysis_options.yaml`、`web/favicon.ico`、`web/images/logo.svg`，以及 `pubspec.yaml` 中的 `jaspr: mode: server / styles: standalone`
  - `web/styles.tw.css`、`tailwind.config.js`（扫描 `lib/`、`web/`）
  - `bin/server.dart`（通过 `orm.serveWithOrm(...)` 启动 jaspr_next 后端适配器）、`jaspr_next.config.dart`（读取 `PORT` / `JASPR_NEXT_DEBUG`）、`Dockerfile` / `.dockerignore`、`.env.example`、测试和 README
  - 预生成的 `.jaspr_next/routes.g.dart` 与 `lib/.jaspr_next/route_paths.g.dart`

运行示例应用：

```bash
cd examples/blog
# 示例使用 PostgreSQL 存储 posts / todos（DATABASE_URL 或 TEST_DATABASE_URL，默认本地夹具 127.0.0.1:55432/nj_orm_test）
cp .env.example .env              # 可选：复制后修改 DATABASE_URL / PORT，由 jaspr_next_env 自动加载
dart pub get
dart run jaspr_next_cli codegen   # 扫描 lib/app/ 与 action 文件 -> .jaspr_next/routes.g.dart
dart run jaspr_next_cli db generate
dart run jaspr_next_cli db migrate
dart test
dart run jaspr_next_cli dev       # 开发服务器，默认 :8080
dart run jaspr_next_cli build     # 编译原生可执行文件 + 预渲染页面到 build/jaspr_next/
dart run jaspr_next_cli start     # 运行构建产物
dart run jaspr_next_cli routes    # 打印路由/action 表
dart run jaspr_next_cli tailwind  # 使用 tailwindcss CLI 编译 web/*.tw.css
```

---

## 3. CLI 命令速查

`jaspr_next`（`dart run jaspr_next_cli ...`）支持以下命令：

| 命令 | 说明 | 常用参数 |
| --- | --- | --- |
| `create <dir>` | 创建带 ORM 数据库、中间件与 Tailwind 配置的新项目 | `--framework-path <path>`、`--force` |
| `codegen` | 扫描 `lib/app/` 路由和 `lib/` action 文件，生成 `.jaspr_next/*.g.dart` | `--root <dir>`、`--app-dir <dir>` |
| `routes` | 不生成文件，直接打印页面、API 与 actions 表 | `--root`、`--app-dir` |
| `dev` | 生成代码、启动服务器并在 Dart 文件变更时重新生成/重启 | `--root`、`--app-dir` |
| `build` | 生成代码、编译 `bin/server.dart` 为 `build/jaspr_next/server`、复制 `web/`、执行预渲染 | `--root`、`--app-dir`、`--skip-prerender` |
| `start` | 运行 `build/jaspr_next/server`（工作目录为构建目录） | `--root` |
| `tailwind` | 调用 `tailwindcss` CLI 编译 `web/*.tw.css` 输出到 `web/*.css` | `--root`、`--app-dir` |
| `db <subcmd>` | 转发给项目中的 `lib/db.dart`（`generate` / `migrate` / `rollback` / `status` / `reset`） | `--root`、`--force`、`--dry-run`、`--allow-destructive`、`--steps=N` |

说明：

- `dev` 会把 `bin/server.dart` 预编译为 kernel 快照 `.jaspr_next/dev_server.dill`，以加快重启；它监视 `lib/` 以及根目录的 `jaspr_next.config.dart`。
- `dev` 和 `build` 会自动执行 Tailwind 步骤；`dev` 在文件变化时也会重新构建。若缺少 `tailwindcss` CLI，该步骤打印警告并跳过；若没有 `.tw.css` 文件则为空操作。
- `build` 会以 `JASPR_NEXT_PRERENDER_OUT=<build>/static` 运行一次编译后的服务器来完成预渲染，超时时间为 60 秒。因此 `bin/server.dart` 必须调用 `startJasprNext(...)` 或 `orm.serveWithOrm(...)`。
- `build --skip-prerender` 跳过预渲染步骤，适用于 Docker/CI 等构建阶段无法连接数据库的场景（预渲染页面在运行时会回退为动态 SSR）。
- 代码生成错误（`CodegenException`）会打印 `[jaspr_next] ...` 并以非零状态码退出。

---

## 4. 项目结构与文件约定

```
lib/
  app/                       # 路由根目录（对应 Next.js 的 src/app），config.appDir = 'lib/app'
    layout.dart              # LayoutModule（只返回 body 内容；Document 由框架构建）
    page.dart                # PageModule：load() 取数并返回页面组件
    error.dart               # ErrorModule
    not_found.dart           # NotFoundModule
    loading.dart             # LoadingModule（取最近的祖先加载文件）
    (group)/about/page.dart  # 路由分组，不影响 URL
    blog/
      layout.dart            # 布局 load()/render() 内联
      loading.dart           # 最近的祖先 loading 生效
      page.dart              # load() -> getPosts() -> PostList(posts: posts)
      [slug]/page.dart       # PrerenderConfig + load() -> BlogPostPage
      [slug]/not_found.dart
    todos/
      page.dart              # load() -> getTodos() -> TodosPage(todos: todos)
      actions.dart           # 与该路由段就近放置的 ServerAction
    api/posts/route.dart     # ApiRouteModule
    api/posts/[id]/route.dart
  components/                # 跨路由共享 UI（post_list.dart）
  data/                      # DAL：数据库查询/写入函数（posts.dart、todos.dart）
  db.dart                    # Orm 配置、ormSession() 与数据库 CLI 入口
  middleware.dart            # MiddlewareModule（与 app/ 同级，Next.js 风格 matcher/config）
  models/                    # jaspr_next_orm 实体及生成的 .g.dart
  orm/                       # 生成的迁移
web/                         # 静态资源，映射到 /
bin/server.dart              # 服务器入口（jaspr_next 后端适配器）
jaspr_next.config.dart       # JasprNextConfig 定义
.jaspr_next/                 # 代码生成产物（routes.g.dart、i18n.g.dart、dev_server.dill）
lib/.jaspr_next/             # route_paths.g.dart（路由位于 lib/ 下时，由路由文件通过 package: 导入）
```

路径模式统一由 `PathPattern` 处理，支持 `[slug]`、`[...rest]`、`:slug`、`:path*`。

### 4.1 职责划分约定

按 Next.js App Router 的方式，路由段自己负责取数和 UI，不再有全局的
`features/`、`services/`、`shared/` 分层。

- `lib/app/**/page.dart` 是该路由的 server component：在 `PageModule(load: ...)`
  中读取 `ctx.params` / `ctx.query`、调用 `lib/data/`、设置 `ctx.meta`，返回由
  数据构造的组件。小组件直接写在 `page.dart` 里；只属于该路由段的组件放在
  `app/<segment>/_components/`（`_` 开头的目录不会成为路由）。
- `layout.dart`、`loading.dart`、`error.dart`、`not_found.dart`、`route.dart`
  保持 Next.js 特殊文件的职责；布局的 `load()` / `render()` 同样内联。
- Server Actions 就近放在使用它的路由段（`app/todos/actions.dart`）；跨路由
  共享的 action 放在 `lib/actions/<name>.dart`。scanner 会注册 `lib/` 下所有
  顶层 `@serverAction` 变量。
- `lib/data/` 负责数据库访问（`getPosts`、`getPostBySlug`、`createPost` 等）。
  页面、布局、route handler 和 action 直接调用这些函数；route handler 只解析
  HTTP 输入并序列化响应。
- `lib/components/` 放多个路由共享的 UI。组件通过构造参数接收数据并向子组件
  传 props；请求级 provider 保留给 locale/cookie 等请求上下文，不用来中转
  数据库行。
- `lib/models/` 放 ORM 实体与生成文件；`lib/db.dart` 放 `Orm` 配置、
  `ormSession()` 和数据库 CLI 入口。

`jaspr_next create` 直接复制 `examples/blog` 作为脚手架，并继承其 README；
示例应用保持精简，页面变大时优先按路由段拆分，而不是引入全局 loader/view 层。

每个特殊文件导出一个固定名称的顶层变量：

- `page.dart` → `final page = PageModule(...)`
- `layout.dart` → `final layout = LayoutModule(...)`
- `loading.dart` → `final loading = LoadingModule(...)`
- `error.dart` → `final error = ErrorModule(...)`
- `not_found.dart` → `final notFound = NotFoundModule(...)`
- `middleware.dart` → `final middleware = MiddlewareModule(...)`
- `route.dart` → `final route = ApiRouteModule(...)`
- `app/**/actions.dart` 或 `lib/actions/*.dart` → `@serverAction final xxx = ServerAction(...)`

---

## 5. 配置文件与入口

### 5.1 入口 `bin/server.dart`

```dart
// bin/server.dart
import '../.jaspr_next/routes.g.dart';
import 'package:jaspr_next/server.dart';
import '../jaspr_next.config.dart';

Future<void> main() async {
  await startJasprNext(config: config, manifest: buildManifest());
}
```

`startJasprNext` 在检测到环境变量 `JASPR_NEXT_PRERENDER_OUT` 时会执行预渲染并退出；否则启动 HTTP 服务器（`runJasprNext`）。可选参数：`port`、`webDir`。

### 5.2 配置 `jaspr_next.config.dart`

```dart
final config = JasprNextConfig(
  appDir: 'lib/app',
  port: 8080,
  webDir: 'web',
  prerenderDir: 'static', // 预渲染输出目录，含 _manifest.json
  trailingSlash: false,
  debug: false,
  enableClientRuntime: true, // 注入 /_nj/client.js，启用软导航
  // 可选：请求级服务映射，通过 ctx.get<T>() 获取；Next.js 风格的示例直接调用 lib/data/。
  services: (ctx) => {AppConfig: appConfig},
  riverpodOverrides: (ctx) => [/* 额外的 Provider Override */],
  errorMapper: (error) => /* 自定义错误到 HttpException 的映射，返回 null 走默认 500 */,
  redirects: [RedirectRule(from: '/old/:id', to: '/blog/:id', permanent: true)],
  rewrites: [RewriteRule(from: '/docs/:path*', to: '/blog/:path*')],
  headers: [HeaderRule(source: '/:path*', headers: {'x-powered-by': 'jaspr_next'})],
);
```

- `RedirectRule`：`permanent: true` 对应 301，否则默认 307，也可显式传 `status`。
- `Rewrites` 内部重写路径，浏览器 URL 不变。
- `services` 返回的映射通过 `ctx.get<T>()` 获取，在中间件、页面、API 和 action 间共享。
- `debug: true` 时页面可通过 `ctx.isProduction`（`!debug`）判断环境，并影响错误页/错误暴露行为（生产环境不暴露内部细节）。

### 5.3 包导出

`package:jaspr_next/server.dart` 统一导出：

- `jaspr/dom.dart`、`jaspr/server.dart`
- `jaspr_riverpod`（含 `Override`）
- `jaspr_next_middleware`
- `jaspr_next_env`（`env()`、`envOrNull()`、`Env`、`loadEnvConfig`、`loadEnvFile`、`parseDotenv`）
- `shelf` 的 `Handler`、`Request`、`Response`
- 框架全部 API：`PageModule`、`LayoutModule`、`ApiRouteModule`、`ServerAction`、`JasprNextConfig`、`cached`、`revalidateTag`、`revalidatePath`、`ApiResponse`、异常类型、`requestContextProvider`、`createRequestProviderContainer`、`JasprRenderer` 等。

### 5.4 环境变量（jaspr_next_env）

`.env` 文件按 Next.js 优先级加载（从高到低）：

1. `.env.<mode>.local`
2. `.env.local`（`test` 模式下跳过）
3. `.env.<mode>`
4. `.env`

已存在的进程环境变量始终优先于文件中的值，先加载的文件优先于后加载的文件。`mode` 默认取 `NODE_ENV`，未设置时由 `dev` 决定为 `development` 或 `production`。

```dart
import 'package:jaspr_next_env/jaspr_next_env.dart';

void main() {
  loadEnvConfig(Directory.current.path, dev: true); // 同时安装为 Env.current
  final url = env('DATABASE_URL'); // 缺失时抛 EnvNotFoundException
  final publicUrl = env('NEXT_PUBLIC_SITE_URL', defaultValue: 'http://localhost:8080');
  final optional = envOrNull('OPTIONAL_KEY');
}
```

- 值支持变量展开：`$KEY`、`${KEY}`、`${KEY:-default}`、`${KEY-default}`、`${KEY:+alt}`、`${KEY+alt}`，可跨文件引用。
- `parseDotenv(contents, environment: ...)` 可单独解析文本，支持注释、`export ` 前缀、单引号（不展开）、双引号（转义与多行）、无引号值及 ` #` 行内注释；`expand: false` 保留原始值。
- `loadEnvFile(path)` 加载单个指定文件；`log` 回调会收到每个已加载文件的提示。
- `Env.current` 首次访问时默认从当前目录懒加载 `.env`（`Env.autoLoad = false` 可关闭，`Env.reset()` 清除缓存）；`env.publicValues` 返回所有 `NEXT_PUBLIC_*` 变量。
- `jaspr_next dev` / `build` / `start` / `db` 会从项目根目录加载 `.env` 并将其传给子进程；`build` 与 `start` 使用生产模式，`dev` 与 `db` 使用开发模式。

---

## 6. 页面、布局与特殊文件

### 6.1 `PageModule`

```dart
// lib/app/blog/[slug]/page.dart
final page = PageModule(
  cache: const RouteCache(tags: {'posts'}), // 可选：路由级缓存
  prerender: const PrerenderConfig(),       // 可选：静态生成/ISR，见第 11 节
  load: (ctx) async {
    final post = await getPostBySlug(ctx.params['slug']!);
    if (post == null) throw NotFound();
    ctx.meta.title = post.title;
    ctx.meta.description = post.summary;
    return BlogPostPage(post: post);
  },
);
```

页面路由只接受 `GET` 与 `HEAD`，其他方法返回 `405` 并带 `Allow: GET, HEAD`。`HEAD` 保留包括 `Content-Length` 在内的响应头但不返回 body。

### 6.2 `LayoutModule`

布局 `load()` 与页面及其他布局的 `load()` 并发执行；`render(ctx, child, data)` 接收加载结果。根布局只返回页面主体内容，框架负责构建 `Document`；若需要额外 `<head>` 标签，可在布局中返回 `Document.head(children: [...])`。

```dart
// lib/app/layout.dart
final layout = LayoutModule(
  load: (ctx) async => (await getPosts()).length,
  render: (ctx, child, data) => section([
    h2([Component.text('Blog ($data posts)')]),
    child,
  ]),
);
```

### 6.3 `LoadingModule`

```dart
// lib/app/blog/loading.dart
final loading = LoadingModule(() => div(classes: 'loading', [
  p([Component.text('Loading blog…')]),
]));
```

Loading 模块不接收请求上下文，渲染后的 HTML 在进程生命周期内缓存。每个页面路由继承目录链上最近的 `loading.dart`（包括根目录）。

### 6.4 `ErrorModule` 与 `NotFoundModule`

```dart
// lib/app/error.dart
final error = ErrorModule((ctx) {
  ctx.status = 500;
  return div([Component.text(ctx.isProduction ? 'Something went wrong' : '${ctx.error}')]);
});

// lib/app/not_found.dart
final notFound = NotFoundModule((ctx) => div([Component.text('Not Found')]));
```

- `ErrorContext` 提供 `error`、`stackTrace`、`status` 等；`NotFoundContext` 用于 404。
- 页面可通过 `throw NotFound()`（及其子类 `Forbidden`、`Unauthorized`、`BadRequest`）触发对应状态码页面/响应。
- 每次渲染尝试（页面链、错误页、404 页）都拥有全新的 `RenderScope`：失败页面的 `meta`、响应头和 cookie 不会泄漏到 `error.dart` / `not_found.dart`。

### 6.5 页面元信息

通过 `ctx.meta` 设置：

- `ctx.meta.title`
- `ctx.meta.description`
- `ctx.meta.lang`
- `ctx.meta.addMeta(name, content)` / `ctx.meta.meta` 映射
- `ctx.meta.head`：追加自定义 head 组件
- `ctx.status`、`ctx.setHeader`、`ctx.setCookie`、`ctx.responseHeaders` 等控制响应状态和响应头。

---

## 7. 请求上下文 RequestContext

`RequestContext` 继承自中间件包的 `NextRequest`，在中间件、页面、API 路由与 action 间共享：

| 属性/方法 | 说明 |
| --- | --- |
| `ctx.path` | 当前匹配路径（rewrite 后为目标路径） |
| `ctx.params` | 路径参数（动态段、捕获所有段） |
| `ctx.query` / `ctx.queryAll(name)` | 查询参数 |
| `ctx.nextUrl` | 可变 `NextURL`（`pathname`、`searchParams`、`search`、`hash`、`host`、`origin`、`href`、`clone()`、`toUri()`） |
| `ctx.headers` | 大小写不敏感的 `NextHeaders`，可读取、修改，并自动向下游传递 |
| `ctx.header(name)` | 读取请求头 |
| `ctx.cookies` | `RequestCookies`：`get(name)?.value`、`getAll`、`has`、`set`、`delete`，或 `cookies['name']` |
| `ctx.method`、`ctx.ip`、`ctx.host` | 请求信息 |
| `ctx.uri` / `ctx.request.requestedUri` | 原始请求 URI（rewrite 时保持不变） |
| `ctx.locals` | 请求生命周期内共享的 Map |
| `ctx.get<T>()` | 取得配置中 `services` 注册的服务 |
| `ctx.memo<T>(key, compute)` | 请求内按 key 缓存异步计算结果，避免重复加载 |
| `ctx.setHeader(name, value)` | 设置响应头 |
| `ctx.setCookie(...)` | 设置响应 cookie |
| `ctx.responseHeaders` / `ctx.setCookies` | 响应头与 Set-Cookie 列表 |

`ApiRequest` 额外提供：

- `await req.json()`：解析 JSON 对象请求体，非法时抛出 `BadRequest`
- `await req.form()`：解析 `application/x-www-form-urlencoded`
- `await req.text()`：读取文本请求体

---

## 8. API 路由

在 `lib/app/.../route.dart` 中导出 `ApiRouteModule`：

```dart
// lib/app/api/posts/[id]/route.dart
final route = ApiRouteModule(
  get: (req) async => ApiResponse.json(
    (await getPostById(req.params['id']!))?.toJson(),
  ),
  patch: (req) async {
    final body = await req.json();
    // ...
    return ApiResponse.json({'ok': true});
  },
  delete: (req) async => ApiResponse.empty(status: 204),
  any: (req) async => ApiResponse.text('fallback', status: 404),
);
```

支持的方法：`get`、`post`、`put`、`patch`、`delete`、`head`、`options`、`any`。未匹配的方法会得到 405。

`ApiResponse` 辅助方法：

- `ApiResponse.json(body, {status = 200, headers})`：设置 `application/json; charset=utf-8`
- `ApiResponse.text(body, {status = 200, contentType = 'text/plain; charset=utf-8', headers})`
- `ApiResponse.empty({status = 204, headers})`

也可以直接返回 `shelf` 的 `Response`（`package:jaspr_next/server.dart` 导出了 `Response`）。抛出 `HttpException` 子类（如 `BadRequest`、`Unauthorized`、`Forbidden`、`NotFound`）会被映射为标准 JSON 错误响应；抛出 `Redirect` 会重定向。

---

## 9. Server Actions 与渐进增强

Server Actions 就近放在使用它的路由段（如 `lib/app/todos/actions.dart`），或放在
`lib/actions/` 供多个路由共享。顶层 `@serverAction` 变量都会被 scanner 注册：

```dart
// lib/app/todos/actions.dart
@serverAction
final createTodo = ServerAction('createTodo', (ctx, args) async {
  final title = args.requireString('title');
  final todo = await addTodo(title, args.boolean('done'));
  revalidateTag('todos');
  return todo.toJson();
});
```

- Action 名称必须非空且不能包含 `/`。
- 生成代码会自动扫描 `lib/` 下的 `@serverAction` 变量并注册到 manifest。
- 用 `actionUrl(createTodo)` 作为表单 `action` 或 fetch 地址（形如 `/_nj/action/createTodo`）。
- Action 接收完整 `RequestContext`（`ctx.get<T>()`、cookies、`setCookie`、`revalidateTag` 等）与 `ActionArgs`。
- 响应行为：
  - 表单 POST（`application/x-www-form-urlencoded`）：默认 `303` 重定向回 referer。
  - JSON POST（`content-type: application/json` 或 `x-nj-action: 1`）：返回 `{"ok": true, "result": ...}`。
  - 抛出 `Redirect`：JSON 调用返回 `{"redirect": "..."}`。
  - 抛出 `BadRequest` 等异常：返回对应状态码的 JSON 错误。

### 9.1 `ActionArgs` 类型化访问器

- 字符串：`string(name)`、`requireString(name)`、`stringOr(name, fallback)`
- 整数：`integer(name)`、`requireInt(name)`、`intOr(name, fallback)`
- 浮点：`number(name)`、`requireDouble(name)`
- 布尔：`boolean(name, {fallback = false})`、`requireBoolean(name)`（字符串 `on` / `true` / `1` / `yes` 视为真）
- JSON：`json<T>(name)`、`requireJson<T>(name)`
- 模型：`requireModel<T>(name, fromJson)`
- 其他：`args[name]`、`args.has(name)`、`args.values`、`args.fromForm`

缺少必填字段或类型不符时会抛出 `BadRequest`。

### 9.2 无 JS 与有 JS 的渐进增强

不加载 JavaScript 时表单原生提交（POST → 303 → 整页跳转）。当页面加载了 `/_nj/client.js` 后，客户端运行时会拦截 `action` 指向 `/_nj/action/...` 的表单：

- 使用 `fetch` 以 `application/x-www-form-urlencoded` + `x-nj-action: 1` 提交，并显示进度条；
- 成功后软刷新当前页面（或跟随抛出 `Redirect` 产生的 `{"redirect": "..."}`）；
- JSON 错误（如 `ActionArgs` 抛出的 `400 BadRequest`）会在表单内渲染 `<p data-nj-action-error>` 并派发 `jasprnext:action-error` 事件；
- 网络错误/非 JSON 响应时回退到原生 `form.submit()`；
- 跳过带 `data-nj-reload`、非 POST、非 `_self` target 或 `multipart/form-data` enctype 的表单。

### 9.3 浏览器全局对象 `window.jasprNext`

```js
await window.jasprNext.invokeAction('createTodo', { title: 'From JS', done: true });
window.jasprNext.refresh();        // 软刷新当前页面
window.jasprNext.navigate('/blog'); // 软导航到另一个页面
```

`invokeAction(name, args)` 以 JSON 对象 POST 到 `/_nj/action/<name>`，返回 action 结果，自动跟随重定向；失败时抛出带 `.status` / `.data` 的 `Error`。

---

## 10. 中间件

`lib/middleware.dart` 导出根级 `MiddlewareModule`（与 `lib/app/` 同级，对应 Next.js 中项目根目录 / `src/` 根目录的 `middleware.ts`）。处理器接收 `NextRequest`，返回 `null`、shelf `Response` 或 `NextResponse`。中间件原语来自独立的 `packages/jaspr_next_middleware`（`package:jaspr_next/server.dart` 已重导出，也可单独 `import 'package:jaspr_next_middleware/jaspr_next_middleware.dart';`）。`examples/blog` 与 `jaspr_next create` 脚手架都内置了可运行的中间件（响应头、cookie、`redirect` / `rewrite`、请求头转发与 `matcher`）。

```dart
// lib/middleware.dart
final middleware = MiddlewareModule(
  (request) async {
    if (!request.cookies.has('session') &&
        request.nextUrl.pathname.startsWith('/dashboard')) {
      final url = request.nextUrl.clone()..pathname = '/login';
      url.searchParams.set('from', request.nextUrl.pathname);
      return NextResponse.redirect(url);
    }

    if (request.nextUrl.pathname == '/old-api') {
      return NextResponse.rewrite(
        request.nextUrl.clone()..pathname = '/api/items',
      );
    }

    // 修改请求头/请求 cookie 并传递给下游页面、API 与 actions
    request.headers.set('x-tenant', 'acme');
    request.cookies.set('seen', '1');

    final response = NextResponse.next();
    response.headers.set('x-middleware', 'on');
    response.cookies.set('session', request.cookies.get('session')?.value ?? '');
    return response;
  },
  matcher: [
    '/dashboard/:path*',
    const MiddlewareMatcher(
      '/api/:path*',
      has: [MiddlewareCondition.header('x-api-key', value: r'^key-\d+$')],
      missing: [MiddlewareCondition.query('debug')],
    ),
  ],
);
```

### 10.1 `NextRequest`

- `nextUrl`：可变 `NextURL`（`pathname`、`searchParams` 支持 `get/getAll/set/append/delete`、`search`、`hash`、`host`、`origin`、`href`、`clone()`、`toUri()`）。
- `headers`：大小写不敏感的 `NextHeaders`（`get/set/append/has/delete` 及 Map 访问）；修改自动转发给下游，页面/API 可通过 `ctx.headers` / `ctx.header(...)` 看到。
- `cookies`：`RequestCookies`（`get(name)?.value`、`getAll`、`has`、`set`、`delete`、`cookies['name']`）；修改会更新下游 `cookie` 请求头。
- `url`、`method`、`ip`、`host`，以及继承自 `RequestContext` 的全部成员（`ctx.path`、`ctx.locals`、`ctx.get<T>()`、`ctx.memo`、`ctx.setHeader`、`ctx.setCookie` 等）。

### 10.2 `NextResponse`

- `NextResponse.next({NextRequestInit? request})`：继续匹配页面/API。可通过 `request: NextRequestInit(headers: {...})` 合并显式请求头。
- `NextResponse.rewrite(destination, {NextRequestInit? request})`：内部重写到另一个路径（`String`、`Uri` 或 `NextURL`），浏览器 URL 不变。`ctx.path`、`ctx.query`、参数和 `ctx.nextUrl` 反映重写后的目标；`ctx.uri` / `ctx.request.requestedUri` 保持原始 URL。
- `NextResponse.redirect(url, {int status = 307})`：重定向（`url` 可为 `String`、`Uri` 或 `NextURL`）。
- `NextResponse.json(body, {int status = 200, Map<String, String>? headers})`：短路返回 JSON。
- `NextResponse(status, body: ..., headers: ...)`：自定义短路响应。

所有 `NextResponse` 都暴露可变 `headers`（`NextHeaders`）和 `cookies`（`ResponseCookies`，`set` 支持 `path`、`domain`、`maxAge`、`expires`、`httpOnly`、`secure`、`sameSite`、`priority`、`partitioned`，以及 `delete`）。响应头/cookie 会合并进最终响应，对 `next()` 和 `rewrite()` 同样生效。

### 10.3 Matcher

`matcher`（或 `config: const MiddlewareConfig(matcher: ...)`）接受单个字符串、字符串/`MiddlewareMatcher` 列表，或 `null`（匹配全部请求）。模式采用 Next.js path-to-regexp 语法：

- `/about/:path*`（`:path*` 匹配零或多个段，`:path+` 一个或多个，`:path?` 可选，`:id(\d+)` 自定义正则）
- 原始正则分组，如 `/((?!api|_nj).*)`、`/:path((?!health).*)`
- `MiddlewareMatcher.has` / `.missing` 条件：`MiddlewareCondition.header`、`.cookie`、`.query`、`.host`；`value` 为正则表达式。

Matcher 在调用处理器之前应用于 `request.nextUrl.pathname`。旧式中间件（返回 `null` / shelf `Response` / 抛出 `Redirect`，或使用 `ctx.setHeader` / `ctx.locals`）仍然兼容。

---

## 11. 静态生成与 ISR

在 `PageModule` 中通过 `prerender` 启用：

```dart
// 静态路由：单个页面
final page = PageModule(
  prerender: const PrerenderConfig(),
  load: ...,
);

// 动态路由：构建时路径 + 5 分钟 ISR
final page = PageModule(
  prerender: PrerenderConfig(
    paths: () async => [{'slug': 'hello'}, {'slug': 'actions'}],
    revalidate: const Duration(minutes: 5),
    tags: {'posts'}, // 可被 revalidateTag('posts') 失效
  ),
  load: ...,
);
```

`jaspr_next build` 的流程：

1. 编译 `bin/server.dart` 为 `build/jaspr_next/server`；
2. 复制 `web/` 到 `build/jaspr_next/web/`；
3. 以 `JASPR_NEXT_PRERENDER_OUT=<build>/static` 运行编译后的服务器；
4. `startJasprNext` / `orm.serveWithOrm` 检测到该变量后渲染所有 prerender 页面并退出。

产物：

```
build/jaspr_next/
  server
  web/
  static/
    about.html
    blog/hello.html
    blog/actions.html
    _manifest.json
```

运行时：

- handler 从 `static/_manifest.json`（或 `JASPR_NEXT_PRERENDER_DIR` / `config.prerenderDir`）加载索引，在动态路由前为 GET/HEAD 提供精确路径的预渲染 HTML。
- 响应头 `x-jasprnext-prerender`：
  - `HIT`：页面新鲜；
  - `STALE`：`revalidate` 已过期或发生了按需失效。立即返回旧页面并在后台重新生成（按路径 single-flight），随后原子替换文件和 manifest。
- 软导航请求（`x-jasprnext-nav: 1`）绕过预渲染 HTML，返回页面片段。
- 重定向、重写、中间件、cookie 与配置响应头同样应用于预渲染响应。查询字符串会被预渲染查找忽略。
- `revalidatePath('/blog')` 会失效内存路由缓存，并将 `/blog` 及其下所有预渲染页面标记为 stale；`revalidateTag('posts')` 将 `PrerenderConfig.tags` 包含 `posts` 的预渲染页面标记为 stale。下一次请求返回 stale HTML 并在后台重新生成（以干净的 GET 请求运行中间件，与构建时预渲染一致）。`revalidatePath('/blog/hello')` 仅影响该页面。

---

## 12. 缓存

- **数据缓存**：`cached('key', compute, tags: {'posts'}, ttl: Duration(minutes: 5))`。
- **路由缓存**：在 `PageModule(cache: RouteCache(ttl: ..., tags: {...}))` 中启用；GET/HEAD 按 `page:<path>[?query]` 缓存。
- **失效**：
  - `revalidateTag('posts')` 失效带该标签的数据缓存与路由缓存（以及预渲染页面）。
  - `revalidatePath('/blog')` 失效 `/blog` 及以下的缓存页面（以及预渲染页面）；`revalidatePath('/blog/hello')` 仅该页面。
  - `clearCache()` 清空整个缓存。
- **自定义存储**：`CacheStore` 是接口；可用 `configureCacheStore(store)` 绑定其他后端，`resetCacheStore()` 重置为全新的内存存储（主要供测试使用）。
- **默认存储**：`MemoryCacheStore(maxEntries: 1000)`，按 LRU 淘汰；可通过 `configureCacheStore(MemoryCacheStore(maxEntries: ...))` 配置上限。
- 错误结果永远不会被缓存。
- `revalidateTag` / `revalidatePath` 返回被失效的条目数量。

---

## 13. 类型化路由路径

代码生成同时写出 `route_paths.g.dart`，包含由页面路由构建的 `RoutePaths` 类（路由位于 `lib/` 下时，包括默认的 `lib/app/`，生成到 `lib/.jaspr_next/`，否则位于 `.jaspr_next/`）：

```dart
import 'package:my_app/.jaspr_next/route_paths.g.dart';

a([Component.text(post.title)], href: RoutePaths.blogSlug(post.slug));
a([Component.text('Blog')], href: RoutePaths.blog);
```

生成示例：

```dart
abstract final class RoutePaths {
  static const String home = '/';
  static const String blog = '/blog';
  static String blogSlug(String slug) => '/blog/${Uri.encodeComponent(slug)}';
}
```

- 动态参数会进行 URL 编码；捕获所有参数保留斜杠（`a/b` → `/files/a/b`）。
- 重复的辅助方法名会作为代码生成错误报告。
- 该文件没有依赖，页面/布局文件可直接导入而不会与路由清单形成循环依赖。

---

## 14. Riverpod

`jaspr_next` 依赖 `jaspr_riverpod: ^0.5.0-beta-1` 并从 `package:jaspr_next/server.dart` 重导出。每次页面渲染（完整文档和软导航片段）都包裹在请求级 `ProviderScope` 中，并将 `requestContextProvider` 覆盖为当前 `RequestContext`。

示例应用采用 Next.js Server Component 风格：页面在 `load()` 中取数并通过 props 传给组件。需要请求级状态时仍可使用 provider：

```dart
// lib/providers.dart
final postsProvider = FutureProvider<List<Post>>((ref) => getPosts());
```

```dart
// lib/components/post_list.dart
class PostList extends StatelessComponent {
  const PostList({super.key});

  @override
  Component build(BuildContext context) {
    final posts = context.watch(postsProvider).value ?? const <Post>[];
    return ul([for (final post in posts) li([Component.text(post.title)])]);
  }
}
```

- `context.watch` / `context.read` / `context.refresh` 在任意页面和布局组件中均可用。
- 可通过 `JasprNextConfig.riverpodOverrides`（返回 `List<Override>`）按请求追加覆盖。
- API 路由和服务端 action 可通过 `createRequestProviderContainer(ctx)`（同样绑定 `requestContextProvider`）使用 provider。
- 每次渲染都使用新的容器，缓存/路由数据不会跨请求泄漏。

---

## 15. Tailwind

脚手架默认使用 Tailwind，通过独立的 `tailwindcss` CLI 编译（不依赖 `jaspr_tailwind` builder）：

```yaml
dependencies:
  jaspr: ^0.24.0-beta.3
dev_dependencies:
  build_runner: ^2.15.1
```

配置步骤：

1. `web/styles.tw.css` 写入 `@import "tailwindcss";`
2. `tailwind.config.js` 配置 `content: ['./{lib,web}/**/*.dart']`（路由位于 `lib/`，必须包含）
3. 在根布局的 `Document.head` 中链接 `/styles.css`
4. 在 PATH 中安装独立的 `tailwindcss` CLI

`jaspr_next tailwind` 对每个 `web/**.tw.css` 执行 `tailwindcss --input <input> --output <output>`（存在 `tailwind.config.js` 时传 `--config`）。`jaspr_next build` 和 `jaspr_next dev` 会自动运行该步骤（dev 下文件变更时再次运行）。缺少 `tailwindcss` CLI 时打印警告并跳过；没有 `.tw.css` 文件时为空操作。

---

## 16. 软导航与 Loading 骨架屏

完整 HTML 文档会用注释标记包裹每个布局/页面段：

```html
<!--nj:s:layout:blog--> ... <!--nj:s:page:blog/[slug]--> ... <!--nj:e:page:blog/[slug]--> ... <!--nj:e:layout:blog-->
```

`<script src="/_nj/client.js" defer>` 拦截同源链接点击并发送：

```
GET /blog/actions
X-JasprNext-Nav: 1
X-JasprNext-Segments: <encodeURIComponent(JSON.stringify(["layout:", "layout:blog", "page:blog/[slug]"]))>
```

服务端找到共享布局前缀，仅把变化子树渲染为片段并返回：

```json
{
  "type": "segment",
  "status": 200,
  "replace": "page:blog/[slug]",
  "html": "<!--nj:s:page:blog/[slug]-->...",
  "title": "Server actions",
  "description": "...",
  "meta": {"description": "..."},
  "state": ["layout:", "layout:blog", "page:blog/[slug]"]
}
```

客户端原地替换标记段，更新 `document.title` / `<meta>`，调用 `history.pushState`；遇到错误、重定向、404 或非 JSON 响应时回退到普通导航。导航期间显示进度条。给链接加 `data-nj-reload` 可退出软导航。

Loading 骨架屏：

- 每个页面路由继承最近的 `loading.dart`（沿目录链向上，包含根目录）。
- 完整文档渲染时会嵌入一次性渲染的骨架 `<template data-nj-loading="loading:blog">` 以及路由表：

```html
<script type="application/json" id="nj-routes">[{"path":"/blog/[slug]","loading":"loading:blog"}, ...]</script>
```

- 软导航请求目标前，客户端用 `location.pathname` 匹配该表（最具体路由优先），将当前页面段内容替换为骨架，随后替换为真实响应。没有 loading 的路由保持当前页面并显示进度条。
- Loading 模块不接收请求上下文，其渲染 HTML 在进程生命周期内缓存。

---

## 17. 测试

### 17.1 使用 `jaspr_next_test`

```dart
import 'package:jaspr_next/server.dart';
import 'package:jaspr_next_test/jaspr_next_test.dart';
import 'package:test/test.dart';

void main() {
  late TestApp app;

  setUp(() {
    resetCacheStore();
    app = testApp(
      config: buildConfig(),
      manifest: buildManifest(),
    );
  });

  test('home page', () async {
    final res = await app.get('/');
    expect(res.statusCode, 200);
    expect(res.bodyText, contains('Hello'));
    expect(res.header('x-powered-by'), 'jaspr_next');
  });

  test('api', () async {
    final res = await app.post('/api/posts', body: {'title': 'Hi'});
    expect(res.statusCode, 201);
    expect(res.json(), isA<Map<String, dynamic>>());
  });
}
```

`testApp({config, manifest, webDir, staticHandler})` 创建一个进程内客户端。`TestApp` 方法：

- `get(path, {headers, cookies})`
- `post(path, {body, headers, cookies})`
- `request(method, path, {body, headers, cookies})`

`body` 为 `Map` 或 `List` 时自动 JSON 编码并设置 `content-type: application/json`。`TestResponse` 提供 `statusCode`、`headers`、`bodyText`、`header(name)`、`headerAll(name)`、`cookies`（解析 `set-cookie`）、`json()`。

### 17.2 运行仓库测试与基准

```bash
(cd packages/jaspr_next_middleware && dart test) # 8 tests: NextURL、headers、cookies、matchers、NextResponse
(cd packages/jaspr_next && dart test)            # 66 tests: 单元、中间件、行为与属性测试
(cd packages/jaspr_next_cli && dart test)        # 14 tests: scanner、codegen、create
(cd examples/blog && dart test)                  # 44 个端到端测试（需要 PostgreSQL）
(cd examples/blog && dart run benchmark/benchmark.dart) # 进程内 API / prerender / SSR 基准
```

基准直接测量 shelf handler（不经过 socket），每次迭代使用新的 `Request`，报告 `GET /api/posts`、预渲染页面 HIT 与动态 SSR 页面的吞吐与 p50/p95 延迟。

---

## 18. 构建与部署

```bash
dart run jaspr_next_cli build
dart run jaspr_next_cli start
```

构建产物位于 `build/jaspr_next/`：

- `server`：编译后的原生可执行文件
- `web/`：静态资源目录
- `static/`：预渲染页面与 `_manifest.json`

运行时环境变量：

- `JASPR_NEXT_PRERENDER_OUT`：设置时服务器执行预渲染并退出（由 `jaspr_next build` 使用）。
- `JASPR_NEXT_PRERENDER_DIR`：覆盖预渲染产物查找目录（相对构建目录/工作目录）。
- 生产环境建议设置 `config.debug = false`；ORM 生产环境需要 `NJ_ORM_NODE_ID`。

`jaspr_next start` 以 `build/jaspr_next` 为工作目录运行 `server`；也可直接运行该可执行文件。

### Docker 部署

仓库根目录提供 `Dockerfile`、`.dockerignore` 与 `docker-compose.yml`，用于部署 `examples/blog`（构建上下文必须是仓库根目录，因为示例使用本地 `path` 依赖）：

```bash
docker build -t jaspr-next-blog .
docker run -p 8080:8080 \
  -e DATABASE_URL=postgresql://postgres:postgres@host:5432/jaspr_next?sslmode=disable \
  -e NJ_ORM_NODE_ID=1 \
  jaspr-next-blog
```

或者直接使用 Compose（包含 PostgreSQL、一次性 `migrate` 服务和 `app` 服务）：

```bash
docker compose up -d --build
docker compose logs app
```

Dockerfile 采用与官方 Jaspr 模板一致的多阶段构建：

1. `dart:stable` 构建阶段安装 `tailwindcss` standalone CLI，执行 `dart pub get` 和 `dart run jaspr_next_cli build --skip-prerender`，并把 `lib/db.dart` 编译为 `build/jaspr_next/db`；
2. `scratch` 运行阶段复制 `/runtime/` 与 `build/jaspr_next/`，工作目录 `/app`，暴露 `8080`，默认 `JASPR_NEXT_DEBUG=false`，启动 `./server`。

说明：

- 构建阶段默认跳过预渲染（`--skip-prerender`），因为预渲染会打开 ORM 连接并可能查询数据库；运行时预渲染路由会回退为动态 SSR。
- 镜像内同时包含 `db` 可执行文件（由 `lib/db.dart` 编译），Compose 用它执行 `./db migrate`；`examples/blog` 已预置 `lib/orm/migrations/` 迁移。
- 生产环境需要提供 `DATABASE_URL`；雪花 ID 节点号默认由 `OrmConfig.snowflake` 提供（示例应用为 `nodeId: 4`，脚手架默认 `nodeId: 1`），多实例部署时可用 `NJ_ORM_NODE_ID` 环境变量覆盖为每个实例不同的值。
- `jaspr_next create` 生成的脚手架同样包含 `Dockerfile` 与 `.dockerignore`（构建阶段会安装 `git`），可直接 `docker build -t <app> .`；使用 `--framework-path` 时通过 `pubspec_overrides.docker.yaml` 覆盖本地 path 依赖，从 git 仓库拉取同一分支的框架代码（请先提交并推送本地框架改动）。

---

## 19. 请求处理管线

```
normalize -> redirect/rewrite rules -> middleware (matcher, next/rewrite/redirect/json) -> static assets -> /_nj endpoints -> one unified route match -> page/API plan -> materialize
```

- 统一的 `PathPattern` 处理 `[slug]`、`[...rest]`、`:slug`、`:path*`。
- 所有响应都是 `ResponsePlan`（`RenderedPlan`、`RawPlan`、`RedirectPlan`、`PlainPlan`）；`_materialize` 是唯一把 plan 转换为 shelf `Response` 并合并中间件/页面/cookie/配置响应头的地方。
- 每次渲染尝试（页面链、错误页、404 页）获得新的 `RenderScope`，失败页面的 `meta`/headers/cookies 不会泄漏到 `error.dart` 或 `not_found.dart`。
- `RequestContext`（params、locals、services、memo）在中间件、页面、API 和 actions 之间共享。
- Jaspr 服务端 API 隔离在 `JasprRenderer` 中。

---

## 20. ORM（jaspr_next_orm）

`jaspr_next_orm` 是面向 jaspr_next 的类型安全 PostgreSQL / SQLite ORM：**应用代码不写 SQL**。当前覆盖 M1–M5 + M6 核心能力，详见 `packages/jaspr_next_orm/README.md` 与 `docs/jaspr_next_orm_design.md`。

### 20.1 实体与代码生成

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

  @Id() // 单列 int 主键 => Snowflake
  final int id;

  @Column(unique: true, length: 320)
  final String email;

  @Hidden() // 不进入 toJson()，日志中脱敏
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

运行：

```bash
dart run build_runner build
```

生成物包括：`Users` 类型化网关（`Users.where(...)`、`Users.all()`、`Users.select(...)`、`Users.findByPk(...)`）、`UserInsert` / `UserPatch`、`User.fromRow`、`User.toJson()`（省略隐藏列、Snowflake id 输出为字符串）。

常用注解：`@Table`、`@Id(strategy: IdStrategy.snowflake | autoIncrement | uuid | assigned)`、`@SnowflakeId`、`@Column`（含 `name`、`type`、`length`、`precision`、`scale`、`dimensions`、`unique`、`defaultValue`；`Column.numeric`、`Column.varchar`、`Column.vector`）、`@VectorIndex`、`@Hidden`、`@CreatedAt`、`@UpdatedAt`、`@DeletedAt`、`@Version`、`@ManyToOne`、`@OneToMany`、`@OneToOne`、`@ManyToMany`。

`ColumnType`：`bigint`、`integer`、`text`、`varchar`、`boolean`、`doublePrecision`、`numeric`、`timestamptz`、`date`、`uuid`、`bytea`、`jsonb`、`textArray`、`bigintArray`、`uuidArray`、`inet`、`int4Range`、`timestamptzRange`、`vector`。

#### 向量与 pgvector

需要 PostgreSQL 安装 pgvector 扩展（≥ 0.7）；`orm.sync()` 与迁移会在需要时自动执行 `CREATE EXTENSION IF NOT EXISTS vector`。

```dart
@Table('documents')
class Document {
  @Id()
  final int id;

  @Column.vector(dimensions: 1536)
  @VectorIndex(metric: VectorMetric.cosine) // 默认 HNSW；可设 method: VectorIndexMethod.ivfflat
  final Vector embedding;
}
```

```dart
final q = Vector([0.1, 0.2, /* ... */]);

final docs = await Documents
    .where((d) => d.embedding.cosineDistanceTo(q).lt(0.2))
    .orderBy((d) => d.embedding.cosineDistanceTo(q).asc())
    .limit(10)
    .toList();

final rows = await Documents
    .orderBy((d) => d.embedding.l2DistanceTo(q).asc())
    .select2((d) => (d.id, d.embedding.l2DistanceTo(q)))
    .toList();
```

- `Vector` 内部按 float32 存储，与 pgvector 精度一致；支持 `toJson()` / `Vector.fromJson(...)` / `Vector.parse(...)`。
- 距离表达式：`l2DistanceTo`（`<->`）、`cosineDistanceTo`（`<=>`）、`innerProductDistanceTo`（`<#>`，负内积）、`l1DistanceTo`（`<+>`）以及 `distanceTo(vector, metric: ...)`。
- 索引：`@VectorIndex(name, metric, method, m, efConstruction, lists)`；默认 `hnsw + l2`、`m=16`、`ef_construction=64`，IVFFlat 默认 `lists=100`。`vector` 的 HNSW/IVFFlat 最多 2000 维。
- 维度不一致会在查询构建时抛 `ArgumentError`；修改已有向量列维度不能直接 `alterColumn`，需新增列回填后删除旧列。
- 会话级调参（必须在事务内，仅影响当前事务）：`await tx.setVectorSearchOptions(efSearch: 100, ivfflatProbes: 20);`。

### 20.2 运行时与 CRUD

```dart
final orm = Orm(
  OrmConfig(
    database: PostgresDatabase('postgresql://user@localhost:5432/app'),
    tables: [Users],
    snowflake: const SnowflakeConfig(nodeId: 1),
  ),
);
await orm.open();
await orm.sync(); // 仅开发环境（要求 OrmConfig.debug 为 true）

// SQLite（文件库默认 WAL；测试可用 SqliteDatabase.memory()）
final sqliteOrm = Orm(
  OrmConfig(
    database: SqliteDatabase('var/app.db'),
    tables: [Users, Posts],
    debug: true,
  ),
);
await sqliteOrm.open();
await sqliteOrm.sync();

// 表前缀：实际表名/索引名变为 app_users、app_users_embedding_idx 等
// OrmConfig(..., tablePrefix: 'app_')
```

SQLite 支持 CRUD、join、聚合、子查询、窗口、投影、批量插入、upsert、乐观锁、软删除、分页、关系与迁移；不支持 pgvector、range、`FOR UPDATE`、`EXPLAIN ANALYZE`、`ALTER COLUMN TYPE` 和非 `public`/`main` schema（`open()` 时抛 `OrmUnsupportedFeature`）。数组存 JSON 文本，`inet` 存文本，`timestamptz`/`date` 存 UTC epoch 毫秒，native enum 存 `TEXT + CHECK`。

配置 `OrmConfig(tablePrefix: 'app_')` 后：

- 所有查询、join、子查询、关系 `include` / `any` / `none` / `every`、多对多中间表、`insert/update/delete/upsert` 都访问物理表 `app_<逻辑表名>`。
- `sync`、迁移 DDL、迁移历史表（`app__nj_orm_migrations`）和向量索引名同样带前缀；`resetDatabase()` 清理带前缀的表。
- 实体类、生成的网关、`TableSchema` 快照与生成的迁移代码仍使用逻辑表名（例如 `Users` → `users`），快照不随前缀变化；如需修改已有数据库的前缀，请先在迁移中重命名表/索引或保留原配置。
- 前缀不得包含引号、点号或空白字符。

```dart
// 继续使用逻辑名即可
await Users.where((u) => u.email.eq('alex@example.com')).toList();

await orm.run((db) async {
  final user = await Users.insert(UserInsert(
    email: 'alex@example.com',
    passwordHash: hash('secret'),
    displayName: 'Alex',
  ));

  final found = await Users.findByPk(user.id);
  final byEmail = await Users.where((u) => u.email.eq('alex@example.com'))
      .firstOrNull();

  await Users.where((u) => u.id.eq(user.id)).update(
    UserPatch(displayName: Optional.set('Alex Updated')),
  );

  await Users.where((u) => u.id.eq(user.id)).delete(); // 软删除（如实体有 @DeletedAt）
});
```

`Orm.run` 在当前 `Zone` 中安装请求作用域的 `OrmSession`；在 jaspr_next 应用中通过 `serveWithOrm` / `orm.wrap` 自动按请求建立会话，因此 `Users.where(...)` 会自动解析当前请求会话。

### 20.3 查询能力

- 单表 CRUD、`insertAll(..., batchSize: 500)`、`upsert(..., conflict: ..., update: ...)`
- 两到四表类型化连接：`join` / `leftJoin` 链式；聚合 `count/sum/avg/min/max`、`groupBy`、`having`
- 连接上的 `UPDATE` / `DELETE` 作用于根表（左侧表），支持连接过滤、软删除、乐观锁
- `IN` 子查询（`inSubquery`）、相关 `EXISTS`（`exists`）
- 窗口函数：`rowNumber`、`rank`、`lag` 等，支持 `partitionBy` / `orderBy`
- `FOR UPDATE` / `FOR SHARE`
- 类型化投影：`select`、`select2`、`select3`、`select4`
- 乐观锁：`expectVersion(version)` 配合 `@Version`
- 游标分页：`cursorPage(limit: 20, after: page.nextCursor)`（仅主键游标）
- 组合主键：多个 `@Id(strategy: IdStrategy.assigned)`，`findByPk((orderId: 7, lineNo: 1))`
- 类型：`textArray`、`inet`、`int4Range`、枚举（默认按名称存 `text`，`@Enumerated(EnumType.native)` 在 PostgreSQL 使用原生 enum，在 SQLite 使用 `TEXT + CHECK`）等。SQLite 下 `int4Range`/`tstzRange`/`vector` 会在 `open()` 时被拒绝。
- 诊断：`q.toSqlWithParams(session: ctx.db)`（隐藏列参数显示为 `***`）、`await q.explain(session: ctx.db)`

示例：

```dart
final rows = await Users
    .join(Posts, on: (u, p) => u.id.eq(p.authorId))
    .where((u, p) => p.published.eq(true))
    .select3((u, p) => (u.email, count(p.id), sum(p.views)))
    .groupBy((u, p) => [u.email])
    .having((u, p) => count(p.id).gte(2))
    .orderBy((u, p) => count(p.id).desc())
    .toList();
```

### 20.4 关系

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

- 嵌套/过滤 `include`：`Users.where(...).include((u) => [u.posts.where((p) => p.published.eq(true)).include((p) => [p.comments])])`
- 生成的懒加载方法：`await user.loadPosts()`、`await post.loadAuthor()`
- 级联保存：`await Users.save(draftUser, cascade: true)`
- 关系图谓词：`any` / `none` / `every`，如 `Posts.where((p) => p.author!.any((u) => u.id.eq(user.id)))`
- 关系字段必须是同名构造参数，并带 `const []` / `null` 默认值（以便 `fromRow` 无关系加载时构造实体）。`ManyToMany` 需要连接表（如 `post_tags(post_id, tag_id)`）已存在。

### 20.5 与 jaspr_next 集成

```dart
import 'package:jaspr_next_orm/jaspr_next.dart';

final orm = Orm(
  OrmConfig(
    database: PostgresDatabase(env('DATABASE_URL')),
    tables: [Users, Posts],
    cacheTags: {Users: {'users'}, Posts: {'posts'}},
  ),
);

Future<void> main() async {
  await orm.serveWithOrm(
    config: buildConfig(),
    manifest: buildManifest(),
  );
}
```

- `orm.serveWithOrm` 为每个请求包裹 `OrmSession` Zone，配置 ORM 服务并安装 ORM→HTTP 错误映射，页面、API 和 action 可直接使用 `ctx.db` 与 `Users.where(...)`。当 `JASPR_NEXT_PRERENDER_OUT` 存在（`jaspr_next build`）时，它会在 ORM 会话内完成预渲染、关闭连接池并返回 `null`。
- 手动构建 handler 时：向 `createJasprNextHandler` 传入 `config: orm.configure(config)`，并用 `orm.wrap(...)` 包裹 handler。
- `ctx.db.cachedFor('posts:latest', compute, ttl: ...)`：按缓存读取；配置的 `cacheTags` 在写入提交后失效，回滚的写入不会触发失效。
- `ctx.db.transaction((tx) async { ... }, isolation: Isolation.serializable, retry: true)`：支持隔离级别、只读、保存点与重试。
- 错误映射到安全的 HTTP 响应：唯一/外键/乐观锁冲突 → 409；非空/检查约束 → 400；序列化/死锁/连接/超时 → 503。
- `insert` 使用 `RETURNING`，返回实体包含数据库默认值与触发器结果。
- 生产环境需设置 `NJ_ORM_NODE_ID`（Snowflake 节点 ID 校验）。`OrmConfig.debug` 控制 `sync()` 保护与开发行为。

### 20.6 迁移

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
jaspr_next db generate     # 将元数据与 .nj_orm/schema.json 对比并写出迁移
jaspr_next db migrate      # 应用待执行迁移（--dry-run、--allow-destructive）
jaspr_next db rollback     # 回滚最近迁移（--steps=N、--allow-destructive）
jaspr_next db status       # 显示已应用/待执行版本
jaspr_next db reset --force
```

- 生成的迁移使用类型化 DSL（`ctx.createTable`、`ctx.addColumn` 等）；数据迁移可使用 `ctx.query(Users).where(...).update(...)`。
- 迁移通过 PostgreSQL advisory lock（SQLite 使用数据库旁的 `.migrate.lock` 文件锁）串行化，并校验已应用历史的 checksum。
- 破坏性 DDL（`dropTable` / `dropColumn` / `alterColumn` / `dropIndex`）需要 `--allow-destructive`。
- `orm.sync()` 仍是开发辅助，仅当 `OrmConfig.debug` 为 true 时可用。

### 20.7 ORM 测试

PostgreSQL 集成测试需要 `TEST_DATABASE_URL`；SQLite 测试使用内存库/临时文件，可单独运行：

```bash
cd examples/orm_basic
dart pub get
dart run build_runner build
TEST_DATABASE_URL='postgresql://postgres@127.0.0.1:5432/orm_test' dart test
dart test test/sqlite   # 无需 PostgreSQL
```

本地 M1 夹具使用 `127.0.0.1:55432/nj_orm_test`。

### 20.8 0.1 有意不包含

CTE / 集合操作、四表以上连接、JSONB 路径/数组/全文谓词、自定义 `Codec` / `@JsonColumn` / `@Uuid` 注解、通用索引/约束注解（仅提供 pgvector 的 `@VectorIndex`）、`update/delete ... returning`、多列 keyset 游标。`cursorPage` 仅支持主键游标；连接支持 2–4 张表。向量功能当前只支持 PostgreSQL 的 pgvector `vector(n)`（`halfvec` / `sparsevec` / `bit` 暂未覆盖）。SQLite 不支持 pgvector、range、`FOR UPDATE`、`EXPLAIN ANALYZE`、`ALTER COLUMN TYPE` 与非 `public`/`main` schema；SQLite 的 `ALTER TABLE ADD COLUMN` 也不能添加 `UNIQUE`/主键列。

---

## 21. 国际化（i18n）

通过 `JasprNextConfig.i18n` 启用国际化；不配置时行为与之前完全一致。

```dart
// jaspr_next.config.dart
import 'package:jaspr_next/server.dart';

import '.jaspr_next/i18n.g.dart'; // 由 jaspr_next codegen 从 i18n/*.json 生成

final config = JasprNextConfig(
  i18n: I18nConfig(
    locales: i18nLocales, // ['en', 'zh']
    defaultLocale: 'en',
    localePrefix: LocalePrefix.asNeeded, // always | asNeeded | never
    localeDetection: true, // URL > Cookie > Accept-Language > 默认语言
    cookieName: 'NJ_LOCALE',
    messages: i18nMessages,
    rtlLocales: {'ar', 'he', 'fa', 'ur'},
  ),
);
```

消息目录位于 `i18n/<locale>.json`，支持嵌套对象（扁平化为点分 key）和 `{name}` 占位符：

```json
{
  "nav": { "home": "首页", "about": "关于" },
  "greeting": "你好，{name}！"
}
```

`jaspr_next codegen`（`dev`/`build` 也会自动执行）会校验 JSON、对缺失 key 输出 warning，并生成 `.jaspr_next/i18n.g.dart`（内嵌 `i18nLocales` / `i18nMessages`，编译后的原生可执行文件无需运行时读取 JSON 文件）。

### 21.1 URL 策略

| `localePrefix` | 默认语言 | 其他语言 |
| --- | --- | --- |
| `asNeeded`（默认） | `/about` | `/zh/about` |
| `always` | `/en/about` | `/zh/about` |
| `never` | `/about`（Cookie / `Accept-Language`） | `/about` |

- 匹配路由前会剥离 locale 前缀：`/zh/blog/hello` 匹配 `lib/app/blog/[slug]/page.dart`，`ctx.locale == 'zh'`，`ctx.path == '/blog/hello'`。
- `asNeeded` 下访问 `/en/about` 会 308 到 `/about`；未加前缀的页面在 `localeDetection` 开启时会根据 Cookie 或 `Accept-Language`（支持 q 值）重定向到对应语言。重定向保留 query，并设置 `Vary: Accept-Language, Cookie`。
- 访问带前缀 URL 会把语言写入 `NJ_LOCALE` Cookie（可通过 `cookieName` 配置）。
- 所有模式都通过 `GET /_nj/locale/<locale>?next=/path` 切换语言（写 Cookie 后 303 跳转），避免 `asNeeded` 切回默认语言时被旧 Cookie 重新重定向回原语言。
- API 路由、静态资源、`/_nj/*` 不做 locale 前缀；`/zh/api/hello` 返回 404。中间件和配置 redirects/rewrites 匹配规范路径（已剥离前缀）；配置重定向的目标会自动本地化。
- 中间件看到的 `nextUrl.pathname` 是规范路径，语言通过 `request.locale` 获取。

### 21.2 上下文与翻译

```dart
final page = PageModule(
  load: (ctx) async {
    ctx.meta.title = ctx.t('nav.about');
    return div([
      h1([Component.text(ctx.t('greeting', {'name': '小明'}))]),
      a([Component.text(ctx.t('nav.blog'))], href: ctx.localizedPath('/blog')),
      a([Component.text('English')], href: ctx.localeSwitchUrl('en')),
    ]);
  },
);
```

- `ctx.locale` / `ctx.locales` / `ctx.defaultLocale`
- `ctx.t(key, [params])` / `ctx.translations`：当前语言 → 默认语言 → key 回退；`{name}` 插值；debug 模式下缺失 key 只 warning 一次。
- `ctx.localizedPath(path, {locale})`：生成带当前/目标语言前缀的路径。
- `ctx.localeSwitchUrl(locale)`：当前页面切换语言的链接（统一指向 `/_nj/locale/<locale>?next=...`，并同步更新 Cookie）。
- Riverpod：`localeProvider`、`translationsProvider`（基于 `requestContextProvider`）。
- `<html lang="...">` 默认使用 `ctx.locale`（`ctx.meta.lang` 可覆盖）；`rtlLocales` 自动输出 `dir="rtl"`（`ctx.meta.dir` 可覆盖）。

### 21.3 与其他能力的配合

- **路由缓存**：缓存 key 包含语言（`page:/about?locale=zh`），不同语言不会串缓存；`revalidatePath('/about')` 会失效所有语言版本。
- **预渲染 / ISR**：每个语言都会生成产物（`about.html`、`zh/about.html` 等），manifest 记录 `locale`；`revalidatePath` / `revalidateTag` 失效所有语言版本；`never` 模式只预渲染默认语言。
- **软导航**：片段响应包含 `locale` / `lang` / `dir`，客户端会更新 `<html lang/dir>` 并在匹配 loading 路由时剥离 locale 前缀。
- **Action / API**：Action 与 API 中可使用 `ctx.locale` 和 `ctx.t`。Action 的语言解析顺序为 Referer 中的 locale 前缀 → Cookie → `Accept-Language`；303 返回时保留本地化 Referer。
- **错误页 / 404**：使用当前语言和 `ctx.t` 渲染。
- `LoadingModule` 没有请求上下文，loading 骨架保持语言无关。

---

## 22. 当前限制

- 客户端组件已支持 Jaspr `@client` + 水合：应用提供 `lib/main.server.dart` / `lib/main.client.dart`，`jaspr_next dev/build` 通过 `jaspr_builder` 生成 `*.options.dart` 并把客户端入口编译为 `main.client.dart.js`；在 `JasprNextConfig.serverOptions` 传入 `defaultServerOptions`。客户端入口使用 `package:jaspr_next/client_runtime.dart` 的 `runJasprNextClient()` 后，软导航、router cache/prefetch、history/scroll、loading、action 表单和 error reset 由 Jaspr 客户端路由接管；无客户端入口时保留原生 JS 运行时。软导航插入的新 `@client` island 会通过重挂客户端根水合（已有 island 状态会重置）；拦截路由支持基于来源路径的软导航、平行路由 slot 支持软导航替换；弹窗关闭语义与布局内状态保持仍待完善，见 `docs/nextjs_parity.md`。
- i18n 消息插值目前只支持 `{name}` 占位符，不含 ICU 复数/选择与日期/数字格式化；`LoadingModule` 骨架与语言无关。
- `loading.dart` 是页面级（最近祖先），不支持按布局独立 loading。流式 SSR 和软导航期间的 `Document.head` 标签替换尚未实现。
- 当前客户端产物为 `main.client.dart.js` 加按 `@client` 组件延迟加载的 chunk；按路由拆分与 dev HMR 在 Next.js 兼容计划中继续完善。
- `JasprNextConfig.streaming = true` + `Suspense` 支持 shell 先发、边界乱序/嵌套内容后续分块；`PrerenderConfig(partial: true)` 支持静态 shell + 每请求流式动态洞。deferred chunk 内客户端组件水合与更复杂的 PPR 缓存语义仍待完善。
- 新增请求 Zone API：`cookies()`、`headers()`、`draftMode()`、`after()`；`fetch()`/`unstableCache()` 支持 tags/revalidate；`PageModule.dynamic/revalidate/fetchCache` 与 `ServerActionsConfig` 已接入。`useActionState` 等客户端 action hooks 仍待实现。
- 新增 `Metadata`/`generateMetadata`、`Image`、`Script`、`Dynamic`、`Font`、`redirect`/`permanentRedirect`/`notFound`；字体构建期自托管、dynamic 自动拆包与图片优化端点仍待完善。
- 新增 Pages Router 基础兼容：`pages/` 路由/API、`_app.dart`、`404/500/error`、`getServerSideProps`/`getStaticProps`/`getInitialProps`；`getStaticPaths` 与 `Head`/`withRouter` 已支持；`_document`（`PagesDocument`）与严格 `fallback: false` 已支持；Pages 专属 router 事件仍待补。
- `jaspr_next dev` 提供浏览器自动重载与运行时错误 overlay；`build` 输出路由数量与客户端 bundle 体积。编译错误 overlay 与增量 HMR 仍待完善。
- 在较慢的机器上 JIT `dart run` 启动慢；`jaspr_next dev` 通过预编译 kernel 快照（`.jaspr_next/dev_server.dill`）加快启动/重启。
- 无 `.jaspr_next` 或 `bin/server.dart` 时 CLI 会给出明确错误；`dev` 需要 `bin/server.dart` 调用 `startJasprNext(...)`（错误信息提示为 `runJasprNext(...)`，但预渲染模式要求 `startJasprNext`）。
