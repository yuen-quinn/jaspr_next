import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;

import 'generator.dart';
import 'model.dart';
import 'scaffold_assets.dart';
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

/// Creates a new jaspr_next project scaffold in [target].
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
      'jaspr_next',
      'jaspr_next_cli',
      'jaspr_next_test',
      'jaspr_next_env',
      'jaspr_next_orm',
      'jaspr_next_orm_codegen',
    ]) {
      if (!Directory(p.join(frameworkRoot, 'packages', pkg)).existsSync()) {
        throw CodegenException('Invalid --framework-path "$frameworkPath": missing packages/$pkg.');
      }
    }
  }
  String dependency(String package) {
    if (frameworkRoot == null) {
      return '  $package:\n'
          '    git:\n'
          '      url: https://github.com/yuen-quinn/jaspr_next.git\n'
          '      ref: main\n'
          '      path: packages/$package';
    }
    final path = p.posix.joinAll(p.split(p.join(frameworkRoot, 'packages', package)));
    return '  $package:\n    path: $path';
  }

  final files = <String, String>{
    'pubspec.yaml': _pubspec(
      packageName,
      dependency('jaspr_next'),
      dependency('jaspr_next_env'),
      dependency('jaspr_next_orm'),
      dependency('jaspr_next_cli'),
      dependency('jaspr_next_test'),
      dependency('jaspr_next_orm_codegen'),
    ),
    'analysis_options.yaml': _analysisOptionsTemplate,
    'jaspr_next.config.dart': _configTemplate,
    'bin/server.dart': _serverTemplate(packageName),
    'lib/main.server.dart': _mainServerTemplate(packageName),
    'lib/main.server.options.dart': _mainServerOptionsTemplate,
    'lib/main.client.dart': _mainClientTemplate,
    'lib/main.client.options.dart': _mainClientOptionsTemplate,
    'lib/app.dart': _appTemplate,
    'lib/pages/home.dart': _homeComponentTemplate,
    'lib/pages/about.dart': _aboutComponentTemplate,
    'lib/components/header.dart': _headerComponentTemplate,
    'lib/components/counter.dart': _counterComponentTemplate,
    'lib/constants/theme.dart': _themeTemplate,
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
    'web/images/logo.svg': scaffoldLogoSvg,
    'web/styles.tw.css': _twInputTemplate,
    'tailwind.config.js': _tailwindConfigTemplate,
    'test/app_test.dart': _testTemplate(packageName),
    'README.md': _readmeTemplate(packageName),
    '.gitignore': _gitignoreTemplate,
    '.dockerignore': _dockerignoreTemplate,
    'Dockerfile': _dockerfileTemplate,
    '.env.example': _envExampleTemplate,
  };
  for (final entry in files.entries) {
    final file = File(p.join(directory.path, entry.key));
    file.parent.createSync(recursive: true);
    file.writeAsStringSync(entry.value);
  }
  final favicon = File(p.join(directory.path, 'web', 'favicon.ico'));
  favicon.parent.createSync(recursive: true);
  favicon.writeAsBytesSync(base64Decode(scaffoldFaviconBase64));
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
  String jasprNext,
  String jasprNextEnv,
  String jasprNextOrm,
  String jasprNextCli,
  String jasprNextTest,
  String jasprNextOrmCodegen,
) => '''
name: $name
description: A jaspr_next application.
version: 0.1.0
publish_to: none

environment:
  sdk: ^3.13.0

dependencies:
$jasprNext
$jasprNextEnv
$jasprNextOrm
  jaspr: ^0.24.0-beta.3
  jaspr_router: ^0.10.0-beta.3
  jaspr_riverpod: ^0.5.0-beta-1

dev_dependencies:
$jasprNextCli
$jasprNextTest
$jasprNextOrmCodegen
  build_runner: ^2.15.1
  build_web_compilers: ^4.8.12
  jaspr_builder: ^0.24.0-beta.3
  lints: ^6.0.0
  test: ^1.25.0

jaspr:
  mode: server
  styles: standalone
''';

