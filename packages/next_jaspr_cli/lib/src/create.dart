import 'dart:io';

import 'package:path/path.dart' as p;

import 'generator.dart';
import 'model.dart';
import 'scanner.dart';

class CreateResult {
  final Directory directory;
  final String packageName;
  final int pages;
  final int apis;

  const CreateResult({
    required this.directory,
    required this.packageName,
    required this.pages,
    required this.apis,
  });
}

/// Creates a new next_jaspr project scaffold in [target].
Future<CreateResult> createProject({
  required String target,
  String? frameworkPath,
  bool force = false,
}) async {
  final directory = Directory(p.normalize(p.absolute(target)));
  if (directory.existsSync() && !force && directory.listSync().isNotEmpty) {
    throw CodegenException(
      'Directory ${directory.path} is not empty. Use --force to write scaffold files anyway.',
    );
  }
  directory.createSync(recursive: true);
  final packageName = _packageNameFrom(p.basename(directory.path));
  String? frameworkRoot;
  if (frameworkPath != null && frameworkPath.trim().isNotEmpty) {
    frameworkRoot = p.normalize(p.absolute(frameworkPath));
    for (final pkg in const [
      'next_jaspr',
      'next_jaspr_cli',
      'next_jaspr_test',
      'next_jaspr_env',
      'next_jaspr_orm',
      'next_jaspr_orm_codegen',
    ]) {
      if (!Directory(p.join(frameworkRoot, 'packages', pkg)).existsSync()) {
        throw CodegenException('Invalid --framework-path "$frameworkPath": missing packages/$pkg.');
      }
    }
  }
  String dependency(String package) {
    if (frameworkRoot == null) return '  $package: ^0.1.0';
    final path = p.posix.joinAll(p.split(p.join(frameworkRoot, 'packages', package)));
    return '  $package:\n    path: $path';
  }

  final files = <String, String>{
    'pubspec.yaml': _pubspec(
      packageName,
      dependency('next_jaspr'),
      dependency('next_jaspr_env'),
      dependency('next_jaspr_orm'),
      dependency('next_jaspr_cli'),
      dependency('next_jaspr_test'),
      dependency('next_jaspr_orm_codegen'),
    ),
    'next_jaspr.config.dart': _configTemplate,
    'bin/server.dart': _serverTemplate(packageName),
    'bin/db.dart': _dbBinTemplate(packageName),
    'app/layout.dart': _layoutTemplate,
    'app/page.dart': _homePageTemplate(packageName),
    'app/loading.dart': _loadingTemplate,
    'app/not_found.dart': _notFoundTemplate,
    'app/error.dart': _errorTemplate,
    'app/middleware.dart': _middlewareTemplate,
    'app/about/page.dart': _aboutPageTemplate,
    'app/api/hello/route.dart': _apiRouteTemplate,
    'app/api/notes/route.dart': _notesApiTemplate(packageName),
    'lib/db.dart': _dbTemplate(packageName),
    'lib/models/note.dart': _noteModelTemplate,
    'lib/models/note.g.dart': _noteGeneratedTemplate,
    'lib/providers.dart': _providersTemplate,
    'web/styles.tw.css': _twInputTemplate,
    'tailwind.config.js': _tailwindConfigTemplate,
    'test/app_test.dart': _testTemplate(packageName),
    'README.md': _readmeTemplate(packageName),
    '.gitignore': _gitignoreTemplate,
    '.env.example': _envExampleTemplate,
  };
  for (final entry in files.entries) {
    final file = File(p.join(directory.path, entry.key));
    file.parent.createSync(recursive: true);
    file.writeAsStringSync(entry.value);
  }
  final scan = scanProject(directory.path);
  generateProject(scan);
  return CreateResult(
    directory: directory,
    packageName: packageName,
    pages: scan.pages.length,
    apis: scan.apis.length,
  );
}

String _packageNameFrom(String directoryName) {
  var name = directoryName
      .toLowerCase()
      .replaceAll(RegExp(r'[^a-z0-9]+'), '_')
      .replaceAll(RegExp(r'^_+|_+$'), '');
  if (name.isEmpty) name = 'my_app';
  if (RegExp(r'^[0-9]').hasMatch(name)) name = 'app_$name';
  return name;
}

