# jaspr_next

A Next.js-style file-system backend framework for Dart and [Jaspr](https://pub.dev/packages/jaspr) (`jaspr 0.24.x`, Dart 3.13+), built on `shelf`.

## Packages

| Path | Purpose |
| --- | --- |
| `packages/jaspr_next` | Runtime: shelf handler, routing, contexts, rendering adapter, actions, cache, Riverpod bridge |
| `packages/jaspr_next_env` | Next.js-style `.env` loader (`loadEnvConfig`, `parseDotenv`, `env()` helper); no runtime dependencies |
| `packages/jaspr_next_middleware` | Standalone Next.js-style middleware primitives (`NextRequest`, `NextResponse`, matchers, headers, cookies, `NextURL`); depends only on `shelf` |
| `packages/jaspr_next_cli` | CLI (`jaspr_next`): create scaffold, route scanner, code generator, dev/build/start, tailwind |
| `packages/jaspr_next_test` | In-process test client for routes |
| `examples/blog` | Complete example app (SSR pages, API, actions, middleware, caching, soft navigation) |

## Create a new app

```bash
# from packages/jaspr_next_cli (or after `dart pub global activate --source path packages/jaspr_next_cli`)
dart run jaspr_next_cli create my_app --framework-path /path/to/jaspr_next

cd my_app
dart pub get
dart test
dart run jaspr_next_cli dev
```

Without `--framework-path` the scaffold uses GitHub git dependencies (`https://github.com/yuen-quinn/jaspr_next.git`, `ref: main`, `path: packages/...`) for the `jaspr_next*` packages. With `--framework-path` it uses local path dependencies for development and also generates `pubspec_overrides.docker.yaml`, which the Dockerfile applies so image builds fetch the same framework commit from the framework repository's git remote and checkout branch instead of the host-only paths. The generated project includes:

- `lib/app/` route tree copied from `examples/blog` (`page.dart`, `layout.dart`, `loading.dart`, `error.dart`, `not_found.dart`, blog/todos routes, `(marketing)/about/page.dart`) and API routes (`api/posts/route.dart`, `api/posts/[id]/route.dart`), plus `lib/middleware.dart` beside it (`NextRequest` / `NextResponse` + matcher)
- `lib/data/posts.dart` / `todos.dart` (DAL functions used by pages, layouts, route handlers and actions), `lib/db.dart` (`Orm` config via `env('DATABASE_URL')` from `jaspr_next_env` + cache tags, `ormSession()` and the database CLI entry for `jaspr_next db ...`), `lib/models/post.dart`/`todo.dart` with pre-generated `.g.dart` files, `lib/components/post_list.dart`, `lib/app/todos/actions.dart`, and `.env.example` (copy to `.env`)
- `jaspr_next_orm` dependency, `jaspr_next_orm_codegen` + `build_runner` dev dependencies
- the standard latest Jaspr project files: `analysis_options.yaml` (`package:lints`), `web/favicon.ico`, `web/images/logo.svg`, and `jaspr: mode: server / styles: standalone` in `pubspec.yaml` (latest `jaspr: ^0.24.0-beta.3`, `lints`)
- `web/styles.tw.css`, `tailwind.config.js` scanning `lib/`, `web/`
- `Dockerfile` and `.dockerignore` (multi-stage `dart:stable` -> `scratch` build producing `build/jaspr_next/server` and `db`)
- `bin/server.dart` boots the jaspr_next backend adapter via `orm.serveWithOrm(...)`; `jaspr_next.config.dart`, tests and README
- pre-generated `.jaspr_next/routes.g.dart` + `lib/.jaspr_next/route_paths.g.dart`

`jaspr_next create` copies `examples/blog` and rewrites its package name and dependencies; update the example to update the scaffold.

`jaspr_next create` refuses a non-empty target directory unless `--force` is passed, sanitizes directory names into valid Dart package names, and reports conflicts/missing module variables during generation.

## Quick start (example app)

```bash
cd examples/blog
# Requires Dart 3.13+ (jaspr 0.24.0-beta.3).
# The blog stores posts and todos in PostgreSQL (`DATABASE_URL` / `TEST_DATABASE_URL`,
# defaulting to the local fixture `postgresql://postgres@127.0.0.1:55432/nj_orm_test`).
cp .env.example .env              # optional: edit DATABASE_URL/PORT; loaded by jaspr_next_env
dart pub get
dart run jaspr_next_cli codegen   # scans lib/ and action files -> .jaspr_next/routes.g.dart
dart run jaspr_next_cli db generate
dart run jaspr_next_cli db migrate
dart test                          # 44 tests (requires PostgreSQL)
dart run jaspr_next_cli dev        # dev server on :8080
dart run jaspr_next_cli build      # native executable + prerendered pages in build/jaspr_next/
dart run jaspr_next_cli start      # run the built server
dart run jaspr_next_cli routes     # print route/action table
dart run jaspr_next_cli tailwind   # compile web/*.tw.css with the tailwindcss CLI
```

Docker deployment (blog example, PostgreSQL included):

```bash
docker build -t jaspr-next-blog .        # builds examples/blog without prerender
docker compose up -d --build             # postgres + migrate + app on :8080
```

The project needs a `jaspr_next.config.dart` at the root and a `bin/server.dart`:

```dart
// bin/server.dart
import '../.jaspr_next/routes.g.dart';
import 'package:jaspr_next/server.dart';
import '../jaspr_next.config.dart';

Future<void> main() async {
  await startJasprNext(config: config, manifest: buildManifest());
}
```

## Dev reload and build report

`jaspr_next dev` sets `JASPR_NEXT_DEV=1`; rendered pages include a small
`#nj-dev` marker and the client runtime polls `/_nj/dev/version` once per
second. When the dev server restarts, browsers reload automatically. Runtime
errors are shown in a bottom overlay in dev mode.

`jaspr_next build` prints the route counts (App Router + Pages Router) and the
size of `web/main.client.dart.js` in addition to compiling the server and
copying assets. Client source maps are emitted next to the bundle.

## Verification

```bash
# All packages + example tests (PostgreSQL required for examples/blog and orm_basic)
./tool/verify.sh

# Or individually:
(cd packages/jaspr_next_middleware && dart test)
(cd packages/jaspr_next_env && dart test)
(cd packages/jaspr_next && dart test)       # 110 tests
(cd packages/jaspr_next_cli && dart test)   # 18 tests
(cd packages/jaspr_next_orm && dart test)   # 21 tests
(cd examples/blog && dart test)             # 45 end-to-end tests
(cd examples/orm_basic && dart test)        # PostgreSQL + SQLite integration tests
(cd examples/orm_basic && dart test test/sqlite)  # SQLite only
```

`packages/jaspr_next/tool/benchmark.dart` provides an in-process handler benchmark
(API route, cached page, SSR page).

`docs/conformance.md` maps the Next.js parity matrix to these suites, including
a manual browser checklist for hydration, soft navigation, actions, streaming
and dev reload. CI runs `dart analyze` and `dart test` for every package with a
PostgreSQL service.

## File conventions

```
lib/
  app/                         # route root (Next.js `src/app`), config.appDir = 'lib/app'
    layout.dart                # LayoutModule (body only; Document is built by the framework)
    page.dart                  # PageModule: load() fetches data and returns the page component
    error.dart                 # ErrorModule
    global_error.dart          # GlobalErrorModule (renders without layouts)
    template.dart              # TemplateModule (wraps the segment)
    not_found.dart             # NotFoundModule
    loading.dart               # LoadingModule (nearest ancestor applies)
    (group)/about/page.dart    # route groups don't affect the URL
    blog/
      layout.dart              # layout load()/render() inline
      loading.dart             # LoadingModule (nearest ancestor applies)
      page.dart                # load() -> getPosts() -> PostList(posts: posts)
      [slug]/page.dart         # PrerenderConfig + load() -> BlogPostPage(post: post)
      [slug]/not_found.dart
    docs/[[...slug]]/page.dart # optional catch-all segment
    @modal/page.dart         # parallel route slot (URL unchanged)
    @modal/default.dart      # slot fallback when unmatched
    feed/(..)photo/[id]/page.dart # intercepting route mapped to /photo/[id]
    sitemap.dart             # SitemapModule -> /sitemap.xml
    robots.dart              # RobotsModule -> /robots.txt
    manifest.dart            # WebManifestModule -> /manifest.webmanifest
    todos/
      page.dart                # load() -> getTodos() -> TodosPage(todos: todos)
      actions.dart             # colocated ServerAction variables for this segment
    api/posts/route.dart       # ApiRouteModule (file-system route handler)
    api/posts/[id]/route.dart
  components/                  # shared UI (post_list.dart)
  data/                        # DAL: database-backed query/mutation functions
  db.dart                      # Orm config, ormSession() and the database CLI entry
  middleware.dart              # MiddlewareModule (sibling of app/, Next.js-style matcher/config)
  models/                      # jaspr_next_orm entities + generated .g.dart
  orm/                         # generated migrations
web/                           # static assets served at /
```

### Next.js-style boundaries

Route segments own their data loading and UI, as in the Next.js App Router:

- Parallel slots live in `@slot/` directories; layouts read them with
  `ctx.slot('slotName')`, and `@slot/default.dart` renders when no slot page
  matches. Intercepting directories `(.)`/`(..)`/`(..)(..)`/`(...)` map to
  their target URL while keeping their real layout chain; direct requests
  prefer the non-intercepting route.
- `loading.dart` is collected along the whole segment chain and all loading
  templates are embedded for soft navigation. Error pages can include
  `errorResetButton()` to retry the segment from the client runtime.
- Metadata route modules: `sitemap.dart` (`SitemapModule`),
  `robots.dart` (`RobotsModule`) and `manifest.dart` (`WebManifestModule`)
  are generated into `/sitemap.xml`, `/robots.txt` and
  `/manifest.webmanifest`.
- `lib/app/**/page.dart` is the route's server component. `PageModule(load: ...)`
  reads `ctx.params` / `ctx.query`, calls `lib/data/`, sets `ctx.meta`, and
  returns a component built from that data. Small page components stay in the
  same file; route-private widgets can go in `app/<segment>/_components/`
  (directories starting with `_` are not routes).
- `layout.dart`, `loading.dart`, `error.dart`, `not_found.dart` and `route.dart`
  keep their Next.js special-file roles. Layout loading also stays inline.
- Server Actions live next to the segment that uses them
  (`app/todos/actions.dart`). Shared actions can live in `lib/actions/<name>.dart`.
  The scanner registers every top-level `@serverAction` variable under `lib/`.
- `lib/data/` owns database access (`getPosts`, `getPostBySlug`, `createPost`,
  ...). Pages, layouts, route handlers and actions call those functions; route
  handlers only parse HTTP input and serialize responses.
- `lib/components/` holds UI shared by multiple routes. Components receive data
  through constructor arguments and pass it down as props; request-scoped
  providers stay available for locale/cookies, not for stashing database rows.
- `lib/models/` contains the ORM entities and generated files. There is no
  global `features/`, `services/` or `shared/` layer.

The scaffold (`examples/blog`) is intentionally small. `jaspr_next create`
copies `examples/blog`, so update the example and its README to update the
scaffold defaults.

Every special file exports a top-level variable with a fixed name:

```dart
// lib/app/blog/[slug]/page.dart
final page = PageModule(
  cache: const RouteCache(tags: {'posts'}), // optional route-level cache
  load: (ctx) async {
    final post = await getPostBySlug(ctx.params['slug']!);
    if (post == null) throw NotFound();
    ctx.meta.title = post.title;
    ctx.meta.description = post.summary;
    return BlogPostPage(post: post);
  },
);
```

```dart
// lib/app/blog/layout.dart — load() runs concurrently with the page
final layout = LayoutModule(
  load: (ctx) async => (await getPosts()).length,
  render: (ctx, child, data) => section([
    h2([Component.text('Blog ($data posts)')]),
    child,
  ]),
);
```

```dart
// lib/app/api/posts/[id]/route.dart
final route = ApiRouteModule(
  get: (req) async => ApiResponse.json(
    (await getPostById(req.params['id']!))?.toJson(),
  ),
  patch: (req) async { ... },
);
```

```dart
// lib/app/blog/loading.dart — shown inside the page segment during soft navigation
final loading = LoadingModule(() => div(classes: 'loading', [
  p([Component.text('Loading blog…')]),
]));
```

```dart
// lib/app/template.dart — wraps the segment (and remounts on navigation in Next.js)
final template = TemplateModule((ctx, child) => div([
  Component.text('Template'),
  child,
]));
```

```dart
// lib/app/global_error.dart — root error boundary rendered without layouts
final globalError = GlobalErrorModule(
  (ctx) => div([Component.text('Global error: ${ctx.error}')]),
);
```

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

Use `actionUrl(createTodo)` as an HTML form `action`. Form posts (`application/x-www-form-urlencoded`) get a `303` redirect back to the referer; JSON posts (`content-type: application/json` or `x-nj-action: 1`) get `{"ok": true, "result": ...}`. Actions receive the full request context (`ctx.get<T>()`, cookies, `setCookie`, `revalidateTag`, ...).

### Progressive enhancement in the browser

Without JavaScript the form works natively (POST → 303 → full page load). When `/_nj/client.js` is loaded, the client runtime intercepts forms whose `action` targets `/_nj/action/...`:

- submits them with `fetch` (`application/x-www-form-urlencoded`, `x-nj-action: 1`) and shows the progress bar;
- on success soft-refreshes the current page (or follows a `{"redirect": "..."}` response from a thrown `Redirect`);
- on a JSON error (e.g. `400` from `BadRequest` in `ActionArgs`) renders an inline `<p data-nj-action-error>` inside the form and dispatches `jasprnext:action-error`;
- on network/non-JSON failures falls back to a native `form.submit()`;
- skips forms with `data-nj-reload`, non-POST, non-`_self` target, or `multipart/form-data` enctype.

The runtime also exposes `window.jasprNext`:

```js
await window.jasprNext.invokeAction('createTodo', { title: 'From JS', done: true });
window.jasprNext.refresh();        // soft-refresh the current page
window.jasprNext.navigate('/blog'); // soft-navigate to another page
```

`window.jasprNext.invokeAction(name, args)` POSTs a JSON object to `/_nj/action/<name>`, returns the action result, follows redirects, and throws an `Error` with `.status` / `.data` on failure.

## Config

```dart
final config = JasprNextConfig(
  appDir: 'lib/app',
  port: 8080,
  webDir: 'web',
  prerenderDir: 'static', // prerendered pages + _manifest.json
  debug: false,
  enableClientRuntime: true, // injects /_nj/client.js for soft navigation
  // Optional request-scoped services for ctx.get<T>(); the Next.js-style
  // example calls lib/data/ directly instead.
  services: (ctx) => {AppConfig: appConfig},
  riverpodOverrides: (ctx) => [/* extra Provider overrides */],
  redirects: [RedirectRule(from: '/old/:id', to: '/blog/:id', permanent: true)],
  rewrites: [RewriteRule(from: '/docs/:path*', to: '/blog/:path*')],
  headers: [HeaderRule(source: '/:path*', headers: {'x-powered-by': 'jaspr_next'})],
);
```

## Middleware (Next.js-style)

`lib/middleware.dart` exports a root `MiddlewareModule`. The handler receives a
`NextRequest` and returns `null`, a shelf `Response`, or a `NextResponse`.
The `examples/blog` app and the `jaspr_next create` scaffold both ship a working
middleware (response headers, cookies, redirect/rewrite, request header
forwarding) with a matcher.
The middleware primitives live in the standalone `packages/jaspr_next_middleware`
package (it depends only on `shelf`; `package:jaspr_next/server.dart`
re-exports it):

```dart
// lib/middleware.dart
import 'package:jaspr_next/server.dart';
// or standalone: import 'package:jaspr_next_middleware/jaspr_next_middleware.dart';

final middleware = MiddlewareModule(
  (request) async {
    // Read cookies / headers / URL like Next.js.
    if (!request.cookies.has('session') && request.nextUrl.pathname.startsWith('/dashboard')) {
      final url = request.nextUrl.clone()..pathname = '/login';
      url.searchParams.set('from', request.nextUrl.pathname);
      return NextResponse.redirect(url);
    }

    if (request.nextUrl.pathname == '/old-api') {
      return NextResponse.rewrite(
        request.nextUrl.clone()..pathname = '/api/items',
      );
    }

    // Forward modified request headers to pages, API routes and actions.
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

### `NextRequest`

- `nextUrl`: mutable `NextURL` (`pathname`, `searchParams` with
  `get/getAll/set/append/delete`, `search`, `hash`, `host`, `origin`, `href`,
  `clone()`, `toUri()`).
- `headers`: case-insensitive `NextHeaders` (`get/set/append/has/delete` and
  `Map` access). Mutations are forwarded downstream automatically, and are
  visible to pages/APIs through `ctx.headers` / `ctx.header(...)`.
- `cookies`: `RequestCookies` (`get(name)?.value`, `getAll`, `has`, `set`,
  `delete`, plus `cookies['name']`). Mutations update the downstream `cookie`
  header.
- `url`, `method`, `ip`, `host`, and everything from `RequestContext`
  (`ctx.path`, `ctx.locals`, `ctx.get<T>()`, `ctx.memo`, `ctx.setHeader`,
  `ctx.setCookie`, ...).

### `NextResponse`

- `NextResponse.next({NextRequestInit? request})`: continue to the matched
  page/API route. Pass `request: NextRequestInit(headers: {...})` to merge
  explicit request headers.
- `NextResponse.rewrite(destination, {NextRequestInit? request})`: route
  internally to another path (String, `Uri` or `NextURL`) while keeping the
  browser URL unchanged. `ctx.path`, `ctx.query`, params and `ctx.nextUrl`
  reflect the rewritten target; `ctx.uri` / `ctx.request.requestedUri` keep the
  original URL.
- `NextResponse.redirect(url, {int status = 307})`: redirect (`url` may be a
  String, `Uri` or `NextURL`).
- `NextResponse.json(body, {int status = 200, Map<String, String>? headers})`:
  short-circuit with a JSON response.
- `NextResponse(status, body: ..., headers: ...)`: custom short-circuit response.

Every `NextResponse` exposes mutable `headers` (`NextHeaders`) and `cookies`
(`ResponseCookies` with `set` supporting `path`, `domain`, `maxAge`, `expires`,
`httpOnly`, `secure`, `sameSite`, `priority`, `partitioned`, and `delete`).
Response headers/cookies are merged into the final response, including for
`next()` and `rewrite()`.

### Matchers

`matcher` (or `config: const MiddlewareConfig(matcher: ...)`) accepts a
single string, a list of strings / `MiddlewareMatcher`, or `null` to match all
requests. Patterns use Next.js path-to-regexp syntax:

- `/about/:path*` (`:path*` matches zero or more segments, `:path+` one or
  more, `:path?` optional, `:id(\d+)` custom regex)
- raw regex groups such as `/((?!api|_nj).*)` or `/:path((?!health).*)`
- `MiddlewareMatcher.has` / `.missing` conditions: `MiddlewareCondition.header`,
  `.cookie`, `.query` and `.host`; `value` is a regular expression.

Matchers run on `request.nextUrl.pathname` before the handler is invoked.
Legacy middleware returning `null` / shelf `Response` / throwing `Redirect`, and
using `ctx.setHeader` / `ctx.locals`, keeps working.

## Pages Router compatibility

Projects can keep Next.js-style Pages Router files alongside `lib/app`:

```
pages/
  _app.dart                 # PagesApp wrapper
  404.dart                  # PagesPage, variable notFoundPage
  500.dart                  # PagesPage, variable errorPage
  index.dart                # PagesPage, variable page
  about.dart
  blog/[slug].dart
  api/hello.dart            # ApiRouteModule, variable route
```

```dart
// pages/about.dart
final page = PagesPage(
  getServerSideProps: (ctx) async => PagesResult.props({'name': 'About'}),
  build: (ctx, props) => div([Component.text('${props['name']}')]),
);
```

`getServerSideProps`, `getStaticProps`, `getStaticPaths` and
`getInitialProps` are supported; `getStaticProps` results are cached in-memory
and `getStaticPaths` paths are prerendered by `jaspr_next build`. App Router
routes take precedence over Pages Router routes, which act as a fallback.
`Head` provides `next/head`-style title/meta injection, and `useRouter` /
`withRouter` are available from `package:jaspr_next/client.dart`. `_document.dart` is supported through `PagesDocument` (lang, head, html/body
attributes, body wrapper). Pages-specific router events remain partial.

## Metadata, Image, Script and navigation

Pages can declare static or generated metadata:

```dart
final page = PageModule(
  metadata: const Metadata(
    description: 'Blog index',
    icons: [IconLink('/icon.png')],
    openGraph: OpenGraphMetadata(title: 'Blog', images: [OpenGraphImage('/og.png')]),
  ),
  generateMetadata: (ctx) async => Metadata(title: await postTitle(ctx)),
  load: ...,
);
```

Public APIs in `package:jaspr_next/server.dart`:

- `Image(src, alt: ..., sizes: ..., loader: ...)` — responsive `srcset`/`sizes`,
  lazy/eager loading; a custom `loader` produces optimized URLs.
- `Script(src, strategy: ScriptStrategy.lazyOnload)` — script loading strategy.
- `Dynamic(loader: ..., loading: ..., ssr: false)` — lazy component loader.
- `Font.google(...)` / `Font.local(...)` — font declarations with `head` components
  and `className`.
- `redirect(url)`, `permanentRedirect(url)`, `notFound()` — Next.js-style
  navigation helpers for pages, layouts, route handlers and actions.
- `Link`, `usePathname`, `useSearchParams`, `useParams` from
  `package:jaspr_next/client.dart`.

## Data fetching, cache and server actions

### Ambient request APIs

Inside pages, layouts, route handlers and actions:

```dart
final session = cookies().get('session')?.value;
final tenant = headers().get('x-tenant');
if (draftMode().isEnabled) { /* ... */ }
after(() async { await audit(session); });
```

These helpers use the current request zone. `cookies()` / `headers()` /
`draftMode()` mark the request as dynamic.

### Cached fetch

```dart
final response = await fetch(
  'https://api.example.com/posts',
  options: const FetchOptions(
    cache: FetchCacheMode.forceCache,
    revalidate: Duration(minutes: 5),
    tags: {'posts'},
  ),
);
final posts = response.json();
```

`auto` caches only when `revalidate` or `tags` is provided; `forceCache`
caches until invalidated; `noStore` bypasses the cache. Use
`revalidateTag('posts')` / `revalidatePath('/blog')` from actions or route
handlers. `unstableCache(compute, keys, tags: ..., revalidate: ...)` wraps
arbitrary computations.

### Segment config

```dart
final page = PageModule(
  dynamic: RouteDynamic.forceDynamic, // skip route cache/static rendering
  revalidate: const Duration(minutes: 1), // default route cache TTL
  fetchCache: RouteFetchCache.forceCache, // default for fetch()
  load: ...,
);
```

### Server action limits

```dart
final config = JasprNextConfig(
  serverActions: const ServerActionsConfig(
    bodySizeLimit: 256 * 1024,
    allowedOrigins: {'https://admin.example.com'},
  ),
);
```

Oversized bodies return `413`, disallowed origins `403`, and unexpected action
errors include a `digest` in the JSON response.

## Streaming SSR and Suspense

Enable streaming per app:

```dart
final config = JasprNextConfig(streaming: true, /* ... */);
```

Wrap asynchronous UI in `Suspense` (server-only):

```dart
final page = PageModule(
  load: (ctx) async => div([
    h1([Component.text('Posts')]),
    Suspense(
      fallback: div([Component.text('Loading posts…')]),
      child: () async => PostList(posts: await getPosts()),
    ),
  ]),
);
```

With streaming enabled, the server sends the document shell (including the
fallback) first, then streams each resolved boundary as an HTML chunk with an
inline swap script, and finally closes `</body></html>`. Boundaries resolve in
completion order (nested boundaries after their parent) and exceptions keep the
fallback and are logged. Streaming is skipped for soft-navigation fragments and
route-cached pages. Client components inside deferred chunks are not hydrated in
place yet.

### Partial Prerendering

`PrerenderConfig(partial: true)` stores only the streaming shell at build time;
Suspense holes are rendered and streamed per request:

```dart
final page = PageModule(
  prerender: const PrerenderConfig(partial: true),
  load: (ctx) async => Suspense(
    fallback: div([Component.text('Loading…')]),
    child: () async => PostList(posts: await getPosts()),
  ),
);
```

Requires `JasprNextConfig.streaming = true`. The stored shell is served with
`x-jasprnext-ppr: HIT`.

## Static generation and ISR

Opt a page in from its `PageModule`:

```dart
// static route: one page
final page = PageModule(
  prerender: const PrerenderConfig(),
  load: ...,
);

// dynamic route: build-time paths + 5 minute ISR
final page = PageModule(
  prerender: PrerenderConfig(
    paths: () async => [{'slug': 'hello'}, {'slug': 'actions'}],
    revalidate: const Duration(minutes: 5),
    tags: {'posts'}, // invalidated by revalidateTag('posts')
  ),
  load: ...,
);
```

`jaspr_next build` compiles `bin/server.dart`, then runs the compiled server with `JASPR_NEXT_PRERENDER_OUT=<build>/static`; `startJasprNext` detects that variable, renders every prerender page, and exits. The result is:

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

At runtime the handler loads `static/_manifest.json` (or `JASPR_NEXT_PRERENDER_DIR` / `config.prerenderDir`) and serves exact-path prerendered HTML for GET/HEAD before dynamic routing, with:

- `x-jasprnext-prerender: HIT` for fresh pages;
- `x-jasprnext-prerender: STALE` when `revalidate` has elapsed or on-demand invalidation happened — the stale page is served immediately and regenerated in the background (single-flight per path), then the file and manifest are atomically replaced;
- soft-navigation requests (`x-jasprnext-nav: 1`) bypass prerendered HTML and get a page fragment instead.

Redirects, rewrites, middleware, cookies and config headers still apply to prerendered responses. Query strings are ignored by the prerender lookup. Calling `revalidatePath('/blog')` (e.g. from an action or API route) invalidates the in-memory route cache and marks every prerendered page at `/blog` and below stale; `revalidateTag('posts')` marks prerendered pages whose `PrerenderConfig.tags` contains `posts` stale. The next request serves stale HTML and regenerates it in the background (running middleware with a clean GET request, matching build-time prerendering). `revalidatePath('/blog/hello')` only affects that page.

## Typed route paths

Codegen also writes `route_paths.g.dart` with a `RoutePaths` class built from the page routes (inside `lib/.jaspr_next/` when routes live under `lib/`, which includes the default `lib/app/`, otherwise `.jaspr_next/`):

```dart
import 'package:my_app/.jaspr_next/route_paths.g.dart';

a([Component.text(post.title)], href: RoutePaths.blogSlug(post.slug));
a([Component.text('Blog')], href: RoutePaths.blog);
```

```dart
abstract final class RoutePaths {
  static const String home = '/';
  static const String blog = '/blog';
  static String blogSlug(String slug) => '/blog/${Uri.encodeComponent(slug)}';
}
```

Dynamic parameters are URL-encoded; catch-all parameters keep their slashes (`a/b` → `/files/a/b`). Duplicate helper names are reported as codegen errors. The file is dependency-free, so page/layout files can import it without creating a cycle with the route manifest.

## Riverpod (available by default)

`jaspr_next` depends on `jaspr_riverpod: ^0.5.0-beta-1` and re-exports it from `package:jaspr_next/server.dart`. Every page render (full document and soft-navigation fragments) is wrapped in a request-scoped `ProviderScope`, with `requestContextProvider` overridden to the current `RequestContext`.

The example passes rows from `load()` into page components as props (Next.js Server Component style). Providers remain available when a page needs request-scoped state:

```dart
// lib/providers.dart
final postsProvider = FutureProvider<List<Post>>((ref) => getPosts());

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

- `context.watch` / `context.read` / `context.refresh` etc. work inside any page component and layout component.
- Extra overrides can be supplied per request through `JasprNextConfig.riverpodOverrides` (returns `List<Override>`).
- API routes and server actions can use providers through `createRequestProviderContainer(ctx)` (also bound to `requestContextProvider`).
- Each render gets a fresh container, so cached/route data never leaks between requests.

## Internationalization (i18n)

Add an `I18nConfig` to `JasprNextConfig` to enable locale-prefixed routing, locale detection and translation lookups. Without `i18n`, request handling is unchanged.

```dart
// jaspr_next.config.dart
import 'package:jaspr_next/server.dart';

import '.jaspr_next/i18n.g.dart'; // generated by `jaspr_next codegen` from i18n/*.json

final config = JasprNextConfig(
  i18n: I18nConfig(
    locales: i18nLocales, // ['en', 'zh']
    defaultLocale: 'en',
    localePrefix: LocalePrefix.asNeeded, // always | asNeeded | never
    localeDetection: true, // URL > cookie > Accept-Language > default
    cookieName: 'NJ_LOCALE',
    messages: i18nMessages, // nested or flat dotted keys, embedded by codegen
    rtlLocales: {'ar', 'he', 'fa', 'ur'},
  ),
);
```

Catalogs live in `i18n/<locale>.json` (nested JSON is flattened to dotted keys):

```json
{
  "nav": { "home": "Home", "about": "About" },
  "greeting": "Hello, {name}!"
}
```

`jaspr_next codegen` (also run by `dev`/`build`) scans `i18n/*.json`, validates JSON, warns about keys missing in some locales, and writes `.jaspr_next/i18n.g.dart` with `i18nLocales` and `i18nMessages` embedded in Dart (so compiled binaries need no runtime catalog files).

### Locale routing

| `localePrefix` | Default locale | Other locales |
| --- | --- | --- |
| `asNeeded` (default) | `/about` | `/zh/about` |
| `always` | `/en/about` | `/zh/about` |
| `never` | `/about` (cookie / `Accept-Language`) | `/about` |

- The locale prefix is stripped before route matching: `/zh/blog/hello` renders `lib/app/blog/[slug]/page.dart` with `ctx.locale == 'zh'` and `ctx.path == '/blog/hello'`.
- `asNeeded` redirects `/en/about` → `/about`; unprefixed pages redirect to the detected locale (cookie or `Accept-Language`, q-values supported) when `localeDetection` is enabled. Redirects preserve query strings and set `Vary: Accept-Language, Cookie`.
- Visiting a prefixed URL remembers the locale in the `NJ_LOCALE` cookie (configurable via `cookieName`).
- All prefix modes switch locale through `GET /_nj/locale/<locale>?next=/path`, which sets the cookie and redirects (avoids stale-cookie redirects when switching back to the default locale in `asNeeded` mode).
- API routes, static assets and `/_nj/*` are never localized; `/zh/api/hello` returns 404. Middleware and config redirect/rewrite rules match the canonical (prefix-stripped) path; config redirect targets are localized automatically.
- Middleware sees the canonical `nextUrl.pathname` and the resolved locale on `request.locale`.

### Context and translations

```dart
final page = PageModule(
  load: (ctx) async {
    ctx.meta.title = ctx.t('nav.about');
    return div([
      h1([Component.text(ctx.t('greeting', {'name': 'Alex'}))]),
      a([Component.text(ctx.t('nav.blog'))], href: ctx.localizedPath('/blog')),
      a([Component.text('中文')], href: ctx.localeSwitchUrl('zh')),
    ]);
  },
);
```

- `ctx.locale`, `ctx.locales`, `ctx.defaultLocale`
- `ctx.t(key, [params])` / `ctx.translations`: current locale → default locale → key fallback; `{name}` placeholders; debug logs missing keys once.
- `ctx.localizedPath(path, {locale})`: builds a prefixed path for the current/target locale.
- `ctx.localeSwitchUrl(locale)`: link to the current page in another locale (always uses `/_nj/locale/<locale>?next=...` and updates the locale cookie).
- Riverpod: `localeProvider` and `translationsProvider` (bound to `requestContextProvider`).
- `<html lang="...">` defaults to `ctx.locale` (`ctx.meta.lang` overrides it); `dir="rtl"` is set automatically for `rtlLocales` (`ctx.meta.dir` overrides it).

### Integration behavior

- **Route cache**: cache keys include the locale (`page:/about?locale=zh`), so locales never share HTML. `revalidatePath('/about')` invalidates all locale variants.
- **Prerender / ISR**: every locale is prerendered (`about.html`, `zh/about.html`, ...); manifest entries record `locale`. `revalidatePath`/`revalidateTag` invalidate all locale variants; `never` mode prerenders the default locale only.
- **Soft navigation**: fragments include `locale`, `lang` and `dir`; the client updates `<html lang/dir>` and strips locale prefixes when matching loading routes.
- **Actions / API**: `ctx.locale` and `ctx.t` work inside actions and API routes. Actions resolve the locale from the referer's locale prefix, then cookie/`Accept-Language`; the 303 redirect preserves the localized referer.
- **Error / not-found pages**: rendered with the current locale and `ctx.t`.
- `LoadingModule` has no request context, so loading skeletons remain locale-neutral.

## Tailwind (default)

The framework depends on `jaspr_riverpod`; an app only needs it as a direct dependency when it defines its own providers. Tailwind is compiled directly with the standalone `tailwindcss` CLI (no `jaspr_tailwind` builder):

```yaml
dependencies:
  jaspr: ^0.24.0-beta.3
dev_dependencies:
  build_runner: ^2.15.1
```

Setup:

1. `web/styles.tw.css` with `@import "tailwindcss";`
2. `tailwind.config.js` with `content: ['./{lib,web}/**/*.dart']` (covers `lib/app/` and shared `lib/` code)
3. Link `/styles.css` in the root layout (`Document.head`)
4. Install the standalone `tailwindcss` CLI on your PATH

`jaspr_next tailwind` runs `tailwindcss --input web/<name>.tw.css --output web/<name>.css` for each `web/**.tw.css` file. `jaspr_next build` and `jaspr_next dev` run this step automatically (and again on changes in dev). If the `tailwindcss` CLI is missing, the step prints a warning and is skipped; if no `.tw.css` files exist it is a no-op.

## Request pipeline

`normalize -> redirect/rewrite rules -> middleware (matcher, next/rewrite/redirect/json) -> static assets -> /_nj endpoints -> one unified route match -> page/API plan -> materialize`.

- One `PathPattern` handles `[slug]`, `[...rest]`, `:slug`, `:path*`.
- All responses are `ResponsePlan`s (`RenderedPlan`, `RawPlan`, `RedirectPlan`, `PlainPlan`); `_materialize` is the only place that converts a plan to a shelf `Response` and merges middleware/page/cookie/config headers.
- Each render attempt (page chain, error page, not-found page) gets a fresh `RenderScope`; a failed page's `meta`/headers/cookies never leak into `error.dart` or `not_found.dart`.
- `RequestContext` (params, locals, services, memo) is shared across middleware, pages, APIs and actions.
- Jaspr server APIs are isolated in `JasprRenderer`.

## Soft navigation

Full HTML documents wrap every layout/page segment with comment markers:

```html
<!--nj:s:layout:blog--> ... <!--nj:s:page:blog/[slug]--> ... <!--nj:e:page:blog/[slug]--> ... <!--nj:e:layout:blog-->
```

`<script src="/_nj/client.js" defer>` intercepts same-origin link clicks and sends:

```
GET /blog/actions
X-JasprNext-Nav: 1
X-JasprNext-Segments: <encodeURIComponent(JSON.stringify(["layout:", "layout:blog", "page:blog/[slug]"]))>
```

The server finds the shared layout prefix and renders only the changed subtree as a fragment, replying:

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

The client replaces the marked segment in place, updates `document.title` / `<meta>`, calls `history.pushState`, and falls back to a normal navigation for errors, redirects, 404s or non-JSON responses. A progress bar is shown while a navigation is in flight. Add `data-nj-reload` to a link to opt out.

### Loading skeletons

Every page route inherits its nearest `loading.dart` (walking up the directory chain, root included). At full-document render the framework embeds the (once-rendered) skeletons as `<template data-nj-loading="loading:blog">` and a route table:

```html
<script type="application/json" id="nj-routes">[{"path":"/blog/[slug]","loading":"loading:blog"}, ...]</script>
```

Before a soft navigation fetches the target, the client matches `location.pathname` against that table (most specific route first), swaps the current page segment content for the skeleton, and then replaces the segment with the real response. Routes without a loading fallback keep the current page visible with the progress bar. Loading modules take no request context and their rendered HTML is cached for the lifetime of the process.

## Caching

- Data cache: `cached('key', compute, tags: {'posts'}, ttl: Duration(minutes: 5))`.
- Route cache: opt in with `PageModule(cache: RouteCache(ttl: ..., tags: {...}))`; cached per `page:<path>[?query]` on GET/HEAD.
- `revalidateTag('posts')` invalidates tagged data and route entries.
- `revalidatePath('/blog')` invalidates cached pages at `/blog` and below; `revalidatePath('/blog/hello')` only that page.
- `CacheStore` is an interface; bind another backend with `configureCacheStore`. The default `MemoryCacheStore` is bounded (`MemoryCacheStore(maxEntries: 1000)`, LRU eviction; configure via `configureCacheStore(MemoryCacheStore(maxEntries: ...))`). Errors are never cached.
- Page routes only accept `GET` and `HEAD`; other methods get `405` with `Allow: GET, HEAD`. `HEAD` responses keep headers (including `Content-Length`) and omit the body.

## Client components and hydration

Interactive UI is written with Jaspr client components annotated with `@client`
(`package:jaspr/jaspr.dart`) and compiled to JavaScript:

```dart
// lib/components/counter.dart
@client
class Counter extends StatefulComponent {
  const Counter({super.key, this.initial = 0});
  final int initial;
  // ...
}
```

The app ships two entrypoints:

- `lib/main.server.dart` exposes the route tree to `jaspr_builder`; the generated
  `lib/main.server.options.dart` registers every `@client` component and injects
  the compiled client script into SSR documents.
- `lib/main.client.dart` initializes `defaultClientOptions` from
  `lib/main.client.options.dart` and runs `ClientApp()`.

Pass the generated options to the framework in `jaspr_next.config.dart`:

```dart
import 'package:my_app/main.server.options.dart';

final config = JasprNextConfig(
  serverOptions: defaultServerOptions,
  // ...
);
```

`jaspr_next codegen` also generates `lib/.jaspr_next/server_sources.g.dart` so
new routes and components are discovered automatically. `jaspr_next dev` and
`jaspr_next build` run `build_runner` (`jaspr_builder`) and compile
`lib/main.client.dart` to `main.client.dart.js` (plus deferred chunks) in `web/`
or `build/jaspr_next/web/`. The scaffold includes `jaspr_builder` and
`build_web_compilers` in `dev_dependencies`.

`@client` components are server-rendered first (including props) and hydrated by
the Jaspr client runtime; static server components can be passed as children
without shipping them to the client bundle.

### Jaspr client router

When the app has a client entry (`lib/main.client.dart`), start the browser app
with `runJasprNextClient()` from `package:jaspr_next/client_runtime.dart`:

```dart
import 'package:jaspr_next/client_runtime.dart';
import 'main.client.options.dart';

void main() {
  Jaspr.initializeApp(options: defaultClientOptions);
  runJasprNextClient();
}
```

Components import `package:jaspr_next/client.dart` for the server-safe router
API (`Link`, hooks, `RouteState`, `RouterScope`). The client runtime provides:

- soft navigation for same-origin links (including browser back/forward),
  scroll restoration to the top, and title/meta/lang/dir updates;
- `Link`, `useRouter`, `usePathname`, `useSearchParams`, `useParams` and
  `useSelectedLayoutSegment(s)`;
- 30-second client router cache, hover/focus prefetch for `Link`, and loading
  skeleton replacement using `loading.dart` templates;
- progressive action forms and `window.jasprNext` (`navigate`, `refresh`,
  `reset`, `invokeAction`) backed by the Jaspr runtime;
- `errorResetButton()` for retrying the current segment.

The embedded `/_nj/client.js` runtime remains as a fallback for apps without a
client entrypoint; when the Jaspr runtime is installed it takes over.

## Current limitations

- Soft navigation, progressive action forms and router hooks are handled by the Jaspr client runtime when `runJasprNextClient()` is used; the vanilla `client_runtime.dart` remains as a no-client-entry fallback.
- Soft navigation that inserts new `@client` islands re-mounts the Jaspr client root to hydrate them; client component state in existing islands resets on that transition.
- Intercepting routes are selected for soft navigation based on the source pathname; parallel slots return replacement fragments. Modal close semantics and layout-internal slot state preservation are still partial.
- Streaming resolves Suspense boundaries out of order and supports nested boundaries; PPR stores a static shell and streams dynamic holes. Client components inside deferred chunks are not hydrated in place.
- i18n message interpolation supports `{name}` placeholders only (no ICU plural/select or date/number formatting yet); `LoadingModule` skeletons are locale-neutral.
- `loading.dart` is scanned along the whole segment chain and all loading templates are embedded; per-layout Suspense boundaries tied to each loading file are still limited. Soft navigation updates the main head tags (title/description/meta/lang/dir) but not every `<head>` element.
- Client bundles are currently compiled as a single `main.client.dart.js` plus deferred component chunks; route-level code splitting and incremental HMR are tracked in the parity plan.
- Pages Router support covers `pages/`, `_app`, 404/500/error, APIs and the main data functions; `_document`, `getStaticPaths`/fallback and `next/router` hooks are still missing.
- `next/font` build-time self-hosting, `next/dynamic` automatic code splitting, the built-in image optimizer, `basePath`/`assetPrefix`, staged rewrites and `output: export` remain on the parity roadmap.
- On slow machines JIT `dart run` is slow to start; `jaspr_next dev` precompiles a kernel snapshot (`.jaspr_next/dev_server.dill`) to make restarts faster.