const _analysisOptionsTemplate = r'''
# This file configures the static analysis results for your project (errors,
# warnings, and lints).
#
# This enables the 'recommended' set of lints from `package:lints`.
# This set helps identify problems when you are developing for web or mobile
# devices using Flutter.
#
# The core lints are also what is used by pub.dev for scoring packages.

include: package:lints/recommended.yaml

analyzer:
#   exclude:
#     - path/to/excluded/files/**

# Jaspr has a custom analyzer plugin 'jaspr_lints', which is enabled here.
#
# You can toggle Jaspr specific lint rules in the 'diagnostics' section below.
plugins:
  jaspr_lints:
    version: ^0.8.0-beta.0
    diagnostics:
      prefer_html_components: true
      sort_children_last: true
      styles_ordering: true

# Uncomment the following section to enable or disable additional rules.

# linter:
#   rules:
#     camel_case_types: true

# For more information about the core and recommended set of lints, see
# https://dart.dev/go/core-lints

formatter:
  # Change this to your preferred line length.
  page_width: 120
  trailing_commas: preserve

# For additional information about configuring this file, see
# https://dart.dev/guides/language/analysis-options
''';

String _mainServerTemplate(String packageName) => '''
/// The entrypoint for the **server** environment.
///
/// The [main] method will only be executed on the server during pre-rendering.
/// To run code on the client, check the `main.client.dart` file.
library;

import 'package:jaspr/dom.dart';
// Server-specific Jaspr import.
import 'package:jaspr/server.dart';

// Imports the [App] component.
import 'app.dart';

// This file is generated automatically by Jaspr, do not remove or edit.
import 'main.server.options.dart';

void main() {
  // Initializes the server environment with the generated default options.
  Jaspr.initializeApp(
    options: defaultServerOptions,
  );

  // Starts the app.
  //
  // [Document] renders the root document structure (<html>, <head> and <body>)
  // with the provided parameters and components.
  runApp(Document(
    title: '$packageName',
    styles: [
      // Special import rule to include to another css file.
      css.import('https://fonts.googleapis.com/css?family=Roboto'),
      // Each style rule takes a valid css selector and a set of styles.
      // Styles are defined using type-safe css bindings and can be freely chained and nested.
      css('html, body').styles(
        width: 100.percent,
        minHeight: 100.vh,
        padding: .zero,
        margin: .zero,
        fontFamily: const .list([FontFamily('Roboto'), FontFamilies.sansSerif]),
      ),
      css('h1').styles(
        margin: .unset,
        fontSize: 4.rem,
      ),
    ],
    body: App(),
  ));
}
''';

const _mainServerOptionsTemplate = r'''
// dart format off
// ignore_for_file: type=lint

// GENERATED FILE, DO NOT MODIFY
// Generated with jaspr_builder

import 'package:jaspr/server.dart';

/// Default [ServerOptions] for use with your Jaspr project.
///
/// Use this to initialize Jaspr **before** calling [runApp].
///
/// Example:
/// ```dart
/// import 'main.server.options.dart';
///
/// void main() {
///   Jaspr.initializeApp(
///     options: defaultServerOptions,
///   );
///
///   runApp(...);
/// }
/// ```
ServerOptions get defaultServerOptions => ServerOptions();
''';

const _mainClientTemplate = r'''
/// The entrypoint for the **client** environment.
///
/// The [main] method will only be executed on the client when loading the page.
/// To run code on the server during pre-rendering, check the `main.server.dart` file.
library;

// Client-specific Jaspr import.
import 'package:jaspr/client.dart';

// This file is generated automatically by Jaspr, do not remove or edit.
import 'main.client.options.dart';

void main() {
  // Initializes the client environment with the generated default options.
  Jaspr.initializeApp(
    options: defaultClientOptions,
  );

  // Starts the app.
  //
  // [ClientApp] automatically loads and renders all components annotated with @client.
  //
  // You can wrap this with additional [InheritedComponent]s to share state across multiple
  // @client components if needed.
  runApp(
    const ClientApp(),
  );
}
''';

const _mainClientOptionsTemplate = r'''
// dart format off
// ignore_for_file: type=lint

// GENERATED FILE, DO NOT MODIFY
// Generated with jaspr_builder

import 'package:jaspr/client.dart';

/// Default [ClientOptions] for use with your Jaspr project.
///
/// Use this to initialize Jaspr **before** calling [runApp].
///
/// Example:
/// ```dart
/// import 'main.client.options.dart';
///
/// void main() {
///   Jaspr.initializeApp(
///     options: defaultClientOptions,
///   );
///
///   runApp(...);
/// }
/// ```
ClientOptions get defaultClientOptions => ClientOptions(clients: _$clients);

// A top-level function, so hot reload picks up added or removed clients.
Map<String, ClientLoader> _$clients() => {};
''';

