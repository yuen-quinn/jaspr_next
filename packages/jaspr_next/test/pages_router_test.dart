import 'dart:convert';
import 'dart:io';

import 'package:jaspr_next/server.dart';
import 'package:test/test.dart';

JasprNextConfig _config() => const JasprNextConfig(
  webDir: '/nonexistent-next-jaspr-web',
  prerenderDir: '/nonexistent-next-jaspr-prerender',
);

PagesPageModule _page(
  String label, {
  PagesDataLoad? getServerSideProps,
  PagesDataLoad? getStaticProps,
}) => PagesPageModule(
  getServerSideProps: getServerSideProps,
  getStaticProps: getStaticProps,
  build: (ctx, props) => div([Component.text('$label:${props['name'] ?? ''}')]),
);

void main() {
  setUp(resetCacheStore);

  test('renders pages routes with _app and data props', () async {
    final handler = createJasprNextHandler(
      config: _config(),
      manifest: RouteManifest(
        pagesRoutes: [
          PagesRouteDef(
            path: '/about',
            page: _page(
              'about',
              getServerSideProps: (ctx) async =>
                  PagesResult.props({'name': 'ssr-${ctx.query['q']}'}),
            ),
          ),
        ],
        pagesApp: PagesAppModule(
          (ctx, page) =>
              div([Component.text('app['), page, Component.text(']')]),
        ),
      ),
    );
    final body = await (await handler(
      Request('GET', Uri.parse('http://localhost/about?q=1')),
    )).readAsString();
    expect(body, contains('app['));
    expect(body, contains('about:ssr-1'));
    expect(body, contains(']'));
  });

  test('App Router routes win over Pages Router routes', () async {
    final handler = createJasprNextHandler(
      config: _config(),
      manifest: RouteManifest(
        pages: [
          PageRouteDef(
            path: '/about',
            page: PageModule(
              load: (ctx) async => div([Component.text('app-router')]),
            ),
          ),
        ],
        pagesRoutes: [
          PagesRouteDef(path: '/about', page: _page('pages-router')),
        ],
      ),
    );
    final body = await (await handler(
      Request('GET', Uri.parse('http://localhost/about')),
    )).readAsString();
    expect(body, contains('app-router'));
    expect(body, isNot(contains('pages-router')));
  });

  test('pages redirects, not-found and custom error pages', () async {
    final handler = createJasprNextHandler(
      config: _config(),
      manifest: RouteManifest(
        pagesRoutes: [
          PagesRouteDef(
            path: '/redirect',
            page: _page(
              'redirect',
              getServerSideProps: (ctx) async =>
                  const PagesResult.redirect('/target', redirectStatus: 308),
            ),
          ),
          PagesRouteDef(
            path: '/missing',
            page: _page(
              'missing',
              getServerSideProps: (ctx) async => const PagesResult.notFound(),
            ),
          ),
        ],
        pagesNotFound: PagesPageModule(
          build: (ctx, props) => div([Component.text('pages-404')]),
        ),
      ),
    );
    final redirect = await handler(
      Request('GET', Uri.parse('http://localhost/redirect')),
    );
    expect(redirect.statusCode, 308);
    expect(redirect.headers['location'], '/target');

    final missing = await handler(
      Request('GET', Uri.parse('http://localhost/missing')),
    );
    expect(missing.statusCode, 404);
    expect(await missing.readAsString(), contains('pages-404'));

    final unknown = await handler(
      Request('GET', Uri.parse('http://localhost/not-a-page')),
    );
    expect(unknown.statusCode, 404);
    expect(await unknown.readAsString(), contains('pages-404'));
  });

  test('prerenders pages routes with getStaticPaths', () async {
    final dir = Directory.systemTemp.createTempSync('nj_pages_prerender_');
    addTearDown(() => dir.deleteSync(recursive: true));
    final manifest = RouteManifest(
      pagesRoutes: [
        PagesRouteDef(
          path: '/post/[id]',
          page: PagesPageModule(
            getStaticPaths: () async => const PagesStaticPaths([
              {'id': 'a'},
              {'id': 'b'},
            ], fallback: true),
            getStaticProps: (ctx) async =>
                PagesResult.props({'id': ctx.params['id']}),
            build: (ctx, props) => div([Component.text('post-${props['id']}')]),
          ),
        ),
      ],
    );
    final config = JasprNextConfig(
      webDir: '/nonexistent-next-jaspr-web',
      prerenderDir: dir.path,
    );
    expect(
      await prerenderApp(
        config: config,
        manifest: manifest,
        outputDir: dir.path,
      ),
      2,
    );
    expect(File('${dir.path}/post/a.html').existsSync(), isTrue);
    final handler = createJasprNextHandler(config: config, manifest: manifest);
    final response = await handler(
      Request('GET', Uri.parse('http://localhost/post/a')),
    );
    expect(response.headers['x-jasprnext-prerender'], 'HIT');
    expect(await response.readAsString(), contains('post-a'));
  });

  test('pages _document customizes html/head/body and wrapper', () async {
    final handler = createJasprNextHandler(
      config: _config(),
      manifest: RouteManifest(
        pagesRoutes: [PagesRouteDef(path: '/doc', page: _page('doc'))],
        pagesDocument: PagesDocumentModule(
          lang: 'fr',
          head: [link(rel: 'preconnect', href: 'https://cdn.example.com')],
          htmlAttributes: const {'data-app': 'pages'},
          bodyAttributes: const {'data-body': 'pages'},
          wrapBody: (ctx, body) => section([body]),
        ),
      ),
    );
    final body = await (await handler(
      Request('GET', Uri.parse('http://localhost/doc')),
    )).readAsString();
    expect(body, contains('lang="fr"'));
    expect(body, contains('data-app="pages"'));
    expect(body, contains('data-body="pages"'));
    expect(body, contains('https://cdn.example.com'));
    expect(body, contains('<section>'));
  });

  test('strict getStaticPaths fallback rejects unknown params', () async {
    final handler = createJasprNextHandler(
      config: _config(),
      manifest: RouteManifest(
        pagesRoutes: [
          PagesRouteDef(
            path: '/post/[id]',
            page: PagesPageModule(
              getStaticPaths: () async => const PagesStaticPaths([
                {'id': 'a'},
              ], fallback: false),
              build: (ctx, props) =>
                  div([Component.text('post-${ctx.params['id']}')]),
            ),
          ),
        ],
        pagesNotFound: PagesPageModule(
          build: (ctx, props) => div([Component.text('pages-404')]),
        ),
      ),
    );
    final ok = await handler(
      Request('GET', Uri.parse('http://localhost/post/a')),
    );
    expect(await ok.readAsString(), contains('post-a'));
    final missing = await handler(
      Request('GET', Uri.parse('http://localhost/post/z')),
    );
    expect(missing.statusCode, 404);
    expect(await missing.readAsString(), contains('pages-404'));
  });

  test('pages API routes work and getStaticProps is cached', () async {
    var staticCalls = 0;
    final handler = createJasprNextHandler(
      config: _config(),
      manifest: RouteManifest(
        pagesRoutes: [
          PagesRouteDef(
            path: '/static',
            page: _page(
              'static',
              getStaticProps: (ctx) async {
                staticCalls++;
                return PagesResult.props({'name': 'v$staticCalls'});
              },
            ),
          ),
        ],
        pagesApis: [
          ApiRouteDef(
            path: '/api/pages',
            module: ApiRouteModule(
              get: (req) async => ApiResponse.json({'pages': true}),
            ),
          ),
        ],
      ),
    );
    final first = await handler(
      Request('GET', Uri.parse('http://localhost/static')),
    );
    final firstBody = await first.readAsString();
    final second = await handler(
      Request('GET', Uri.parse('http://localhost/static')),
    );
    expect(await second.readAsString(), firstBody);
    expect(staticCalls, 1);

    final api = await handler(
      Request('GET', Uri.parse('http://localhost/api/pages')),
    );
    expect(api.statusCode, 200);
    expect(jsonDecode(await api.readAsString()), {'pages': true});
  });
}