String _pubspec(
  String name,
  String nextJaspr,
  String nextJasprEnv,
  String nextJasprOrm,
  String nextJasprCli,
  String nextJasprTest,
  String nextJasprOrmCodegen,
) => '''
name: $name
description: A next_jaspr application.
version: 0.1.0
publish_to: none
environment:
  # jaspr_tailwind 0.3.6 -> build_modules 5.x currently caps the SDK below 3.13.
  sdk: '>=3.8.0 <3.13.0'
dependencies:
$nextJaspr
$nextJasprEnv
$nextJasprOrm
  jaspr: ^0.23.5
  jaspr_riverpod: ^0.4.6
dev_dependencies:
$nextJasprCli
$nextJasprTest
$nextJasprOrmCodegen
  jaspr_tailwind: ^0.3.6
  build_runner: ^2.4.0
  test: ^1.25.0
''';

const _configTemplate = r'''
import 'package:next_jaspr/server.dart';

NextJasprConfig buildConfig({String prerenderDir = 'static'}) => NextJasprConfig(
      appDir: 'app',
      port: int.tryParse(env('PORT', defaultValue: '8080')) ?? 8080,
      debug: env('NEXT_JASPR_DEBUG', defaultValue: 'true') != 'false',
      webDir: 'web',
      prerenderDir: prerenderDir,
    );

final config = buildConfig();
''';

String _serverTemplate(String packageName) =>
    '''
import 'package:$packageName/db.dart';
import 'package:next_jaspr_orm/next_jaspr.dart';

import '../.next_jaspr/routes.g.dart';
import '../next_jaspr.config.dart';

Future<void> main() async {
  await orm.serveWithOrm(config: config, manifest: buildManifest());
}
''';

String _dbBinTemplate(String packageName) =>
    '''
import 'package:$packageName/db.dart';

Future<void> main(List<String> args) => orm.runCli(args);
''';

const _middlewareTemplate = r'''
import 'package:next_jaspr/server.dart';

final middleware = MiddlewareModule(
  (request) async {
    if (request.nextUrl.pathname == '/admin') {
      return NextResponse.redirect('/');
    }
    request.headers.set('x-tenant', 'demo');
    final response = NextResponse.next();
    response.headers.set('x-middleware', 'on');
    response.cookies.set('visited', '1', path: '/', httpOnly: true, sameSite: 'lax');
    return response;
  },
  matcher: ['/((?!_nj).*)'],
);
''';

const _layoutTemplate = r'''
import 'package:next_jaspr/server.dart';

import '../.next_jaspr/route_paths.g.dart';

final layout = LayoutModule(
  render: (ctx, child, _) => Component.fragment([
    Document.head(
      children: [
        link(rel: 'stylesheet', href: '/styles.css'),
      ],
    ),
    div(classes: 'min-h-screen bg-slate-50 text-slate-800', [
      header(classes: 'border-b border-slate-200 bg-white', [
        nav(classes: 'mx-auto flex max-w-3xl items-center gap-4 px-5 py-4', [
          a(classes: 'font-semibold text-slate-900 hover:text-blue-700', href: RoutePaths.home, [
            Component.text('next_jaspr'),
          ]),
          a(classes: 'text-sm text-blue-700 hover:underline', href: RoutePaths.about, [Component.text('About')]),
        ]),
      ]),
      main_(classes: 'mx-auto max-w-3xl px-5 py-8', [child]),
      footer(classes: 'mx-auto max-w-3xl px-5 pb-10 text-sm text-slate-500', [
        p([Component.text('Built with next_jaspr + Jaspr')]),
      ]),
    ]),
  ]),
);
''';

String _homePageTemplate(String packageName) =>
    r'''
import 'package:__PKG__/providers.dart';
import 'package:next_jaspr/server.dart';

import '../.next_jaspr/route_paths.g.dart';

class HomeGreeting extends StatelessComponent {
  const HomeGreeting({super.key});

  @override
  Component build(BuildContext context) {
    final greeting = context.watch(greetingProvider);
    return p(classes: 'mt-3 text-lg text-slate-700', [Component.text(greeting)]);
  }
}

final page = PageModule(
  load: (ctx) async {
    ctx.meta.title = 'Home';
    ctx.meta.description = 'A next_jaspr application.';
    return section([
      h1(classes: 'text-3xl font-bold tracking-tight text-slate-900', [Component.text('__PKG__')]),
      const HomeGreeting(),
      p(classes: 'mt-6 text-sm', [
        a(classes: 'text-blue-700 hover:underline', href: RoutePaths.about, [Component.text('About')]),
        Component.text(' · '),
        a(classes: 'text-blue-700 hover:underline', href: '/api/hello', [Component.text('API')]),
      ]),
    ]);
  },
);
'''
        .replaceAll('__PKG__', packageName);

