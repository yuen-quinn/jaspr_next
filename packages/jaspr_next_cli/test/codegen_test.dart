import 'dart:io';

import 'package:jaspr_next_cli/cli.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

void _write(Directory root, String relative, [String content = '']) {
  final file = File(p.join(root.path, relative));
  file.parent.createSync(recursive: true);
  file.writeAsStringSync(content);
}

Directory _tempProject() {
  final dir = Directory.systemTemp.createTempSync('nj_codegen_');
  addTearDown(() {
    if (dir.existsSync()) dir.deleteSync(recursive: true);
  });
  _write(dir, 'jaspr_next.config.dart', 'final config = 1;\n');
  return dir;
}

void main() {
  group('scanner', () {
    test(
      'collects pages, layouts, loading, errors, not_founds, routes and actions',
      () {
        final root = Directory.systemTemp.createTempSync('nj_scan_all_');
        addTearDown(() => root.deleteSync(recursive: true));
        _write(root, 'lib/app/layout.dart', 'final layout = 1;\n');
        _write(root, 'lib/app/page.dart', 'final page = 1;\n');
        _write(root, 'lib/app/loading.dart', 'final loading = 1;\n');
        _write(root, 'lib/app/error.dart', 'final error = 1;\n');
        _write(root, 'lib/app/not_found.dart', 'final notFound = 1;\n');
        _write(root, 'lib/middleware.dart', 'final middleware = 1;\n');
        _write(root, 'lib/app/blog/layout.dart', 'final layout = 1;\n');
        _write(root, 'lib/app/blog/loading.dart', 'final loading = 1;\n');
        _write(root, 'lib/app/blog/error.dart', 'final error = 1;\n');
        _write(root, 'lib/app/blog/not_found.dart', 'final notFound = 1;\n');
        _write(root, 'lib/app/blog/[slug]/page.dart', 'final page = 1;\n');
        _write(root, 'lib/app/blog/[slug]/error.dart', 'final error = 1;\n');
        _write(
          root,
          'lib/app/blog/[slug]/not_found.dart',
          'final notFound = 1;\n',
        );
        _write(
          root,
          'lib/app/(marketing)/about/page.dart',
          'final page = 1;\n',
        );
        _write(
          root,
          'lib/app/(marketing)/about/error.dart',
          'final error = 1;\n',
        );
        _write(root, 'lib/app/api/hello/route.dart', 'final route = 1;\n');
        _write(root, 'lib/app/_private/page.dart', 'final page = 1;\n');
        _write(root, 'lib/app/.hidden/page.dart', 'final page = 1;\n');
        _write(
          root,
          'lib/actions/todos.dart',
          '@serverAction\nfinal createTodo = 1;\n@serverAction\nfinal clear = 2;\n',
        );
        _write(
          root,
          'lib/other.dart',
          '@jaspr_next.serverAction\nfinal other = 3;\n',
        );

        final scan = scanProject(root.path);
        expect(scan.pages.map((page) => page.path), [
          '/',
          '/about',
          '/blog/[slug]',
        ]);
        expect(scan.apis.map((api) => api.path), ['/api/hello']);
        expect(scan.rootLayouts, [
          p.join(root.path, 'lib', 'app', 'layout.dart'),
        ]);
        expect(scan.globalError, p.join(root.path, 'lib', 'app', 'error.dart'));
        expect(
          scan.globalNotFound,
          p.join(root.path, 'lib', 'app', 'not_found.dart'),
        );
        expect(scan.middleware, p.join(root.path, 'lib', 'middleware.dart'));

        final slug = scan.pages.firstWhere(
          (page) => page.path == '/blog/[slug]',
        );
        expect(slug.layoutFiles.map(p.basename), [
          'layout.dart',
          'layout.dart',
        ]);
        expect(
          slug.layoutFiles.first,
          p.join(root.path, 'lib', 'app', 'layout.dart'),
        );
        expect(
          slug.layoutFiles.last,
          p.join(root.path, 'lib', 'app', 'blog', 'layout.dart'),
        );
        expect(slug.errorFiles.map(p.dirname), [
          p.join(root.path, 'lib', 'app', 'blog', '[slug]'),
          p.join(root.path, 'lib', 'app', 'blog'),
          p.join(root.path, 'lib', 'app'),
        ]);
        expect(slug.notFoundFiles.map(p.dirname), [
          p.join(root.path, 'lib', 'app', 'blog', '[slug]'),
          p.join(root.path, 'lib', 'app', 'blog'),
          p.join(root.path, 'lib', 'app'),
        ]);
        expect(
          slug.loadingFile,
          p.join(root.path, 'lib', 'app', 'blog', 'loading.dart'),
        );

        final about = scan.pages.firstWhere((page) => page.path == '/about');
        expect(about.layoutFiles, [
          p.join(root.path, 'lib', 'app', 'layout.dart'),
        ]);
        expect(about.errorFiles, [
          p.join(root.path, 'lib', 'app', '(marketing)', 'about', 'error.dart'),
          p.join(root.path, 'lib', 'app', 'error.dart'),
        ]);
        expect(about.notFoundFiles, [
          p.join(root.path, 'lib', 'app', 'not_found.dart'),
        ]);
        expect(
          about.loadingFile,
          p.join(root.path, 'lib', 'app', 'loading.dart'),
        );

        expect(scan.actions.map((action) => action.variableName), [
          'createTodo',
          'clear',
          'other',
        ]);
      },
    );

    test('scans actions colocated in route segments', () {
      final root = _tempProject();
      _write(root, 'lib/app/page.dart', 'final page = 1;\n');
      _write(root, 'lib/app/todos/page.dart', 'final page = 1;\n');
      _write(
        root,
        'lib/app/todos/actions.dart',
        '@serverAction\nfinal createTodo = 1;\n',
      );
      _write(
        root,
        'lib/app/blog/_components/post_list.dart',
        'final postList = 1;\n',
      );

      final scan = scanProject(root.path);
      expect(scan.pages.map((page) => page.path), ['/', '/todos']);
      expect(scan.actions.map((action) => action.variableName), ['createTodo']);
      expect(
        scan.actions.single.file,
        p.join(root.path, 'lib', 'app', 'todos', 'actions.dart'),
      );
    });

    test(
      'reports missing modules, syntax errors and misused action annotations',
      () {
        final missing = _tempProject();
        _write(missing, 'lib/app/page.dart', 'final wrong = 1;\n');
        expect(
          () => scanProject(missing.path),
          throwsA(
            isA<CodegenException>().having(
              (error) => error.message,
              'message',
              allOf(
                contains('lib/app/page.dart'),
                contains('final page = PageModule(...)'),
              ),
            ),
          ),
        );

        final syntax = _tempProject();
        _write(syntax, 'lib/app/page.dart', 'final page = ;\n');
        expect(
          () => scanProject(syntax.path),
          throwsA(
            isA<CodegenException>().having(
              (error) => error.message,
              'message',
              startsWith('Syntax error in lib/app/page.dart:'),
            ),
          ),
        );

        final actionFn = _tempProject();
        _write(actionFn, 'lib/app/page.dart', 'final page = 1;\n');
        _write(
          actionFn,
          'lib/actions/bad.dart',
          '@serverAction\nvoid bad() {}\n',
        );
        expect(
          () => scanProject(actionFn.path),
          throwsA(
            isA<CodegenException>().having(
              (error) => error.message,
              'message',
              contains('must annotate a top-level ServerAction variable'),
            ),
          ),
        );

        final noApp = Directory.systemTemp.createTempSync('nj_no_app_');
        addTearDown(() => noApp.deleteSync(recursive: true));
        expect(
          () => scanProject(noApp.path),
          throwsA(
            isA<CodegenException>().having(
              (error) => error.message,
              'message',
              contains('App directory not found'),
            ),
          ),
        );
      },
    );
  });

  group('generator', () {
    test('writes routes manifest and typed route path helpers', () {
      final root = _tempProject();
      _write(root, 'lib/app/layout.dart', 'final layout = 1;\n');
      _write(root, 'lib/app/page.dart', 'final page = 1;\n');
      _write(root, 'lib/app/loading.dart', 'final loading = 1;\n');
      _write(root, 'lib/app/error.dart', 'final error = 1;\n');
      _write(root, 'lib/app/not_found.dart', 'final notFound = 1;\n');
      _write(root, 'lib/middleware.dart', 'final middleware = 1;\n');
      _write(root, 'lib/app/about/page.dart', 'final page = 1;\n');
      _write(root, 'lib/app/blog/layout.dart', 'final layout = 1;\n');
      _write(root, 'lib/app/blog/[slug]/page.dart', 'final page = 1;\n');
      _write(root, 'lib/app/files/[...path]/page.dart', 'final page = 1;\n');
      _write(root, 'lib/app/api/hello/route.dart', 'final route = 1;\n');
      _write(
        root,
        'lib/actions/todos.dart',
        '@serverAction\nfinal createTodo = 1;\n',
      );

      final files = generateProject(scanProject(root.path));
      expect(files.map((file) => p.basename(file.path)), [
        'routes.g.dart',
        'route_paths.g.dart',
      ]);
      final routes = File(
        p.join(root.path, '.jaspr_next', 'routes.g.dart'),
      ).readAsStringSync();
      expect(routes, contains('GENERATED CODE - DO NOT EDIT'));
      expect(routes, contains("path: '/about'"));
      expect(routes, contains("path: '/blog/[slug]'"));
      expect(routes, contains("path: '/files/[...path]'"));
      expect(routes, contains('layoutKeys: [\'layout:\', \'layout:blog\']'));
      expect(routes, contains("pageKey: 'page:blog/[slug]'"));
      expect(routes, contains("loadingKey: 'loading:'"));
      expect(routes, contains('ApiRouteDef(path: \'/api/hello\''));
      expect(routes, contains('actions: [_a0.createTodo]'));
      expect(routes, contains('rootLayouts: [_r'));
      expect(routes, contains('middleware: _r'));
      expect(routes, contains('globalError: _r'));
      expect(routes, contains('globalNotFound: _r'));

      final paths = File(
        p.join(root.path, 'lib', '.jaspr_next', 'route_paths.g.dart'),
      ).readAsStringSync();
      expect(paths, contains("static const String home = '/';"));
      expect(paths, contains("static const String about = '/about';"));
      expect(
        paths,
        contains(
          r"static String blogSlug(String slug) => '/blog/${Uri.encodeComponent(slug)}';",
        ),
      );
      expect(
        paths,
        contains(
          r"static String filesPath(String path) => '/files/${path.split('/').map(Uri.encodeComponent).join('/')}';",
        ),
      );
    });

    test(
      'encodes helper names for keywords, digits and duplicate collisions',
      () {
        final root = _tempProject();
        _write(root, 'lib/app/page.dart', 'final page = 1;\n');
        _write(root, 'lib/app/class/page.dart', 'final page = 1;\n');
        _write(root, 'lib/app/2026-demo/page.dart', 'final page = 1;\n');
        _write(root, 'lib/app/my-post/page.dart', 'final page = 1;\n');
        _write(root, 'lib/app/files/[...path]/page.dart', 'final page = 1;\n');
        final paths = generateProject(scanProject(root.path))
            .firstWhere((file) => file.path.endsWith('route_paths.g.dart'))
            .content;
        expect(paths, contains("static const String classPath = '/class';"));
        expect(
          paths,
          contains("static const String route2026Demo = '/2026-demo';"),
        );
        expect(paths, contains("static const String myPost = '/my-post';"));
        expect(
          paths,
          contains(
            r"static String filesPath(String path) => '/files/${path.split('/').map(Uri.encodeComponent).join('/')}';",
          ),
        );

        final duplicate = _tempProject();
        _write(duplicate, 'lib/app/a-b/page.dart', 'final page = 1;\n');
        _write(duplicate, 'lib/app/a_b/page.dart', 'final page = 1;\n');
        expect(
          () => generateProject(scanProject(duplicate.path)),
          throwsA(
            isA<CodegenException>().having(
              (error) => error.message,
              'message',
              allOf(contains('aB'), contains('/a-b'), contains('/a_b')),
            ),
          ),
        );
      },
    );

    test('requires jaspr_next.config.dart', () {
      final root = Directory.systemTemp.createTempSync('nj_no_config_');
      addTearDown(() => root.deleteSync(recursive: true));
      _write(root, 'lib/app/page.dart', 'final page = 1;\n');
      expect(
        () => generateProject(scanProject(root.path)),
        throwsA(
          isA<CodegenException>().having(
            (error) => error.message,
            'message',
            contains('Missing jaspr_next.config.dart'),
          ),
        ),
      );
    });
  });

  group('i18n catalogs', () {
    test('scans nested JSON, flattens keys and reports missing translations', () {
      final root = _tempProject();
      _write(root, 'lib/app/page.dart', 'final page = 1;\n');
      _write(
        root,
        'i18n/en.json',
        '{"nav":{"home":"Home","about":"About"},"greeting":"Hello, {name}!"}\n',
      );
      _write(
        root,
        'i18n/zh.json',
        '{"nav":{"home":"首页"},"greeting":"你好，{name}！"}\n',
      );

      final scan = scanProject(root.path);
      expect(scan.i18n, isNotNull);
      expect(scan.i18n!.messages['en'], {
        'nav.home': 'Home',
        'nav.about': 'About',
        'greeting': 'Hello, {name}!',
      });
      expect(scan.i18n!.messages['zh'], {
        'nav.home': '首页',
        'greeting': '你好，{name}！',
      });
      expect(scan.i18n!.warnings, hasLength(1));
      expect(scan.i18n!.warnings.first, contains('i18n/zh.json'));
      expect(scan.i18n!.warnings.first, contains('nav.about'));

      final files = generateProject(scan);
      expect(
        files.map((file) => p.basename(file.path)),
        contains('i18n.g.dart'),
      );
      final generated = File(
        p.join(root.path, '.jaspr_next', 'i18n.g.dart'),
      ).readAsStringSync();
      expect(generated, contains('const List<String> i18nLocales'));
      expect(generated, contains("'en'"));
      expect(generated, contains("'zh'"));
      expect(generated, contains("'nav.home': '首页'"));
      expect(generated, contains("'greeting': '你好，{name}！'"));
    });

    test('rejects invalid JSON and non-object catalogs', () {
      final invalid = _tempProject();
      _write(invalid, 'lib/app/page.dart', 'final page = 1;\n');
      _write(invalid, 'i18n/en.json', '{not json');
      expect(
        () => scanProject(invalid.path),
        throwsA(
          isA<CodegenException>().having(
            (error) => error.message,
            'message',
            contains('Invalid JSON in i18n/en.json'),
          ),
        ),
      );

      final list = _tempProject();
      _write(list, 'lib/app/page.dart', 'final page = 1;\n');
      _write(list, 'i18n/en.json', '[]');
      expect(
        () => scanProject(list.path),
        throwsA(
          isA<CodegenException>().having(
            (error) => error.message,
            'message',
            contains('must contain a JSON object'),
          ),
        ),
      );
    });
  });
}
