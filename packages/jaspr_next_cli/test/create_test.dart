import 'dart:io';

import 'package:jaspr_next_cli/cli.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

String _repoRoot() {
  var dir = Directory.current;
  for (var i = 0; i < 6; i++) {
    if (Directory(p.join(dir.path, 'packages', 'jaspr_next')).existsSync()) {
      return dir.path;
    }
    final parent = dir.parent;
    if (parent.path == dir.path) break;
    dir = parent;
  }
  throw StateError(
    'Could not find the jaspr_next repository root from ${Directory.current.path}',
  );
}

void main() {
  group('createProject', () {
    late Directory temp;

    setUp(() {
      temp = Directory.systemTemp.createTempSync('nj_create_');
    });

    tearDown(() {
      if (temp.existsSync()) temp.deleteSync(recursive: true);
    });

    test(
      'creates a complete Jaspr + jaspr_next scaffold with local path deps',
      () async {
        final target = p.join(temp.path, 'My App');
        final result = await createProject(
          target: target,
          frameworkPath: _repoRoot(),
        );

        expect(result.packageName, 'my_app');
        expect(result.pages, 6);
        expect(result.apis, 2);

        for (final file in const [
          'pubspec.yaml',
          'analysis_options.yaml',
          'jaspr_next.config.dart',
          'bin/server.dart',
          'lib/app/layout.dart',
          'lib/app/page.dart',
          'lib/app/loading.dart',
          'lib/app/not_found.dart',
          'lib/app/error.dart',
          'lib/middleware.dart',
          'lib/app/(marketing)/about/page.dart',
          'lib/app/blog/page.dart',
          'lib/app/blog/layout.dart',
          'lib/app/blog/loading.dart',
          'lib/app/blog/[slug]/page.dart',
          'lib/app/blog/[slug]/not_found.dart',
          'lib/app/boom/page.dart',
          'lib/app/todos/page.dart',
          'lib/app/todos/actions.dart',
          'lib/app/api/posts/route.dart',
          'lib/app/api/posts/[id]/route.dart',
          'lib/components/post_list.dart',
          'lib/data/posts.dart',
          'lib/data/todos.dart',
          'lib/db.dart',
          'lib/models/post.dart',
          'lib/models/post.g.dart',
          'lib/models/todo.dart',
          'lib/models/todo.g.dart',
          'lib/orm/migrations.g.dart',
          'lib/orm/migrations/migration_1797506492292.dart',
          'i18n/en.json',
          'i18n/zh.json',
          'web/favicon.ico',
          'web/images/logo.svg',
          'web/styles.tw.css',
          'tailwind.config.js',
          'test/app_test.dart',
          'README.md',
          '.gitignore',
          '.dockerignore',
          'Dockerfile',
          '.env.example',
          '.jaspr_next/routes.g.dart',
          'lib/.jaspr_next/route_paths.g.dart',
          '.jaspr_next/i18n.g.dart',
          'pubspec_overrides.docker.yaml',
        ]) {
          expect(
            File(p.join(target, file)).existsSync(),
            isTrue,
            reason: '$file should exist',
          );
        }

        final pubspec = File(p.join(target, 'pubspec.yaml')).readAsStringSync();
        expect(pubspec, contains('name: my_app'));
        expect(pubspec, contains('jaspr: ^0.24.0-beta.3'));
        expect(pubspec, isNot(contains('jaspr_riverpod')));
        expect(pubspec, contains('jaspr_next_env'));
        expect(pubspec, contains('jaspr_next_orm'));
        expect(pubspec, contains('jaspr_next_orm_codegen'));
        expect(pubspec, contains('build_runner: ^2.15.1'));
        expect(pubspec, contains('lints: ^6.0.0'));
        expect(pubspec, contains('sdk: ^3.13.0'));
        expect(
          pubspec,
          contains('jaspr:\n  mode: server\n  styles: standalone'),
        );
        expect(pubspec, isNot(contains('jaspr_tailwind')));
        expect(pubspec, isNot(contains('jaspr_router')));
        expect(pubspec, contains('jaspr_builder:'));
        expect(pubspec, contains('build_web_compilers:'));
        expect(pubspec, contains('path:'));

        final analysisOptions = File(
          p.join(target, 'analysis_options.yaml'),
        ).readAsStringSync();
        expect(analysisOptions, contains('package:lints/recommended.yaml'));

        for (final present in const [
          'lib/main.server.dart',
          'lib/main.server.options.dart',
          'lib/main.client.dart',
          'lib/main.client.options.dart',
          'lib/components/counter.dart',
          'lib/.jaspr_next/server_sources.g.dart',
        ]) {
          expect(
            File(p.join(target, present)).existsSync(),
            isTrue,
            reason: '$present should exist',
          );
        }

        for (final removed in const [
          'lib/app.dart',
          'lib/pages/home.dart',
          'lib/pages/about.dart',
          'lib/components/header.dart',
          'lib/constants/theme.dart',
          'lib/features/home/home_loader.dart',
          'lib/services/post_repo.dart',
          'lib/shared/components/post_list.dart',
          'lib/actions/todos.dart',
          'lib/providers.dart',
        ]) {
          expect(
            File(p.join(target, removed)).existsSync(),
            isFalse,
            reason: '$removed should not exist',
          );
        }

        final adapterServer = File(
          p.join(target, 'bin', 'server.dart'),
        ).readAsStringSync();
        expect(adapterServer, contains('orm.serveWithOrm'));
        expect(
          adapterServer,
          contains("import '../.jaspr_next/routes.g.dart';"),
        );
        expect(File(p.join(target, 'bin', 'db.dart')).existsSync(), isFalse);
        expect(
          File(p.join(target, 'web', 'favicon.ico')).lengthSync(),
          greaterThan(0),
        );

        final routes = File(
          p.join(target, '.jaspr_next', 'routes.g.dart'),
        ).readAsStringSync();
        expect(routes, contains("path: '/about'"));
        expect(routes, contains("path: '/blog/[slug]'"));
        expect(routes, contains("path: '/api/posts'"));
        expect(routes, contains("path: '/api/posts/[id]'"));
        expect(routes, contains('middleware:'));
        expect(routes, contains('loading:'));

        final paths = File(
          p.join(target, 'lib', '.jaspr_next', 'route_paths.g.dart'),
        ).readAsStringSync();
        expect(paths, contains("static const String about = '/about';"));

        final home = File(
          p.join(target, 'lib', 'app', 'page.dart'),
        ).readAsStringSync();
        expect(home, contains('package:my_app/data/posts.dart'));
        expect(home, contains('final posts = await getPosts();'));
        expect(home, contains('return HomePage(posts: posts);'));
        expect(home, contains('PostList(posts: posts)'));

        final postsData = File(
          p.join(target, 'lib', 'data', 'posts.dart'),
        ).readAsStringSync();
        expect(postsData, contains('Future<List<Post>> getPosts()'));
        expect(postsData, contains('Future<Post?> getPostBySlug(String slug)'));

        final todosActions = File(
          p.join(target, 'lib', 'app', 'todos', 'actions.dart'),
        ).readAsStringSync();
        expect(todosActions, contains('@serverAction'));
        expect(todosActions, contains('ServerAction(\'createTodo\''));
        expect(todosActions, contains('addTodo(title, done)'));

        final postList = File(
          p.join(target, 'lib', 'components', 'post_list.dart'),
        ).readAsStringSync();
        expect(postList, contains('required this.posts'));
        expect(postList, isNot(contains('providers.dart')));

        final middleware = File(
          p.join(target, 'lib', 'middleware.dart'),
        ).readAsStringSync();
        expect(middleware, contains('MiddlewareModule'));
        expect(middleware, contains('NextResponse.next'));
        expect(middleware, contains('response.cookies.set'));

        final db = File(p.join(target, 'lib', 'db.dart')).readAsStringSync();
        expect(db, contains('tables: [Posts, Todos]'));
        expect(db, contains('SnowflakeConfig(nodeId: 4)'));
        expect(db, contains('DATABASE_URL'));
        expect(db, contains('jaspr_next_env'));
        expect(db, contains('orm.runCli(args)'));
        final dockerfile = File(
          p.join(target, 'Dockerfile'),
        ).readAsStringSync();
        expect(dockerfile, contains('FROM dart:stable AS build'));
        expect(dockerfile, contains('FROM scratch'));
        expect(dockerfile, contains('jaspr_next_cli build --skip-prerender'));
        expect(dockerfile, contains('CMD ["./server"]'));
        expect(
          dockerfile,
          contains('COPY pubspec_overrides.docker.yaml pubspec_overrides.yaml'),
        );
        final dockerOverrides = File(
          p.join(target, 'pubspec_overrides.docker.yaml'),
        ).readAsStringSync();
        expect(dockerOverrides, contains('dependency_overrides:'));
        expect(
          dockerOverrides,
          contains('url: https://github.com/yuen-quinn/jaspr_next.git'),
        );
        expect(dockerOverrides, contains('ref: '));
        expect(
          dockerOverrides,
          contains('path: packages/jaspr_next_orm_codegen'),
        );
        final envExample = File(
          p.join(target, '.env.example'),
        ).readAsStringSync();
        expect(envExample, contains('DATABASE_URL='));
        expect(envExample, contains('JASPR_NEXT_DEBUG=true'));
        final config = File(
          p.join(target, 'jaspr_next.config.dart'),
        ).readAsStringSync();
        expect(config, contains("env('PORT'"));
        expect(config, contains("env('JASPR_NEXT_DEBUG'"));
        expect(config, contains('I18nConfig'));
        expect(config, contains('i18nMessages'));
        final i18nGenerated = File(
          p.join(target, '.jaspr_next', 'i18n.g.dart'),
        ).readAsStringSync();
        expect(i18nGenerated, contains("'en':"));
        expect(i18nGenerated, contains("'nav.about': '关于'"));
        final model = File(
          p.join(target, 'lib', 'models', 'post.dart'),
        ).readAsStringSync();
        expect(model, contains("@Table('posts')"));
        final generated = File(
          p.join(target, 'lib', 'models', 'post.g.dart'),
        ).readAsStringSync();
        expect(generated, contains('final Posts = '));
        expect(generated, contains('class PostInsert'));
      },
    );

    test(
      'uses GitHub git dependencies when frameworkPath is omitted',
      () async {
        final target = p.join(temp.path, 'git_app');
        final result = await createProject(target: target);
        expect(result.packageName, 'git_app');

        final pubspec = File(p.join(target, 'pubspec.yaml')).readAsStringSync();
        expect(
          pubspec,
          contains('url: https://github.com/yuen-quinn/jaspr_next.git'),
        );
        expect(pubspec, contains('ref: main'));
        expect(pubspec, contains('path: packages/jaspr_next\n'));
        expect(pubspec, contains('path: packages/jaspr_next_cli'));
        expect(pubspec, contains('path: packages/jaspr_next_test'));
        expect(pubspec, contains('path: packages/jaspr_next_orm'));
        expect(pubspec, contains('path: packages/jaspr_next_orm_codegen'));
        expect(pubspec, contains('path: packages/jaspr_next_env'));
        expect(
          File(p.join(target, 'pubspec_overrides.docker.yaml')).existsSync(),
          isFalse,
        );
        final dockerfile = File(
          p.join(target, 'Dockerfile'),
        ).readAsStringSync();
        expect(dockerfile, isNot(contains('pubspec_overrides.docker.yaml')));
      },
    );

    test('refuses a non-empty directory unless force is set', () async {
      final target = p.join(temp.path, 'existing');
      Directory(target).createSync(recursive: true);
      File(p.join(target, 'notes.txt')).writeAsStringSync('keep me');

      await expectLater(
        createProject(target: target),
        throwsA(isA<CodegenException>()),
      );
      final result = await createProject(target: target, force: true);
      expect(result.packageName, 'existing');
      expect(File(p.join(target, 'notes.txt')).existsSync(), isTrue);
      expect(
        File(p.join(target, 'lib', 'app', 'page.dart')).existsSync(),
        isTrue,
      );
    });

    test('sanitizes invalid package names', () async {
      final target = p.join(temp.path, '2026 Demo-App');
      final result = await createProject(target: target);
      expect(result.packageName, 'app_2026_demo_app');
      expect(
        File(p.join(target, 'pubspec.yaml')).readAsStringSync(),
        contains('name: app_2026_demo_app'),
      );
    });
  });

  group('scanner validation', () {
    test('reports a page.dart / route.dart conflict in one directory', () {
      final temp = Directory.systemTemp.createTempSync('nj_scan_');
      addTearDown(() => temp.deleteSync(recursive: true));
      final dir = Directory(p.join(temp.path, 'lib', 'app', 'conflict'))
        ..createSync(recursive: true);
      File(p.join(dir.path, 'page.dart')).writeAsStringSync('');
      File(p.join(dir.path, 'route.dart')).writeAsStringSync('');

      expect(() => scanProject(temp.path), throwsA(isA<CodegenException>()));
    });

    test('reports missing module variables with the expected usage', () {
      final temp = Directory.systemTemp.createTempSync('nj_scan_');
      addTearDown(() => temp.deleteSync(recursive: true));
      final app = Directory(p.join(temp.path, 'lib', 'app'))
        ..createSync(recursive: true);
      File(
        p.join(app.path, 'page.dart'),
      ).writeAsStringSync('Future<void> page() async {}\n');

      expect(
        () => scanProject(temp.path),
        throwsA(
          isA<CodegenException>().having(
            (error) => error.message,
            'message',
            contains('final page = PageModule(...)'),
          ),
        ),
      );
    });
  });
}