const _loadingTemplate = r'''
import 'package:next_jaspr/server.dart';

final loading = LoadingModule(
  () => div(classes: 'animate-pulse text-slate-500', [Component.text('Loading…')]),
);
''';

const _notFoundTemplate = r'''
import 'package:next_jaspr/server.dart';

final notFound = NotFoundModule(
  (ctx) => div([
    h1(classes: 'text-3xl font-bold text-slate-900', [Component.text('404')]),
    p(classes: 'mt-2 text-slate-600', [Component.text('No page at ${ctx.path}.')]),
  ]),
);
''';

const _errorTemplate = r'''
import 'package:next_jaspr/server.dart';

final error = ErrorModule(
  (ctx) => div([
    h1(classes: 'text-3xl font-bold text-slate-900', [Component.text('Something went wrong')]),
    p(classes: 'mt-2 text-slate-600', [
      Component.text(ctx.isProduction ? 'Please try again later.' : '${ctx.error}'),
    ]),
  ]),
);
''';

const _aboutPageTemplate = r'''
import 'package:next_jaspr/server.dart';

final page = PageModule(
  prerender: const PrerenderConfig(tags: {'about'}),
  load: (ctx) async {
    ctx.meta.title = 'About';
    return div([
      h1(classes: 'text-3xl font-bold tracking-tight text-slate-900', [Component.text('About')]),
      p(classes: 'mt-3 text-slate-600', [Component.text('This page is prerendered at build time.')]),
    ]);
  },
);
''';

const _apiRouteTemplate = r'''
import 'package:next_jaspr/server.dart';

final route = ApiRouteModule(
  get: (req) async => ApiResponse.json({'message': 'Hello from next_jaspr'}),
);
''';

String _notesApiTemplate(String packageName) =>
    r'''
import 'package:__PKG__/models/note.dart';
import 'package:next_jaspr/server.dart';

final route = ApiRouteModule(
  get: (req) async {
    final notes = await Notes.all().orderBy((n) => n.createdAt.desc()).toList();
    return ApiResponse.json({
      'notes': [for (final note in notes) note.toJson()],
    });
  },
  post: (req) async {
    final body = await req.json();
    final title = body['title'];
    if (title is! String || title.trim().isEmpty) {
      throw const BadRequest('title is required');
    }
    final note = await Notes.insert(
      NoteInsert(title: title.trim(), body: body['body'] as String? ?? ''),
    );
    revalidateTag('notes');
    return ApiResponse.json(note.toJson(), status: 201);
  },
);
'''
        .replaceAll('__PKG__', packageName);

String _dbTemplate(String packageName) =>
    r'''
import 'package:__PKG__/models/note.dart';
import 'package:next_jaspr_env/next_jaspr_env.dart';
import 'package:next_jaspr_orm/next_jaspr_orm.dart';

String databaseUrl() => env(
  'DATABASE_URL',
  defaultValue: 'postgresql://postgres@127.0.0.1:5432/postgres?sslmode=disable',
);

final orm = Orm(
  OrmConfig(
    database: PostgresDatabase(databaseUrl()),
    tables: [Notes],
    debug: env('NEXT_JASPR_DEBUG', defaultValue: 'true') != 'false',
    cacheTags: {Notes: const {'notes'}},
  ),
);
'''
        .replaceAll('__PKG__', packageName);

const _noteModelTemplate = r'''
import 'package:next_jaspr_orm/orm.dart';

part 'note.g.dart';

@Table('notes')
class Note {
  const Note({
    required this.id,
    required this.title,
    required this.body,
    required this.createdAt,
  });

  @Id()
  final int id;

  @Column(length: 200)
  final String title;

  @Column()
  final String body;

  @CreatedAt()
  final DateTime createdAt;
}
''';