const _appTemplate = r'''
import 'package:jaspr/dom.dart';
import 'package:jaspr/jaspr.dart';
import 'package:jaspr_router/jaspr_router.dart';

import 'components/header.dart';
import 'pages/about.dart';
import 'pages/home.dart';

// The main component of your application.
//
// By using multi-page routing, this component will only be built on the server during pre-rendering and
// **not** executed on the client. Instead only the nested [Home] and [About] components will be mounted on the client.
class App extends StatelessComponent {
  const App({super.key});

  @override
  Component build(BuildContext context) {
    // This method is rerun every time the component is rebuilt.

    // Renders a <div class="main"> html element with children.
    return div(classes: 'main', [
      const Header(),
      Router(routes: [
        Route(path: '/', title: 'Home', builder: (context, state) => const Home()),
        Route(path: '/about', title: 'About', builder: (context, state) => const About()),
      ]),
    ]);
  }

  // Defines the CSS styles for this component.
  //
  // By using the @css annotation, these will be rendered automatically to CSS and included in your page.
  // Must be a variable or getter of type [List<StyleRule>].
  @css
  static List<StyleRule> get styles => [
    css('.main', [
      // The '&' refers to the parent selector of a nested style rules.
      css('&').styles(
        display: .flex,
        height: 100.vh,
        flexDirection: .column,
        flexWrap: .wrap,
      ),
      css('section').styles(
        display: .flex,
        flexDirection: .column,
        justifyContent: .center,
        alignItems: .center,
        flex: Flex(grow: 1),
      ),
    ]),
  ];
}
''';

const _homeComponentTemplate = r'''
import 'package:jaspr/dom.dart';
import 'package:jaspr/jaspr.dart';

import '../components/counter.dart';

// By using the @client annotation this component will be automatically compiled to javascript and mounted
// on the client. Therefore:
// - this file and any imported file must be compilable for both server and client environments.
// - this component and any child components will be built once on the server during pre-rendering and then
//   again on the client during normal rendering.
@client
class Home extends StatefulComponent {
  const Home({super.key});

  @override
  State<Home> createState() => HomeState();
}

class HomeState extends State<Home> {
  @override
  void initState() {
    super.initState();
    // Run code depending on the rendering environment.
    if (kIsWeb) {
      print("Hello client");
      // When using @client components there is no default `main()` function on the client where you would normally
      // run any client-side initialization logic. Instead you can put it here, considering this component is only
      // mounted once at the root of your client-side component tree.
    } else {
      print("Hello server");
    }
  }

  @override
  Component build(BuildContext context) {
    return section([
      img(src: 'images/logo.svg', width: 80),
      h1([.text('Welcome')]),
      p([.text('You successfully create a new Jaspr site.')]),
      div(styles: Styles(height: 100.px), []),
      const Counter(),
    ]);
  }
}
''';

const _aboutComponentTemplate = r'''
import 'package:jaspr/dom.dart';
import 'package:jaspr/jaspr.dart';

// By using the @client annotation this component will be automatically compiled to javascript and mounted
// on the client. Therefore:
// - this file and any imported file must be compilable for both server and client environments.
// - this component and any child components will be built once on the server during pre-rendering and then
//   again on the client during normal rendering.
@client
class About extends StatelessComponent {
  const About({super.key});

  @override
  Component build(BuildContext context) {
    return const section([
      ol([
        li([
          h3([.text('Documentation')]),
          .text('Jaspr\'s '),
          a(href: 'https://docs.jaspr.site', [.text('official documentation')]),
          .text(' provides you with all information you need to get started.'),
        ]),
        li([
          h3([.text('Community')]),
          .text('Got stuck? Ask your question on the official '),
          a(href: 'https://discord.gg/XGXrGEk4c6', [.text('Discord server')]),
          .text(' for the Jaspr community.'),
        ]),
        li([
          h3([.text('Ecosystem')]),
          .text(
              'Get official packages and integrations for your project like jaspr_router, jaspr_tailwind or jaspr_riverpod. Find packages built for Jaspr on pub.dev using the '),
          a(href: 'https://pub.dev/packages?q=topic%3Ajaspr', [.text('#jaspr')]),
          .text(' topic, or publish your own.'),
        ]),
        li([
          h3([.text('Support Jaspr')]),
          .text('If you like Jaspr, consider starring us on '),
          a(href: 'https://github.com/schultek/jaspr', [.text('Github')]),
          .text(' and tell your friends.'),
        ]),
      ]),
    ]);
  }

  @css
  static List<StyleRule> get styles => [
    css('ol').styles(maxWidth: 500.px),
  ];
}
''';

