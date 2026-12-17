import 'dart:io';

import 'package:next_jaspr_cli/cli.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

String _repoRoot() {
  var dir = Directory.current;
  for (var i = 0; i < 6; i++) {
    if (Directory(p.join(dir.path, 'packages', 'next_jaspr')).existsSync()) {
      return dir.path;
    }
    final parent = dir.parent;
    if (parent.path == dir.path) break;
    dir = parent;
  }
  throw StateError(
    'Could not find the next_jaspr repository root from ${Directory.current.path}',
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
      'creates a complete Riverpod + Tailwind scaffold with local path deps',
      () async {
        final target = p.join(temp.path, 'My App');
        final result = await createProject(
          target: target,
          frameworkPath: _repoRoot(),
        );

        expect(result.packageName, 'my_app');
        expect(result.pages, 2);
        expect(result.apis, 2);

        for (final file in const [
          'pubspec.yaml',
          'next_jaspr.config.dart',
          'bin/server.dart',
          'bin/db.dart',
          'app/layout.dart',
          'app/page.dart',
          'app/loading.dart',
          'app/not_found.dart',
          'app/error.dart',
          'app/middleware.dart',
          'app/about/page.dart',
          'app/api/hello/route.dart',
          'app/api/notes/route.dart',
          'lib/db.dart',
          'lib/models/note.dart',
          'lib/models/note.g.dart',
          'lib/providers.dart',
          'web/styles.tw.css',
          'tailwind.config.js',
          'test/app_test.dart',
          'README.md',
          '.gitignore',
          '.env.example',
          '.next_jaspr/routes.g.dart',
          '.next_jaspr/route_paths.g.dart',
        ]) {
          expect(
            File(p.join(target, file)).existsSync(),
            isTrue,
            reason: '$file should exist',
          );
        }

        final pubspec = File(p.join(target, 'pubspec.yaml')).readAsStringSync();
        expect(pubspec, contains('name: my_app'));
        expect(pubspec, contains('jaspr_riverpod: ^0.4.6'));
        expect(pubspec, contains('next_jaspr_env'));
        expect(pubspec, contains('next_jaspr_orm'));
        expect(pubspec, contains('next_jaspr_orm_codegen'));
        expect(pubspec, contains('jaspr_tailwind: ^0.3.6'));
        expect(pubspec, contains('build_runner: ^2.4.0'));
        expect(pubspec, contains("sdk: '>=3.8.0 <3.13.0'"));
        expect(pubspec, contains('path:'));

        final routes = File(
          p.join(target, '.next_jaspr', 'routes.g.dart'),
        ).readAsStringSync();
        expect(routes, contains("path: '/about'"));
        expect(routes, contains("path: '/api/hello'"));
        expect(routes, contains("path: '/api/notes'"));
        expect(routes, contains('middleware:'));
        expect(routes, contains('loading:'));

        final paths = File(
          p.join(target, '.next_jaspr', 'route_paths.g.dart'),
        ).readAsStringSync();
        expect(paths, contains("static const String about = '/about';"));

        final home = File(
          p.join(target, 'app', 'page.dart'),
        ).readAsStringSync();
        expect(home, contains('package:my_app/providers.dart'));
        expect(home, contains('context.watch(greetingProvider)'));
        expect(home, contains('href: RoutePaths.about'));

        final middleware = File(
          p.join(target, 'app', 'middleware.dart'),
        ).readAsStringSync();
        expect(middleware, contains('MiddlewareModule'));
        expect(middleware, contains('NextResponse.next'));
        expect(middleware, contains('response.cookies.set'));

        final db = File(
          p.join(target, 'lib', 'db.dart'),
        ).readAsStringSync();
        expect(db, contains('tables: [Notes]'));
        expect(db, contains('DATABASE_URL'));
        expect(db, contains('next_jaspr_env'));
        final envExample = File(
          p.join(target, '.env.example'),
        ).readAsStringSync();
        expect(envExample, contains('DATABASE_URL='));
        expect(envExample, contains('NEXT_JASPR_DEBUG=true'));
        final config = File(
          p.join(target, 'next_jaspr.config.dart'),
        ).readAsStringSync();
        expect(config, contains("env('PORT'"));
        expect(config, contains("env('NEXT_JASPR_DEBUG'"));
        final model = File(
          p.join(target, 'lib', 'models', 'note.dart'),
        ).readAsStringSync();
        expect(model, contains("@Table('notes')"));
        final generated = File(
          p.join(target, 'lib', 'models', 'note.g.dart'),
        ).readAsStringSync();
        expect(generated, contains('final Notes = '));
        expect(generated, contains('class NoteInsert'));
      },
    );

    test(
      'uses hosted version constraints when frameworkPath is omitted',
      () async {
        final target = p.join(temp.path, 'hosted_app');
        final result = await createProject(target: target);
        expect(result.packageName, 'hosted_app');

        final pubspec = File(p.join(target, 'pubspec.yaml')).readAsStringSync();
        expect(pubspec, contains('next_jaspr: ^0.1.0'));
        expect(pubspec, contains('next_jaspr_cli: ^0.1.0'));
        expect(pubspec, contains('next_jaspr_test: ^0.1.0'));
        expect(pubspec, isNot(contains('path:')));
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
      expect(File(p.join(target, 'app', 'page.dart')).existsSync(), isTrue);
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
      final dir = Directory(p.join(temp.path, 'app', 'conflict'))
        ..createSync(recursive: true);
      File(p.join(dir.path, 'page.dart')).writeAsStringSync('');
      File(p.join(dir.path, 'route.dart')).writeAsStringSync('');

      expect(() => scanProject(temp.path), throwsA(isA<CodegenException>()));
    });

    test('reports missing module variables with the expected usage', () {
      final temp = Directory.systemTemp.createTempSync('nj_scan_');
      addTearDown(() => temp.deleteSync(recursive: true));
      final app = Directory(p.join(temp.path, 'app'))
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
