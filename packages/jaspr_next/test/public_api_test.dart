import 'package:jaspr_next/server.dart';
import 'package:test/test.dart';

JasprNextConfig _config() => const JasprNextConfig(
  webDir: '/nonexistent-next-jaspr-web',
  prerenderDir: '/nonexistent-next-jaspr-prerender',
);

Future<String> _body(Handler handler, String path) async =>
    (await handler(Request('GET', Uri.parse('http://localhost$path'))))
        .readAsString();

void main() {
  test('metadata and generateMetadata merge into head', () async {
    final handler = createJasprNextHandler(
      config: _config(),
      manifest: RouteManifest(
        pages: [
          PageRouteDef(
            path: '/meta',
            page: PageModule(
              metadata: const Metadata(
                title: 'Static',
                description: 'static description',
                icons: [IconLink('/icon.png', type: 'image/png')],
                openGraph: OpenGraphMetadata(
                  title: 'OG',
                  images: [OpenGraphImage('/og.png', alt: 'OG image')],
                ),
              ),
              generateMetadata: (ctx) async => const Metadata(
                title: 'Dynamic',
                keywords: ['dart', 'jaspr'],
                robots: RobotsMetadata(index: false, follow: true),
              ),
              load: (ctx) async => div([Component.text('meta-page')]),
            ),
          ),
        ],
      ),
    );
    final body = await _body(handler, '/meta');
    expect(body, contains('<title>Dynamic</title>'));
    expect(body, contains('name="description" content="static description"'));
    expect(body, contains('name="keywords" content="dart, jaspr"'));
    expect(body, contains('name="og:title" content="OG"'));
    expect(body, contains('name="og:image" content="/og.png"'));
    expect(body, contains('name="robots" content="noindex, follow"'));
    expect(body, contains('href="/icon.png"'));
  });

  test('Image and Script expose Next.js-style attributes', () async {
    final handler = createJasprNextHandler(
      config: _config(),
      manifest: RouteManifest(
        pages: [
          PageRouteDef(
            path: '/media',
            page: PageModule(
              load: (ctx) async => div([
                Image(
                  'photo.jpg',
                  alt: 'Photo',
                  width: 640,
                  height: 480,
                  sizes: '100vw',
                  priority: true,
                  loader: (args) => '/img/${args.width}.jpg',
                ),
                Script(
                  '/app.js',
                  strategy: ScriptStrategy.lazyOnload,
                  type: 'module',
                ),
              ]),
            ),
          ),
        ],
      ),
    );
    final body = await _body(handler, '/media');
    expect(body, contains('src="/img/640.jpg"'));
    expect(body, contains('srcset="/img/640.jpg 640w'));
    expect(body, contains('sizes="100vw"'));
    expect(body, contains('loading="eager"'));
    expect(body, contains('fetchpriority="high"'));
    expect(body, contains('data-nj-script-strategy="lazyOnload"'));
    expect(body, contains('type="module"'));
    expect(body, contains('defer'));
  });

  test(
    'Dynamic loader renders on the server and respects ssr: false',
    () async {
      final handler = createJasprNextHandler(
        config: _config(),
        manifest: RouteManifest(
          pages: [
            PageRouteDef(
              path: '/dynamic',
              page: PageModule(
                load: (ctx) async => div([
                  Dynamic(
                    loader: () async => div([Component.text('dynamic-loaded')]),
                    loading: div([Component.text('dynamic-loading')]),
                  ),
                  Dynamic(
                    loader: () async => div([Component.text('client-only')]),
                    loading: div([Component.text('client-fallback')]),
                    ssr: false,
                  ),
                ]),
              ),
            ),
          ],
        ),
      );
      final body = await _body(handler, '/dynamic');
      expect(body, contains('dynamic-loaded'));
      expect(body, contains('client-fallback'));
      expect(body, isNot(contains('client-only')));
    },
  );

  test('Font.google and Font.local expose head components', () async {
    final google = Font.google('Inter', weights: const [400, 700]);
    final local = Font.local(
      'Brand',
      sources: const [FontFaceSource('/fonts/brand.woff2')],
    );
    expect(google.className, 'font-inter');
    expect(google.head, isNotEmpty);
    expect(local.head, isNotEmpty);
    final handler = createJasprNextHandler(
      config: _config(),
      manifest: RouteManifest(
        pages: [
          PageRouteDef(
            path: '/font',
            page: PageModule(
              load: (ctx) async {
                ctx.meta.head.addAll(google.head);
                ctx.meta.head.addAll(local.head);
                return div([
                  Component.text('font-page'),
                ], classes: google.className);
              },
            ),
          ),
        ],
      ),
    );
    final body = await _body(handler, '/font');
    expect(body, contains('fonts.googleapis.com'));
    expect(body, contains('@font-face'));
    expect(body, contains('font-inter'));
  });

  test('Head component injects title and meta tags', () async {
    final handler = createJasprNextHandler(
      config: _config(),
      manifest: RouteManifest(
        pages: [
          PageRouteDef(
            path: '/head',
            page: PageModule(
              load: (ctx) async => div([
                const Head(
                  title: 'Head Title',
                  meta: {'description': 'Head Description'},
                ),
                Component.text('head-body'),
              ]),
            ),
          ),
        ],
      ),
    );
    final body = await _body(handler, '/head');
    expect(body, contains('<title>Head Title</title>'));
    expect(body, contains('name="description" content="Head Description"'));
    expect(body, contains('head-body'));
  });

  test('redirect, permanentRedirect and notFound helpers', () async {
    final handler = createJasprNextHandler(
      config: _config(),
      manifest: RouteManifest(
        pages: [
          PageRouteDef(
            path: '/go',
            page: PageModule(load: (ctx) async => redirect('/next')),
          ),
          PageRouteDef(
            path: '/permanent',
            page: PageModule(load: (ctx) async => permanentRedirect('/next')),
          ),
          PageRouteDef(
            path: '/missing',
            page: PageModule(load: (ctx) async => notFound()),
          ),
        ],
        globalNotFound: NotFoundModule(
          (ctx) => div([Component.text('not-found-boundary')]),
        ),
      ),
    );
    final go = await handler(Request('GET', Uri.parse('http://localhost/go')));
    expect(go.statusCode, 307);
    expect(go.headers['location'], '/next');
    final permanent = await handler(
      Request('GET', Uri.parse('http://localhost/permanent')),
    );
    expect(permanent.statusCode, 308);
    final missingBody = await _body(handler, '/missing');
    expect(missingBody, contains('not-found-boundary'));
  });
}