const _headerComponentTemplate = r'''
import 'package:jaspr/dom.dart';
import 'package:jaspr/jaspr.dart';
import 'package:jaspr_router/jaspr_router.dart';

import '../constants/theme.dart';

class Header extends StatelessComponent {
  const Header({super.key});

  @override
  Component build(BuildContext context) {
    var activePath = context.url;

    return header([
      nav([
        for (var route in [
          (label: 'Home', path: '/'),
          (label: 'About', path: '/about'),
        ])
          div(classes: activePath == route.path ? 'active' : null, [
            Link(to: route.path, child: .text(route.label)),
          ]),
      ]),
    ]);
  }

  @css
  static List<StyleRule> get styles => [
    css('header', [
      css('&').styles(
        display: .flex,
        padding: .all(1.em),
        justifyContent: .center,
      ),
      css('nav', [
        css('&').styles(
          display: .flex,
          height: 3.em,
          radius: .all(.circular(10.px)),
          overflow: .clip,
          justifyContent: .spaceBetween,
          backgroundColor: primaryColor,
        ),
        css('a', [
          css('&').styles(
            display: .flex,
            height: 100.percent,
            padding: .symmetric(horizontal: 2.em),
            alignItems: .center,
            color: Colors.white,
            fontWeight: .w700,
            textDecoration: TextDecoration(line: .none),
          ),
          css('&:hover').styles(
            backgroundColor: const Color('#0005'),
          ),
        ]),
        css('div.active', [
          css('&').styles(position: .relative()),
          css('&::before').styles(
            content: '',
            display: .block,
            position: .absolute(bottom: 0.5.em, left: 20.px, right: 20.px),
            height: 2.px,
            radius: .circular(1.px),
            backgroundColor: Colors.white,
          ),
        ]),
      ]),
    ]),
  ];
}
''';

const _counterComponentTemplate = r'''
import 'package:jaspr/dom.dart';
import 'package:jaspr/jaspr.dart';

import '../constants/theme.dart';

class Counter extends StatefulComponent {
  const Counter({super.key});

  @override
  State<Counter> createState() => CounterState();
}

class CounterState extends State<Counter> {
  int count = 0;

  @override
  Component build(BuildContext context) {
    return div([
      div(classes: 'counter', [
        button(
          onClick: () {
            setState(() => count--);
          },
          [.text('-')],
        ),
        span([.text('$count')]),
        button(
          onClick: () {
            setState(() => count++);
          },
          [.text('+')],
        ),
      ]),
    ]);
  }

  @css
  static List<StyleRule> get styles => [
    css('.counter', [
      css('&').styles(
        display: .flex,
        padding: .symmetric(vertical: 10.px),
        border: .symmetric(vertical: .solid(color: primaryColor, width: 2.px)),
        alignItems: .center,
      ),
      css('button', [
        css('&').styles(
          display: .flex,
          width: 2.em,
          height: 2.em,
          border: .unset,
          radius: .all(.circular(2.em)),
          cursor: .pointer,
          justifyContent: .center,
          alignItems: .center,
          fontSize: 2.rem,
          backgroundColor: Colors.transparent,
        ),
        css('&:hover').styles(
          backgroundColor: const Color('#0001'),
        ),
      ]),
      css('span').styles(
        minWidth: 2.5.em,
        padding: .symmetric(horizontal: 2.rem),
        boxSizing: .borderBox,
        color: primaryColor,
        textAlign: .center,
        fontSize: 4.rem,
      ),
    ]),
  ];
}
''';

const _themeTemplate = r'''
import 'package:jaspr/dom.dart';

// As your CSS styles are defined using just Dart, you can simply
// use global variables or methods for common things like colors.
const primaryColor = Color('#01589B');

// Defines the global CSS styles for this project.
//
// By using the @css annotation, these will be rendered automatically to CSS and included in your page.
@css
List<StyleRule> get styles => [
  // Special import rule to include to another css file.
  css.import('https://fonts.googleapis.com/css?family=Roboto'),
  // Each style rule takes a valid css selector and a set of styles.
  // Styles are defined using type-safe css bindings and can be freely chained and nested.
  css('html, body').styles(
    width: 100.percent,
    minHeight: 100.vh,
    padding: .zero,
    margin: .zero,
    fontFamily: const .list([FontFamily('Roboto'), FontFamilies.sansSerif]),
  ),
  css('h1').styles(
    margin: .unset,
    fontSize: 4.rem,
  ),
];
''';

