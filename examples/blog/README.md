# blog_example

A [jaspr_next](https://pub.dev/packages/jaspr_next) application with PostgreSQL ORM, middleware, Tailwind and Next.js-style file-system routes.

> Requires Dart 3.13+ (`jaspr 0.24.0-beta.3`).
> The database features require PostgreSQL (`DATABASE_URL`).

```bash
# Install the standalone Tailwind CLI and make sure `tailwindcss` is on PATH.
cp .env.example .env                # edit DATABASE_URL if needed (loaded automatically)
dart pub get
dart run build_runner build          # regenerate ORM code after editing lib/models/
dart run jaspr_next_cli codegen
dart run jaspr_next_cli db generate  # write a typed migration from model metadata
dart run jaspr_next_cli db migrate   # apply pending migrations
dart test
dart run jaspr_next_cli dev          # http://localhost:8080
dart run jaspr_next_cli tailwind     # compile web/styles.tw.css -> web/styles.css
dart run jaspr_next_cli build        # native executable + prerendered pages
dart run jaspr_next_cli start

# Docker deployment
docker build -t blog_example .
docker run -p 8080:8080 -e DATABASE_URL=postgresql://postgres:postgres@host:5432/postgres?sslmode=disable -e NJ_ORM_NODE_ID=1 blog_example
```

`bin/server.dart` is the jaspr_next backend adapter entrypoint (`jaspr_next dev/build/start`); `lib/db.dart` is the database CLI entry (`jaspr_next db ...`).

## Files

- `lib/app/` — Next.js App Router-style routes: `page.dart`, `layout.dart`, `loading.dart`, `error.dart`, `not_found.dart`, `route.dart`
- `lib/app/**/page.dart` — page server component: `load()` reads params/query, calls `lib/data/`, sets metadata and returns the page component (inline in the same file)
- `lib/app/todos/actions.dart` — server actions colocated with the todo route
- `lib/app/api/posts/route.dart`, `lib/app/api/posts/[id]/route.dart` — JSON route handlers backed by `lib/data/`
- `lib/components/post_list.dart` — UI shared by the home and blog pages
- `lib/data/posts.dart`, `lib/data/todos.dart` — database access functions (`getPosts`, `getPostBySlug`, `createPost`, `getTodos`, ...)
- `lib/db.dart` — `Orm` configuration (`DATABASE_URL` via `jaspr_next_env`), cache tags, `ormSession()` and database CLI entry (`jaspr_next db generate|migrate|rollback|status|reset`)
- `lib/models/post.dart`, `lib/models/todo.dart` — `@Table` entities + generated `.g.dart`
- `lib/middleware.dart` — Next.js-style middleware (`NextRequest` / `NextResponse`, matcher), sibling of `lib/app/`
- `i18n/en.json`, `i18n/zh.json` — translation catalogs embedded by `jaspr_next codegen` into `.jaspr_next/i18n.g.dart`
- `bin/server.dart` — jaspr_next server adapter entrypoint
- `analysis_options.yaml` — lints from `package:lints`
- `jaspr_next.config.dart` — framework config (`PORT`, `JASPR_NEXT_DEBUG`)
- `.env.example` — copy to `.env`; loaded by `jaspr_next_env` (shell env vars win)
- `web/styles.tw.css` — Tailwind input
- `tailwind.config.js` — scans `lib/`, `web/`
- `Dockerfile` / `.dockerignore` — multi-stage build producing the `server` and `db` executables (built with `--skip-prerender`)

### Responsibility layout

The scaffold follows the Next.js App Router conventions:

```
lib/
  app/**/page.dart           # PageModule(load: ...) = server component body
  app/**/_components/        # optional route-private components (not routable)
  app/todos/actions.dart     # Server Actions colocated with the segment
  app/**/route.dart          # HTTP adapter: parse request -> data -> response
  components/                # shared UI (post_list.dart)
  data/                      # DAL functions (posts.dart, todos.dart)
  models/                    # jaspr_next_orm entities and generated .g.dart
  db.dart                    # Orm config + ormSession() + db CLI
```

Dependency direction: `app` -> `data` -> `models`; `components` is shared UI;
actions and route handlers also call `data` directly. Pages fetch in `load()`
and pass rows to components as constructor props. Directory names starting with
`_` are private (not routes), so segment-specific widgets can live beside the
page that uses them. Request-scoped services (`ctx.get<T>()`) and Riverpod remain
available, but the example does not use them for page data.
