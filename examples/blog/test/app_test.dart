import 'dart:convert';
import 'dart:io';

import 'package:blog_example/.jaspr_next/route_paths.g.dart';
import 'package:blog_example/app/todos/actions.dart' as actions;
import 'package:blog_example/data/posts.dart';
import 'package:blog_example/data/todos.dart';
import 'package:blog_example/db.dart';
import 'package:jaspr_next/server.dart';
import 'package:jaspr_next_orm/jaspr_next.dart';
import 'package:jaspr_next_test/jaspr_next_test.dart';
import 'package:test/test.dart';

import '../.jaspr_next/routes.g.dart';
import '../jaspr_next.config.dart';

void main() {
  late TestApp app;

  JasprNextConfig configured({String prerenderDir = 'static'}) =>
      orm.configure(buildConfig(prerenderDir: prerenderDir));

  setUpAll(() async {
    await orm.open();
    await orm.driver.execute('DROP TABLE IF EXISTS "public"."posts" CASCADE');
    await orm.driver.execute('DROP TABLE IF EXISTS "public"."todos" CASCADE');
    await orm.sync();
  });

  tearDownAll(() async {
    await orm.close();
  });

  setUp(() async {
    resetCacheStore();
    await orm.driver.execute(
      'TRUNCATE TABLE "public"."posts", "public"."todos"',
    );
    await createPost(
      slug: 'hello',
      title: 'Hello jaspr_next',
      summary: 'A tiny Next.js-style framework for Jaspr.',
      body: 'Routes are files. Pages are Jaspr components. Data loads on the server.',
    );
    await createPost(
      slug: 'actions',
      title: 'Server actions',
      summary: 'Progressive forms that work without JavaScript.',
      body: 'POST an HTML form to the action endpoint and get a 303 back.',
    );
    app = testApp(
      config: configured(),
      manifest: buildManifest(),
      wrap: orm.wrap,
    );
  });

  group('typed route paths', () {
    test('generated RoutePaths build urls', () {
      expect(RoutePaths.home, '/');
      expect(RoutePaths.about, '/about');
      expect(RoutePaths.blog, '/blog');
      expect(RoutePaths.todos, '/todos');
      expect(RoutePaths.blogSlug('hello'), '/blog/hello');
      expect(RoutePaths.blogSlug('hello world'), '/blog/hello%20world');
    });
  });

  group('pages', () {
    test(
      'renders home with metadata, middleware header and config header',
      () async {
        final response = await app.get('/');
        expect(response.statusCode, 200);
        expect(response.bodyText, contains('jaspr_next'));
        expect(
          response.bodyText,
          contains('<title>Home · jaspr_next example</title>'),
        );
        expect(response.bodyText, contains('Hello jaspr_next'));
        expect(response.header('x-middleware'), 'on');
        expect(response.header('x-powered-by'), 'jaspr_next');
      },
    );

    test('route cache is invalidated by revalidateTag from api', () async {
      final first = await app.get('/');
      expect(first.bodyText, isNot(contains('Fresh post')));

      final created = await app.post(
        '/api/posts',
        body: {'title': 'Fresh post'},
      );
      expect(created.statusCode, 201);

      final second = await app.get('/');
      expect(second.bodyText, contains('Fresh post'));
    });

    test('renders a dynamic route', () async {
      final response = await app.get('/blog/hello');
      expect(response.statusCode, 200);
      expect(response.bodyText, contains('Hello jaspr_next'));
      expect(response.bodyText, contains('<title>Hello jaspr_next</title>'));
    });

    test('layout load runs and receives data in render', () async {
      final response = await app.get('/blog');
      expect(response.statusCode, 200);
      expect(response.bodyText, contains('Blog (2 posts)'));
    });

    test('uses the nearest not_found.dart in a dynamic segment', () async {
      final response = await app.get('/blog/missing');
      expect(response.statusCode, 404);
      expect(response.bodyText, contains('Post not found'));
    });

    test('uses the root not_found.dart for unknown urls', () async {
      final response = await app.get('/nope');
      expect(response.statusCode, 404);
      expect(response.bodyText, contains('404'));
    });

    test('route groups do not appear in the url', () async {
      final response = await app.get('/about');
      expect(response.statusCode, 200);
      expect(response.bodyText, contains('route group'));
    });

    test(
      'error page gets a fresh scope without the failed page metadata',
      () async {
        final response = await app.get('/boom');
        expect(response.statusCode, 500);
        expect(response.bodyText, contains('Something went wrong'));
        expect(response.bodyText, contains('boom'));
        expect(response.bodyText, isNot(contains('<title>Boom</title>')));
      },
    );

    test('page routes reject non GET/HEAD methods', () async {
      final response = await app.post('/blog', body: '');
      expect(response.statusCode, 405);
      expect(response.header('allow'), 'GET, HEAD');
    });

    test('HEAD returns headers without a body', () async {
      final response = await app.request('HEAD', '/blog');
      expect(response.statusCode, 200);
      expect(response.bodyText, isEmpty);
      expect(response.header('content-type'), contains('text/html'));
    });

    test('trailing slash redirects when disabled', () async {
      final response = await app.get('/about/');
      expect(response.statusCode, 308);
      expect(response.header('location'), '/about');
    });
  });

  group('middleware and config', () {
    test('config redirects work', () async {
      final response = await app.get('/old-blog');
      expect(response.statusCode, 301);
      expect(response.header('location'), '/blog');
    });

    test('middleware can short-circuit with Redirect', () async {
      final response = await app.get('/admin');
      expect(response.statusCode, 307);
      expect(response.header('location'), '/');
    });

    test('middleware sets cookies and rewrites legacy paths', () async {
      final home = await app.get('/');
      expect(home.header('x-middleware'), 'on');
      expect(home.cookies['visited'], '1');

      final rewritten = await app.get('/legacy-blog');
      expect(rewritten.statusCode, 200);
      expect(rewritten.header('x-middleware'), 'on');
      expect(rewritten.bodyText, contains('Blog (2 posts)'));
    });
  });

  group('api routes', () {
    test('serves api routes', () async {
      final response = await app.get('/api/posts');
      expect(response.statusCode, 200);
      final data = response.json() as Map<String, dynamic>;
      expect((data['posts'] as List).length, 2);
    });

    test('api 405 includes allow header', () async {
      final response = await app.request('DELETE', '/api/posts');
      expect(response.statusCode, 405);
      expect(response.header('allow'), contains('GET'));
    });

    test('api exceptions become json errors', () async {
      final response = await app.post('/api/posts', body: {'title': ''});
      expect(response.statusCode, 400);
      expect(
        response.json() as Map<String, dynamic>,
        containsPair('error', 'title is required'),
      );
    });

    test('patch uses route params and revalidates', () async {
      final response = await app.request(
        'PATCH',
        '/api/posts/hello',
        body: {'title': 'Updated hello'},
      );
      expect(response.statusCode, 200);
      expect(
        (response.json() as Map<String, dynamic>)['title'],
        'Updated hello',
      );
      expect((await getPostBySlug('hello'))!.title, 'Updated hello');
    });
  });

  group('soft navigation', () {
    String headerFor(List<String> segments) =>
        Uri.encodeComponent(jsonEncode(segments));

    Future<TestResponse> navGet(String path, List<String> state) {
      return app.get(
        path,
        headers: {
          'x-jasprnext-nav': '1',
          'x-jasprnext-segments': headerFor(state),
        },
      );
    }

    test(
      'documents include segment markers and the client runtime script',
      () async {
        final response = await app.get('/blog/hello');
        expect(response.bodyText, contains('<!--nj:s:layout:-->'));
        expect(response.bodyText, contains('<!--nj:s:layout:blog-->'));
        expect(response.bodyText, contains('<!--nj:s:page:blog/[slug]-->'));
        expect(response.bodyText, contains('src="/_nj/client.js"'));
      },
    );

    test(
      'renders @client components with hydration markers and client script',
      () async {
        final response = await app.get('/about');
        expect(response.statusCode, 200);
        expect(response.bodyText, contains('main.client.dart.js'));
        expect(response.bodyText, contains('<!--@counter'));
        expect(response.bodyText, contains('"initial":1'));
        expect(response.bodyText, contains('data-nj-counter'));
      },
    );

    test('embeds loading templates and the route table', () async {
      final response = await app.get('/');
      expect(response.bodyText, contains('data-nj-loading="loading:"'));
      expect(response.bodyText, contains('data-nj-loading="loading:blog"'));
      expect(response.bodyText, contains('Loading page'));
      expect(response.bodyText, contains('Loading blog'));
      expect(response.bodyText, contains('id="nj-routes"'));
      expect(response.bodyText, contains('"path":"/","loading":"loading:"'));
      expect(
        response.bodyText,
        contains('"path":"/blog","loading":"loading:blog"'),
      );
      expect(
        response.bodyText,
        contains('"path":"/blog/[slug]","loading":"loading:blog"'),
      );
    });

    test('nearest loading.dart wins over the root one', () async {
      final response = await app.get('/blog/hello');
      expect(response.bodyText, contains('data-nj-loading="loading:blog"'));
      expect(response.bodyText, contains('Loading blog'));
    });

    test('serves the client runtime', () async {
      final response = await app.get('/_nj/client.js');
      expect(response.statusCode, 200);
      expect(response.header('content-type'), contains('javascript'));
      expect(response.bodyText, contains('x-jasprnext-nav'));
      expect(response.bodyText, contains('data-nj-loading'));
      expect(response.bodyText, contains('showLoading'));
      expect(response.bodyText, contains('data-nj-action-error'));
      expect(response.bodyText, contains('window.jasprNext'));
      expect(response.bodyText, contains('invokeAction'));
    });

    test('re-renders only the page segment when layouts are shared', () async {
      final response = await navGet('/blog/actions', [
        'layout:',
        'layout:blog',
        'page:blog/[slug]',
      ]);
      expect(response.statusCode, 200);
      expect(response.header('content-type'), contains('application/json'));
      final data = response.json() as Map<String, dynamic>;
      expect(data['type'], 'segment');
      expect(data['replace'], 'page:blog/[slug]');
      expect(data['title'], 'Server actions');
      expect(data['state'], ['layout:', 'layout:blog', 'page:blog/[slug]']);
      final html = data['html'] as String;
      expect(html, contains('<!--nj:s:page:blog/[slug]-->'));
      expect(html, contains('Progressive forms that work without JavaScript.'));
      expect(html, isNot(contains('Built with jaspr_next')));
    });

    test(
      'replaces the extra layout when navigating to a route with fewer layouts',
      () async {
        final response = await navGet('/about', [
          'layout:',
          'layout:blog',
          'page:blog/[slug]',
        ]);
        expect(response.statusCode, 200);
        final data = response.json() as Map<String, dynamic>;
        expect(data['replace'], 'layout:blog');
        expect(data['title'], 'About');
        expect(data['state'], ['layout:', 'page:(marketing)/about']);
        final html = data['html'] as String;
        expect(html, contains('<!--nj:s:page:(marketing)/about-->'));
        expect(html, contains('route group'));
        expect(html, isNot(contains('Blog (2 posts)')));
        expect(html, isNot(contains('Built with jaspr_next')));
      },
    );

    test('renders newly added layouts below the shared prefix', () async {
      final response = await navGet('/blog', [
        'layout:',
        'page:(marketing)/about',
      ]);
      expect(response.statusCode, 200);
      final data = response.json() as Map<String, dynamic>;
      expect(data['replace'], 'page:(marketing)/about');
      expect(data['state'], ['layout:', 'layout:blog', 'page:blog']);
      final html = data['html'] as String;
      expect(html, contains('<!--nj:s:layout:blog-->'));
      expect(html, contains('<!--nj:s:page:blog-->'));
      expect(html, contains('Blog (2 posts)'));
      expect(html, isNot(contains('Built with jaspr_next')));
    });

    test('navigation requests to cached pages return fragments instead of cached documents', () async {
      await app.get('/');
      final response = await navGet('/', ['layout:', 'page:(marketing)/about']);
      expect(response.statusCode, 200);
      final data = response.json() as Map<String, dynamic>;
      expect(data['replace'], 'page:(marketing)/about');
      expect(data['html'], contains('Hello jaspr_next'));
    });

    test('not-found pages fall back to a full HTML response', () async {
      final response = await navGet('/blog/missing', [
        'layout:',
        'layout:blog',
        'page:blog/[slug]',
      ]);
      expect(response.statusCode, 404);
      expect(response.header('content-type'), contains('text/html'));
      expect(response.bodyText, contains('Post not found'));
    });
  });

  group('prerender and ISR', () {
    test('prerenderApp writes static pages and manifest', () async {
      final dir = Directory.systemTemp.createTempSync('nj_prerender_');
      addTearDown(() => dir.deleteSync(recursive: true));
      final count = await prerenderApp(
        config: configured(prerenderDir: dir.path),
        manifest: buildManifest(),
        outputDir: dir.path,
        wrap: orm.wrap,
      );
      expect(count, 6);
      expect(File('${dir.path}/about.html').existsSync(), isTrue);
      expect(File('${dir.path}/blog/hello.html').existsSync(), isTrue);
      expect(File('${dir.path}/blog/actions.html').existsSync(), isTrue);
      expect(File('${dir.path}/zh/about.html').existsSync(), isTrue);
      expect(File('${dir.path}/zh/blog/hello.html').existsSync(), isTrue);
      expect(
        File('${dir.path}/about.html').readAsStringSync(),
        contains('route group'),
      );
      final manifest = jsonDecode(
        File('${dir.path}/_manifest.json').readAsStringSync(),
      ) as Map<String, dynamic>;
      final entries = manifest['entries'] as List;
      expect(entries.length, 6);
      expect(entries.map((e) => (e as Map)['path']).toSet(), {
        '/about',
        '/blog/hello',
        '/blog/actions',
        '/zh/about',
        '/zh/blog/hello',
        '/zh/blog/actions',
      });
      expect(
        entries.firstWhere(
          (e) => (e as Map)['path'] == '/about',
        )['revalidateMs'],
        isNull,
      );
      expect(
        entries.firstWhere(
          (e) => (e as Map)['path'] == '/blog/hello',
        )['revalidateMs'],
        300000,
      );
    });

    test(
      'prerenderApp rejects dynamic prerender pages without paths',
      () async {
        final dir = Directory.systemTemp.createTempSync('nj_prerender_');
        addTearDown(() => dir.deleteSync(recursive: true));
        final manifest = buildManifest();
        final broken = RouteManifest(
          pages: [
            PageRouteDef(
              path: '/items/[id]',
              page: const PageModule(
                prerender: PrerenderConfig(),
                load: _emptyPage,
              ),
            ),
          ],
        );
        await expectLater(
          prerenderApp(
            config: configured(prerenderDir: dir.path),
            manifest: broken,
            outputDir: dir.path,
            wrap: orm.wrap,
          ),
          throwsA(isA<StateError>()),
        );
        expect(manifest.pages, isNotEmpty);
      },
    );

    test(
      'soft navigation bypasses prerendered HTML and returns a fragment',
      () async {
        final dir = Directory.systemTemp.createTempSync('nj_prerender_');
        addTearDown(() => dir.deleteSync(recursive: true));
        final config = configured(prerenderDir: dir.path);
        await prerenderApp(
          config: config,
          manifest: buildManifest(),
          outputDir: dir.path,
          wrap: orm.wrap,
        );
        final app = testApp(
          config: config,
          manifest: buildManifest(),
          wrap: orm.wrap,
        );

        final response = await app.get(
          '/blog/actions',
          headers: {
            'x-jasprnext-nav': '1',
            'x-jasprnext-segments': Uri.encodeComponent(
              jsonEncode(['layout:', 'layout:blog', 'page:blog/[slug]']),
            ),
          },
        );
        expect(response.header('content-type'), contains('application/json'));
        final data = response.json() as Map<String, dynamic>;
        expect(data['type'], 'segment');
        expect(data['replace'], 'page:blog/[slug]');
        expect(data['html'], contains('Server actions'));
      },
    );

    test('revalidatePath invalidates prerendered pages on demand', () async {
      final dir = Directory.systemTemp.createTempSync('nj_prerender_');
      addTearDown(() => dir.deleteSync(recursive: true));
      final config = configured(prerenderDir: dir.path);
      await prerenderApp(
        config: config,
        manifest: buildManifest(),
        outputDir: dir.path,
        wrap: orm.wrap,
      );
      final app = testApp(
        config: config,
        manifest: buildManifest(),
        wrap: orm.wrap,
      );

      await _updateTitleDirect('hello', 'Updated on demand');
      final before = await app.get('/blog/hello');
      expect(before.header('x-jasprnext-prerender'), 'HIT');
      expect(before.bodyText, contains('Hello jaspr_next'));

      revalidatePath('/blog');

      final stale = await app.get('/blog/hello');
      expect(stale.header('x-jasprnext-prerender'), 'STALE');
      final about = await app.get('/about');
      expect(about.header('x-jasprnext-prerender'), 'HIT');

      TestResponse? fresh;
      for (var i = 0; i < 150; i++) {
        await Future.delayed(const Duration(milliseconds: 20));
        final candidate = await app.get('/blog/hello');
        if (candidate.header('x-jasprnext-prerender') == 'HIT' &&
            candidate.bodyText.contains('Updated on demand')) {
          fresh = candidate;
          break;
        }
      }
      expect(fresh, isNotNull);
    });

    test('revalidateTag invalidates tagged prerendered pages', () async {
      final dir = Directory.systemTemp.createTempSync('nj_prerender_');
      addTearDown(() => dir.deleteSync(recursive: true));
      final config = configured(prerenderDir: dir.path);
      await prerenderApp(
        config: config,
        manifest: buildManifest(),
        outputDir: dir.path,
        wrap: orm.wrap,
      );
      final app = testApp(
        config: config,
        manifest: buildManifest(),
        wrap: orm.wrap,
      );

      await _updateTitleDirect('hello', 'Updated via tag');
      final before = await app.get('/blog/hello');
      expect(before.header('x-jasprnext-prerender'), 'HIT');
      expect(before.bodyText, contains('Hello jaspr_next'));

      revalidateTag('posts');

      final stale = await app.get('/blog/hello');
      expect(stale.header('x-jasprnext-prerender'), 'STALE');
      final about = await app.get('/about');
      expect(about.header('x-jasprnext-prerender'), 'HIT');

      TestResponse? fresh;
      for (var i = 0; i < 150; i++) {
        await Future.delayed(const Duration(milliseconds: 20));
        final candidate = await app.get('/blog/hello');
        if (candidate.header('x-jasprnext-prerender') == 'HIT' &&
            candidate.bodyText.contains('Updated via tag')) {
          fresh = candidate;
          break;
        }
      }
      expect(fresh, isNotNull);
    });

    test('ISR background regeneration runs middleware', () async {
      final dir = Directory.systemTemp.createTempSync('nj_prerender_');
      addTearDown(() => dir.deleteSync(recursive: true));
      final mwManifest = RouteManifest(
        pages: [
          PageRouteDef(
            path: '/mw',
            page: PageModule(
              prerender: const PrerenderConfig(
                revalidate: Duration(minutes: 5),
              ),
              load: (ctx) async =>
                  div([Component.text('mw:${ctx.locals['mw']}')]),
            ),
          ),
        ],
        middleware: MiddlewareModule((ctx) async {
          ctx.locals['mw'] = 'on';
          return null;
        }),
      );
      final config = configured(prerenderDir: dir.path);
      await prerenderApp(
        config: config,
        manifest: mwManifest,
        outputDir: dir.path,
        wrap: orm.wrap,
      );
      expect(File('${dir.path}/mw.html').readAsStringSync(), contains('mw:on'));

      final app = testApp(config: config, manifest: mwManifest, wrap: orm.wrap);
      revalidatePath('/mw');
      final stale = await app.get('/mw');
      expect(stale.header('x-jasprnext-prerender'), 'STALE');

      TestResponse? fresh;
      for (var i = 0; i < 150; i++) {
        await Future.delayed(const Duration(milliseconds: 20));
        final candidate = await app.get('/mw');
        if (candidate.header('x-jasprnext-prerender') == 'HIT' &&
            candidate.bodyText.contains('mw:on')) {
          fresh = candidate;
          break;
        }
      }
      expect(fresh, isNotNull);
      expect(File('${dir.path}/mw.html').readAsStringSync(), contains('mw:on'));
    });

    test(
      'serves prerendered pages and regenerates stale ones in the background',
      () async {
        final dir = Directory.systemTemp.createTempSync('nj_prerender_');
        addTearDown(() => dir.deleteSync(recursive: true));
        final config = configured(prerenderDir: dir.path);
        await prerenderApp(
          config: config,
          manifest: buildManifest(),
          outputDir: dir.path,
          wrap: orm.wrap,
        );

        final app = testApp(
          config: config,
          manifest: buildManifest(),
          wrap: orm.wrap,
        );
        await _updateTitleDirect('hello', 'Updated after build');

        final about = await app.get('/about');
        expect(about.header('x-jasprnext-prerender'), 'HIT');
        expect(about.bodyText, contains('route group'));

        // Fresh prerendered page is served even though the repo changed.
        final hit = await app.get('/blog/hello');
        expect(hit.statusCode, 200);
        expect(hit.header('x-jasprnext-prerender'), 'HIT');
        expect(hit.bodyText, contains('<title>Hello jaspr_next</title>'));
        expect(hit.bodyText, isNot(contains('Updated after build')));

        // Age the manifest so the page is stale.
        final manifestFile = File('${dir.path}/_manifest.json');
        final data =
            jsonDecode(manifestFile.readAsStringSync()) as Map<String, dynamic>;
        final old = DateTime.now()
            .toUtc()
            .subtract(const Duration(hours: 1))
            .toIso8601String();
        for (final entry in data['entries'] as List) {
          (entry as Map)['generatedAt'] = old;
        }
        manifestFile.writeAsStringSync(jsonEncode(data));

        final app2 = testApp(
          config: config,
          manifest: buildManifest(),
          wrap: orm.wrap,
        );
        final stale = await app2.get('/blog/hello');
        expect(stale.statusCode, 200);
        expect(stale.header('x-jasprnext-prerender'), 'STALE');
        expect(stale.bodyText, contains('Hello jaspr_next'));

        // Background regeneration eventually flips the page back to HIT.
        TestResponse? fresh;
        for (var i = 0; i < 150; i++) {
          await Future.delayed(const Duration(milliseconds: 20));
          final candidate = await app2.get('/blog/hello');
          if (candidate.header('x-jasprnext-prerender') == 'HIT' &&
              candidate.bodyText.contains('Updated after build')) {
            fresh = candidate;
            break;
          }
        }
        expect(fresh, isNotNull);
      },
    );
  });

  group('server actions', () {
    test(
      'form post runs the action and redirects 303 back to referer',
      () async {
        final response = await app.request(
          'POST',
          actionUrl(actions.createTodo),
          body: 'title=Write+tests&done=on',
          headers: {
            'content-type': 'application/x-www-form-urlencoded',
            'referer': 'http://localhost/todos',
          },
        );
        expect(response.statusCode, 303);
        expect(response.header('location'), '/todos');
        expect(await getTodos(), hasLength(1));
        expect((await getTodos()).single.title, 'Write tests');
        expect((await getTodos()).single.done, isTrue);

        final page = await app.get('/todos');
        expect(page.bodyText, contains('Write tests'));
      },
    );

    test('json post returns the action result', () async {
      final response = await app.post(
        actionUrl(actions.createTodo),
        body: {'title': 'JSON todo', 'done': true},
        headers: {'x-nj-action': '1'},
      );
      expect(response.statusCode, 200);
      final data = response.json() as Map<String, dynamic>;
      expect(data['ok'], true);
      expect((data['result'] as Map<String, dynamic>)['title'], 'JSON todo');
      expect((await getTodos()).single.done, isTrue);
    });

    test(
      'form posts with x-nj-action header parse form data and return JSON',
      () async {
        final response = await app.request(
          'POST',
          actionUrl(actions.createTodo),
          body: 'title=Header+form&done=off',
          headers: {
            'content-type': 'application/x-www-form-urlencoded',
            'x-nj-action': '1',
            'referer': 'http://localhost/todos',
          },
        );
        expect(response.statusCode, 200);
        final data = response.json() as Map<String, dynamic>;
        expect(data['ok'], true);
        expect(
          (data['result'] as Map<String, dynamic>)['title'],
          'Header form',
        );
        expect((await getTodos()).single.title, 'Header form');
        expect((await getTodos()).single.done, isFalse);
      },
    );

    test('missing required field returns a 400 json error', () async {
      final response = await app.post(
        actionUrl(actions.createTodo),
        body: {'done': true},
        headers: {'x-nj-action': '1'},
      );
      expect(response.statusCode, 400);
      final data = response.json() as Map<String, dynamic>;
      expect(data['ok'], false);
      expect(data['error'], contains('title'));
    });

    test('cross-origin posts are rejected', () async {
      final response = await app.request(
        'POST',
        actionUrl(actions.clearTodos),
        body: '',
        headers: {
          'content-type': 'application/x-www-form-urlencoded',
          'origin': 'https://evil.example',
        },
      );
      expect(response.statusCode, 403);
    });

    test('unknown action returns 404', () async {
      final response = await app.request(
        'POST',
        '/_nj/action/nope',
        body: '',
        headers: {'content-type': 'application/x-www-form-urlencoded'},
      );
      expect(response.statusCode, 404);
    });
  });

  group('i18n', () {
    test('serves localized pages and sets html lang', () async {
      final en = await app.get('/about');
      expect(en.statusCode, 200);
      expect(en.bodyText, contains('<html lang="en"'));
      expect(en.bodyText, contains('route group'));

      final zh = await app.get('/zh/about');
      expect(zh.statusCode, 200);
      expect(zh.bodyText, contains('<html lang="zh"'));
      expect(zh.bodyText, contains('路由组'));
      expect(zh.cookies['NJ_LOCALE'], 'zh');
    });

    test(
      'redirects default locale prefix and detects Accept-Language',
      () async {
        final prefixed = await app.get('/en/about');
        expect(prefixed.statusCode, 308);
        expect(prefixed.header('location'), '/about');

        final detected = await app.get(
          '/about',
          headers: {'accept-language': 'zh-CN,zh;q=0.9,en;q=0.8'},
        );
        expect(detected.statusCode, 308);
        expect(detected.header('location'), '/zh/about');
      },
    );

    test('localized soft navigation returns a fragment with lang', () async {
      final response = await app.get(
        '/zh/about',
        headers: {
          'x-jasprnext-nav': '1',
          'x-jasprnext-segments': Uri.encodeComponent(
            jsonEncode(['layout:', 'page:(marketing)/about']),
          ),
        },
      );
      expect(response.statusCode, 200);
      final data = response.json() as Map<String, dynamic>;
      expect(data['locale'], 'zh');
      expect(data['lang'], 'zh');
      expect(data['html'], contains('路由组'));
    });
  });
}

Future<void> _updateTitleDirect(String slug, String title) =>
    orm.driver.execute(
      'UPDATE "public"."posts" SET "title" = \$1 WHERE "slug" = \$2',
      [title, slug],
    );

Future<Component> _emptyPage(PageContext ctx) async =>
    div([Component.text('empty')]);