const _configTemplate = r'''
import 'package:jaspr_next/server.dart';

JasprNextConfig buildConfig({String prerenderDir = 'static'}) => JasprNextConfig(
      appDir: 'app',
      port: int.tryParse(env('PORT', defaultValue: '8080')) ?? 8080,
      debug: env('JASPR_NEXT_DEBUG', defaultValue: 'true') != 'false',
      webDir: 'web',
      prerenderDir: prerenderDir,
    );

final config = buildConfig();
''';

String _serverTemplate(String packageName) =>
    '''
import 'package:$packageName/db.dart';
import 'package:jaspr_next_orm/jaspr_next.dart';

import '../.jaspr_next/routes.g.dart';
import '../jaspr_next.config.dart';

Future<void> main() async {
  await orm.serveWithOrm(config: config, manifest: buildManifest());
}
''';

const _middlewareTemplate = r'''
import 'package:jaspr_next/server.dart';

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
import 'package:jaspr_next/server.dart';

import '../.jaspr_next/route_paths.g.dart';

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
            Component.text('jaspr_next'),
          ]),
          a(classes: 'text-sm text-blue-700 hover:underline', href: RoutePaths.about, [Component.text('About')]),
        ]),
      ]),
      main_(classes: 'mx-auto max-w-3xl px-5 py-8', [child]),
      footer(classes: 'mx-auto max-w-3xl px-5 pb-10 text-sm text-slate-500', [
        p([Component.text('Built with jaspr_next + Jaspr')]),
      ]),
    ]),
  ]),
);
''';

String _homePageTemplate(String packageName) =>
    r'''
import 'package:__PKG__/providers.dart';
import 'package:jaspr_next/server.dart';

import '../.jaspr_next/route_paths.g.dart';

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
    ctx.meta.description = 'A jaspr_next application.';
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
import 'package:jaspr_next/server.dart';

final loading = LoadingModule(
  () => div(classes: 'animate-pulse text-slate-500', [Component.text('Loading…')]),
);
''';

const _notFoundTemplate = r'''
import 'package:jaspr_next/server.dart';

final notFound = NotFoundModule(
  (ctx) => div([
    h1(classes: 'text-3xl font-bold text-slate-900', [Component.text('404')]),
    p(classes: 'mt-2 text-slate-600', [Component.text('No page at ${ctx.path}.')]),
  ]),
);
''';

const _errorTemplate = r'''
import 'package:jaspr_next/server.dart';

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
import 'package:jaspr_next/server.dart';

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
import 'package:jaspr_next/server.dart';

final route = ApiRouteModule(
  get: (req) async => ApiResponse.json({'message': 'Hello from jaspr_next'}),
);
''';

String _notesApiTemplate(String packageName) =>
    r'''
import 'package:__PKG__/models/note.dart';
import 'package:jaspr_next/server.dart';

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
import 'package:jaspr_next_env/jaspr_next_env.dart';
import 'package:jaspr_next_orm/jaspr_next_orm.dart';

String databaseUrl() => env(
  'DATABASE_URL',
  defaultValue: 'postgresql://postgres@127.0.0.1:5432/postgres?sslmode=disable',
);

final orm = Orm(
  OrmConfig(
    database: PostgresDatabase(databaseUrl()),
    tables: [Notes],
    snowflake: const SnowflakeConfig(nodeId: 1),
    debug: env('JASPR_NEXT_DEBUG', defaultValue: 'true') != 'false',
    cacheTags: {Notes: const {'notes'}},
  ),
);

Future<void> main(List<String> args) => orm.runCli(args);
'''
        .replaceAll('__PKG__', packageName);