const _noteGeneratedTemplate = r'''
// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'note.dart';

// **************************************************************************
// OrmGenerator
// **************************************************************************

// ignore_for_file: non_constant_identifier_names
final class $NotesColumns {
  $NotesColumns({this.alias}) {
    id = ColumnRef<int>(
      name: 'id',
      sqlType: SqlType.bigint,
      tableName: 'notes',
      schema: 'public',
      alias: alias,
      primaryKey: true,
      idStrategy: IdStrategy.snowflake,
    );
    title = ColumnRef<String>(
      name: 'title',
      sqlType: SqlType.varchar(200),
      tableName: 'notes',
      schema: 'public',
      alias: alias,
    );
    body = ColumnRef<String>(
      name: 'body',
      sqlType: SqlType.text,
      tableName: 'notes',
      schema: 'public',
      alias: alias,
    );
    createdAt = ColumnRef<DateTime>(
      name: 'created_at',
      sqlType: SqlType.timestamptz,
      tableName: 'notes',
      schema: 'public',
      alias: alias,
      createdAt: true,
    );
  }

  final String? alias;

  late final ColumnRef<int> id;

  late final ColumnRef<String> title;

  late final ColumnRef<String> body;

  late final ColumnRef<DateTime> createdAt;

  List<ColumnRef<dynamic>> get all => [id, title, body, createdAt];
}

final class $NotesTable extends DbTable<Note, $NotesTable, $NotesColumns> {
  $NotesTable({String? alias}) : this._($NotesColumns(alias: alias));

  $NotesTable._(this.cols)
    : super(
        name: 'notes',
        schema: 'public',
        alias: cols.alias,
        columns: cols.all,
      );

  @override
  final $NotesColumns cols;

  @override
  $NotesTable get self => this;

  @override
  $NotesTable as(String alias) => $NotesTable(alias: alias);

  Future<Note?> findByPk(int id) => where((row) => row.id.eq(id)).firstOrNull();

  Future<Note> save(Note entity, {bool cascade = false, OrmSession? session}) =>
      (session ?? OrmSession.current)
          .saveEntity<Note, $NotesTable, $NotesColumns>(
            this,
            entity,
            toInsert: $NoteInsertOf,
            toPatch: $NotePatchOf,
            primaryKeyValues: $NotePkValues,
            cascade: cascade,
            session: session,
          );

  @override
  Note fromRow(Map<String, Object?> row) => Note(
    id: cols.id.decode(row['id']),
    title: cols.title.decode(row['title']),
    body: cols.body.decode(row['body']),
    createdAt: cols.createdAt.decode(row['created_at']),
  );
}

final Notes = $NotesTable();

NoteInsert $NoteInsertOf(Note e) => NoteInsert(title: e.title, body: e.body);
NotePatch $NotePatchOf(Note e) =>
    NotePatch(title: Optional.set(e.title), body: Optional.set(e.body));
List<Object?> $NotePkValues(Note e) => <Object?>[e.id];

final class NoteInsert implements InsertDto<Note> {
  const NoteInsert({required this.title, required this.body});

  final String title;
  final String body;

  @override
  Map<String, Object?> toRow() => {'title': title, 'body': body};
}

final class NotePatch implements PatchDto<Note> {
  const NotePatch({this.title, this.body});

  final Optional<String>? title;
  final Optional<String>? body;

  @override
  Map<String, Object?> toRow() {
    final row = <String, Object?>{};
    if (title != null) {
      row['title'] = title!.isNull ? null : title!.value;
    }
    if (body != null) {
      row['body'] = body!.isNull ? null : body!.value;
    }
    return row;
  }
}

extension NoteOrmJson on Note {
  Map<String, Object?> toJson() {
    return <String, Object?>{
      'id': id.toString(),
      'title': title,
      'body': body,
      'created_at': createdAt.toUtc().toIso8601String(),
    };
  }
}
''';


const _providersTemplate = r'''
import 'package:next_jaspr/server.dart';

/// Providers can read the current request through [requestContextProvider],
/// which next_jaspr overrides for every render.
final greetingProvider = Provider<String>((ref) {
  final ctx = ref.watch(requestContextProvider);
  return 'Hello from ${ctx.path}';
});
''';

const _twInputTemplate = '@import "tailwindcss";\n';

const _tailwindConfigTemplate = r'''
/** @type {import('tailwindcss').Config} */
module.exports = {
  content: ['./{app,lib,web}/**/*.dart'],
  theme: {
    extend: {},
  },
  plugins: [],
};
''';

String _testTemplate(String packageName) =>
    r'''
import 'package:next_jaspr/server.dart';
import 'package:next_jaspr_test/next_jaspr_test.dart';
import 'package:test/test.dart';

import '../.next_jaspr/route_paths.g.dart';
import '../.next_jaspr/routes.g.dart';
import '../next_jaspr.config.dart';

void main() {
  late TestApp app;

  setUp(() {
    resetCacheStore();
    app = testApp(config: buildConfig(), manifest: buildManifest());
  });

  test('home page renders with a Riverpod provider', () async {
    final response = await app.get('/');
    expect(response.statusCode, 200);
    expect(response.bodyText, contains('Hello from /'));
    expect(response.bodyText, contains('<title>Home</title>'));
  });

  test('about page renders', () async {
    final response = await app.get(RoutePaths.about);
    expect(response.statusCode, 200);
    expect(response.bodyText, contains('prerendered at build time'));
  });

  test('api route returns json', () async {
    final response = await app.get('/api/hello');
    expect(response.statusCode, 200);
    expect(response.json(), {'message': 'Hello from next_jaspr'});
  });

  test('middleware adds response headers and cookies', () async {
    final response = await app.get('/');
    expect(response.header('x-middleware'), 'on');
    expect(response.cookies['visited'], '1');
  });

  test('unknown route returns 404', () async {
    final response = await app.get('/missing');
    expect(response.statusCode, 404);
    expect(response.bodyText, contains('404'));
  });
}
'''
        .replaceAll('__PKG__', packageName);

String _readmeTemplate(String packageName) =>
    '''
# $packageName

A [next_jaspr](https://pub.dev/packages/next_jaspr) application with PostgreSQL ORM, middleware, Riverpod and Tailwind defaults.

> Requires Dart 3.12.x because `jaspr_tailwind 0.3.6` depends on `build_modules 5.x`.
> The database features require PostgreSQL (`DATABASE_URL`).

```bash
# Install the standalone Tailwind CLI and make sure `tailwindcss` is on PATH.
cp .env.example .env                # edit DATABASE_URL if needed (loaded automatically)
dart pub get
dart run build_runner build          # regenerate ORM code after editing lib/models/
dart run next_jaspr_cli codegen
dart run next_jaspr_cli db generate  # write a typed migration from model metadata
dart run next_jaspr_cli db migrate   # apply pending migrations
dart test
dart run next_jaspr_cli dev          # http://localhost:8080
dart run next_jaspr_cli tailwind     # compile web/styles.tw.css -> web/styles.css
dart run next_jaspr_cli build        # native executable + prerendered pages
dart run next_jaspr_cli start
```

## Files

- `app/` — file-system routes: `page.dart`, `layout.dart`, `loading.dart`, `error.dart`, `not_found.dart`, `route.dart`
- `app/middleware.dart` — Next.js-style middleware (`NextRequest` / `NextResponse`, matcher)
- `app/api/notes/route.dart` — ORM-backed JSON API (`GET` / `POST /api/notes`)
- `lib/db.dart` — `Orm` configuration (`DATABASE_URL` via `next_jaspr_env`) and cache tags
- `lib/models/note.dart` — `@Table` entity + generated `note.g.dart`
- `bin/db.dart` — database CLI entry (`njaspr db generate|migrate|rollback|status|reset`)
- `lib/providers.dart` — Riverpod providers; use `requestContextProvider` for request data
- `next_jaspr.config.dart` — framework config (`PORT`, `NEXT_JASPR_DEBUG`)
- `.env.example` — copy to `.env`; loaded by `next_jaspr_env` (shell env vars win)
- `web/styles.tw.css` — Tailwind input
- `tailwind.config.js` — scans `app/`, `lib/`, `web/`
''';

const _envExampleTemplate = '''
# Copy to .env for local development (loaded by next_jaspr_env).
# Shell environment variables take precedence over values in .env.
DATABASE_URL=postgresql://postgres@127.0.0.1:5432/postgres?sslmode=disable
PORT=8080
# Set to false to disable debug output.
NEXT_JASPR_DEBUG=true
''';

const _gitignoreTemplate = '''
.dart_tool/
build/
.next_jaspr/
web/styles.css

# Local environment
.env
.env.*
!.env.example
''';