const _noteModelTemplate = r'''
import 'package:jaspr_next_orm/orm.dart';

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
import 'package:jaspr_next/server.dart';

/// Providers can read the current request through [requestContextProvider],
/// which jaspr_next overrides for every render.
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
import 'package:jaspr_next/server.dart';
import 'package:jaspr_next_test/jaspr_next_test.dart';
import 'package:test/test.dart';

import '../.jaspr_next/route_paths.g.dart';
import '../.jaspr_next/routes.g.dart';
import '../jaspr_next.config.dart';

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
    expect(response.json(), {'message': 'Hello from jaspr_next'});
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

A [jaspr_next](https://pub.dev/packages/jaspr_next) application with PostgreSQL ORM, middleware, Riverpod and Tailwind defaults, scaffolded from the standard Jaspr project layout.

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
docker build -t $packageName .
docker run -p 8080:8080 -e DATABASE_URL=postgresql://postgres:postgres@host:5432/postgres?sslmode=disable -e NJ_ORM_NODE_ID=1 $packageName
```

`bin/server.dart` is the jaspr_next backend adapter entrypoint (`jaspr_next dev/build/start`); `lib/main.server.dart` is the standard Jaspr entrypoint for `jaspr serve`; `lib/db.dart` is also the database CLI entry (`jaspr_next db ...`).

## Files

- `app/` — file-system routes: `page.dart`, `layout.dart`, `loading.dart`, `error.dart`, `not_found.dart`, `route.dart`
- `app/middleware.dart` — Next.js-style middleware (`NextRequest` / `NextResponse`, matcher)
- `app/api/notes/route.dart` — ORM-backed JSON API (`GET` / `POST /api/notes`)
- `lib/db.dart` — `Orm` configuration (`DATABASE_URL` via `jaspr_next_env`), cache tags and database CLI entry (`jaspr_next db generate|migrate|rollback|status|reset`)
- `lib/models/note.dart` — `@Table` entity + generated `note.g.dart`
- `lib/providers.dart` — Riverpod providers; use `requestContextProvider` for request data
- `lib/main.server.dart`, `lib/main.client.dart`, `lib/app.dart`, `lib/pages/`, `lib/components/` — standard Jaspr app
- `bin/server.dart` — jaspr_next server adapter entrypoint
- `analysis_options.yaml` — lints from `package:lints` + `jaspr_lints`
- `jaspr_next.config.dart` — framework config (`PORT`, `JASPR_NEXT_DEBUG`)
- `.env.example` — copy to `.env`; loaded by `jaspr_next_env` (shell env vars win)
- `web/styles.tw.css` — Tailwind input
- `tailwind.config.js` — scans `app/`, `lib/`, `web/`
- `Dockerfile` / `.dockerignore` — multi-stage build producing the `server` and `db` executables (built with `--skip-prerender`)
''';

const _envExampleTemplate = '''
# Copy to .env for local development (loaded by jaspr_next_env).
# Shell environment variables take precedence over values in .env.
DATABASE_URL=postgresql://postgres@127.0.0.1:5432/postgres?sslmode=disable
PORT=8080
# Set to false to disable debug output.
JASPR_NEXT_DEBUG=true
''';

const _dockerfileTemplate = r'''
# syntax=docker/dockerfile:1

FROM dart:stable AS build

# Install git (for git dependencies), CA certificates, curl and the Tailwind CLI.
RUN apt-get update \
    && apt-get install -y --no-install-recommends ca-certificates curl git \
    && rm -rf /var/lib/apt/lists/* \
    && case "$(dpkg --print-architecture)" in \
         amd64) TW_ARCH=x64 ;; \
         arm64) TW_ARCH=arm64 ;; \
         *) echo "Unsupported architecture: $(dpkg --print-architecture)" >&2; exit 1 ;; \
       esac \
    && curl -fsSL "https://github.com/tailwindlabs/tailwindcss/releases/latest/download/tailwindcss-linux-${TW_ARCH}" \
       -o /usr/local/bin/tailwindcss \
    && chmod +x /usr/local/bin/tailwindcss

WORKDIR /app

COPY . .

RUN dart pub get

# Prerendering needs database access; skip it so the image builds without a database.
RUN dart run jaspr_next_cli build --skip-prerender

# Database CLI (e.g. `./db migrate`) for running migrations in the container.
RUN dart compile exe lib/db.dart -o build/jaspr_next/db

FROM scratch

# Copy the runtime libraries required by compiled Dart executables.
COPY --from=build /runtime/ /
COPY --from=build /app/build/jaspr_next/ /app/

WORKDIR /app

ENV PORT=8080
ENV JASPR_NEXT_DEBUG=false

EXPOSE 8080

CMD ["./server"]
''';

const _dockerignoreTemplate = r'''
.dart_tool/
.jaspr_next/
build/
coverage/
*.dill
.git/
.gitignore

# Local environment files
.env
.env.*
!.env.example
''';

const _gitignoreTemplate = '''
.dart_tool/
build/
.jaspr_next/
web/styles.css

# Local environment
.env
.env.*
!.env.example
''';
