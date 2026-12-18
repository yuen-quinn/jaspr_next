import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:jaspr_next/client.dart' show Link, usePathname;
import 'package:jaspr_next/server.dart';
import 'package:test/test.dart';

const _noWeb = '/nonexistent-next-jaspr-web';
const _noPrerender = '/nonexistent-next-jaspr-prerender';

JasprNextConfig _config({
  bool debug = false,
  bool trailingSlash = false,
  List<RedirectRule> redirects = const [],
  List<RewriteRule> rewrites = const [],
  List<HeaderRule> headers = const [],
  ServiceFactory? services,
  String? webDir,
  String? prerenderDir,
  bool streaming = false,
  bool devReload = false,
}) => JasprNextConfig(
  appDir: 'app',
  webDir: webDir ?? _noWeb,
  prerenderDir: prerenderDir ?? _noPrerender,
  streaming: streaming,
  devReload: devReload,
  debug: debug,
  trailingSlash: trailingSlash,
  redirects: redirects,
  rewrites: rewrites,
  headers: headers,
  services: services,
);

class _Res {
  _Res(this.statusCode, this.headers, this.bodyText);

  final int statusCode;
  final Map<String, List<String>> headers;
  final String bodyText;

  String? header(String name) {
    final values = headers[name.toLowerCase()];
    return values == null || values.isEmpty ? null : values.first;
  }

  List<String> headerAll(String name) =>
      headers[name.toLowerCase()] ?? const [];

  Map<String, dynamic> json() => jsonDecode(bodyText) as Map<String, dynamic>;
}

Future<_Res> _send(
  Handler handler,
  String method,
  String path, {
  Map<String, String> headers = const {},
  Object? body,
}) async {
  final response = await handler(
    Request(
      method,
      Uri.parse('http://localhost$path'),
      headers: headers,
      body: body,
    ),
  );
  return _Res(
    response.statusCode,
    response.headersAll,
    await response.readAsString(),
  );
}

Handler _apiHandler({
  required Map<String, ApiFn> methods,
  String path = '/api/thing',
  JasprNextConfig? config,
  MiddlewareModule? middleware,
  List<HeaderRule> headers = const [],
  List<RedirectRule> redirects = const [],
  List<RewriteRule> rewrites = const [],
  List<ServerAction> actions = const [],
  List<PageRouteDef> pages = const [],
  List<ApiRouteDef> apis = const [],
}) => createJasprNextHandler(
  config:
      config ??
      _config(headers: headers, redirects: redirects, rewrites: rewrites),
  manifest: RouteManifest(
    pages: pages,
    apis: apis.isEmpty
        ? [
            ApiRouteDef(
              path: path,
              module: ApiRouteModule(
                get: methods['GET'],
                post: methods['POST'],
                any: methods['ANY'],
              ),
            ),
          ]
        : apis,
    actions: actions,
    middleware: middleware,
  ),
);

void main() {
  setUp(() {
    resetCacheStore();
    clearPrerenderInvalidations();
  });

  group('routing and URL normalization', () {
    test('trailing slash redirects preserve query strings', () async {
      final routes = [
        ApiRouteDef(
          path: '/blog',
          module: ApiRouteModule(
            get: (req) async => ApiResponse.json({'ok': true}),
          ),
        ),
      ];
      final handler = createJasprNextHandler(
        config: _config(),
        manifest: RouteManifest(apis: routes),
      );
      final redirect = await _send(handler, 'GET', '/blog/?a=1&b=2');
      expect(redirect.statusCode, 308);
      expect(redirect.header('location'), '/blog?a=1&b=2');

      final slashHandler = createJasprNextHandler(
        config: _config(trailingSlash: true),
        manifest: RouteManifest(apis: routes),
      );
      final added = await _send(slashHandler, 'GET', '/blog?x=2');
      expect(added.statusCode, 308);
      expect(added.header('location'), '/blog/?x=2');
      final file = await _send(slashHandler, 'GET', '/blog/file.txt');
      expect(file.statusCode, 404);
    });

    test(
      'config redirects substitute params and preserve rule status',
      () async {
        final handler = _apiHandler(
          methods: {},
          config: _config(
            redirects: const [
              RedirectRule(from: '/old/:id', to: '/new/:id', permanent: true),
              RedirectRule(from: '/temp/:id', to: '/blog/:id', status: 302),
            ],
          ),
        );
        final old = await _send(handler, 'GET', '/old/42?x=1');
        expect(old.statusCode, 301);
        expect(old.header('location'), '/new/42');
        final temp = await _send(handler, 'GET', '/temp/7');
        expect(temp.statusCode, 302);
        expect(temp.header('location'), '/blog/7');
      },
    );

    test(
      'rewrites update the routing path, keep original headers, bounded hops',
      () async {
        Future<Response> echo(ApiRequest req) async => ApiResponse.json({
          'path': req.path,
          'url': req.uri.path,
          'rest': req.params['rest'],
        });
        final handler = createJasprNextHandler(
          config: _config(
            rewrites: const [
              RewriteRule(from: '/loop', to: '/loop'),
              RewriteRule(from: '/docs/:path*', to: '/api/:path*'),
            ],
            headers: const [
              HeaderRule(source: '/docs/:path*', headers: {'x-seen': 'yes'}),
            ],
          ),
          manifest: RouteManifest(
            apis: [
              ApiRouteDef(
                path: '/api/[...rest]',
                module: ApiRouteModule(get: echo),
              ),
              ApiRouteDef(
                path: '/loop',
                module: ApiRouteModule(
                  get: (req) async => ApiResponse.json({'path': req.path}),
                ),
              ),
            ],
          ),
        );
        final res = await _send(handler, 'GET', '/docs/a/b');
        expect(res.statusCode, 200);
        expect(res.json(), {
          'path': '/api/a/b',
          'url': '/docs/a/b',
          'rest': 'a/b',
        });
        expect(res.header('x-seen'), 'yes');
        final loop = await _send(handler, 'GET', '/loop');
        expect(loop.statusCode, 200);
        expect(loop.json(), {'path': '/loop'});
      },
    );

    test(
      'static and dynamic routes resolve by specificity then manifest order',
      () async {
        Map<String, dynamic> body(String name) => {'route': name};
        final handler = createJasprNextHandler(
          config: _config(),
          manifest: RouteManifest(
            apis: [
              ApiRouteDef(
                path: '/blog/[slug]',
                module: ApiRouteModule(
                  get: (req) async => ApiResponse.json(body('dynamic')),
                ),
              ),
              ApiRouteDef(
                path: '/blog/new',
                module: ApiRouteModule(
                  get: (req) async => ApiResponse.json(body('static')),
                ),
              ),
              ApiRouteDef(
                path: '/blog/[...rest]',
                module: ApiRouteModule(
                  get: (req) async => ApiResponse.json(body('catchall')),
                ),
              ),
            ],
          ),
        );
        expect((await _send(handler, 'GET', '/blog/new')).json(), {
          'route': 'static',
        });
        expect((await _send(handler, 'GET', '/blog/other')).json(), {
          'route': 'dynamic',
        });
        expect((await _send(handler, 'GET', '/blog/a/b')).json(), {
          'route': 'catchall',
        });
      },
    );
  });

  group('headers, cookies and context', () {
    test(
      'header precedence: response < context < config, later config rule wins',
      () async {
        final handler = createJasprNextHandler(
          config: _config(
            headers: const [
              HeaderRule(
                source: '/:path*',
                headers: {'X-Test': 'config', 'X-Config': 'c'},
              ),
              HeaderRule(
                source: '/api/:rest*',
                headers: {'X-Second': 's', 'x-test': 'second'},
              ),
            ],
          ),
          manifest: RouteManifest(
            middleware: MiddlewareModule((ctx) async {
              ctx
                ..setHeader('X-Test', 'ctx')
                ..setHeader('X-Mw', 'on');
              return null;
            }),
            apis: [
              ApiRouteDef(
                path: '/api/thing',
                module: ApiRouteModule(
                  get: (req) async {
                    req.setHeader('x-mw', 'overridden-by-api');
                    return Response(
                      200,
                      body: 'ok',
                      headers: {
                        'X-Test': 'response',
                        'X-Resp': 'r',
                        'X-Mw': 'response-mw',
                      },
                    );
                  },
                ),
              ),
            ],
          ),
        );
        final res = await _send(handler, 'GET', '/api/thing');
        expect(res.statusCode, 200);
        expect(res.bodyText, 'ok');
        expect(res.header('x-test'), 'second');
        expect(res.header('x-config'), 'c');
        expect(res.header('x-second'), 's');
        expect(res.header('x-resp'), 'r');
        expect(res.header('x-mw'), 'overridden-by-api');
      },
    );

    test('context and response headers merge without config headers', () async {
      final handler = createJasprNextHandler(
        config: _config(),
        manifest: RouteManifest(
          middleware: MiddlewareModule((ctx) async {
            ctx.setHeader('x-test', 'ctx');
            return null;
          }),
          apis: [
            ApiRouteDef(
              path: '/api/thing',
              module: ApiRouteModule(
                get: (req) async {
                  return Response(
                    200,
                    body: 'ok',
                    headers: {'x-test': 'response', 'x-resp': 'r'},
                  );
                },
              ),
            ),
          ],
        ),
      );
      final res = await _send(handler, 'GET', '/api/thing');
      expect(res.header('x-test'), 'ctx');
      expect(res.header('x-resp'), 'r');
    });

    test(
      'cookies from response, middleware and ctx combine in order',
      () async {
        final handler = createJasprNextHandler(
          config: _config(),
          manifest: RouteManifest(
            middleware: MiddlewareModule((ctx) async {
              ctx.setCookie(
                'mw',
                '2',
                httpOnly: true,
                secure: true,
                sameSite: 'Lax',
                maxAge: 60,
              );
              return null;
            }),
            apis: [
              ApiRouteDef(
                path: '/api/thing',
                module: ApiRouteModule(
                  get: (req) async {
                    return Response(
                      200,
                      body: 'ok',
                      headers: {'set-cookie': 'resp=1; Path=/'},
                    );
                  },
                ),
              ),
            ],
          ),
        );
        final res = await _send(handler, 'GET', '/api/thing');
        expect(res.headerAll('set-cookie'), [
          'resp=1; Path=/',
          'mw=2; Path=/; Max-Age=60; HttpOnly; Secure; SameSite=Lax',
        ]);
      },
    );

    test(
      'RequestContext parses cookies, query, headers, services and memoizes',
      () async {
        final request = Request(
          'get',
          Uri.parse('http://localhost/path?tag=a&tag=b'),
          headers: {'cookie': 'one=1; two=a=b; bad', 'X-Custom': 'Value'},
        );
        final ctx = RequestContext(
          request: request,
          path: '/path',
          services: (ctx) => {int: 7},
        );
        expect(ctx.method, 'GET');
        expect(ctx.header('X-Custom'), 'Value');
        expect(ctx.cookies, {'one': '1', 'two': 'a=b'});
        expect(ctx.queryAll('tag'), ['a', 'b']);
        expect(ctx.get<int>(), 7);
        expect(() => ctx.get<String>(), throwsStateError);
        ctx.locals['requestId'] = 'req-1';
        expect(ctx.requestId, 'req-1');
        var calls = 0;
        final first = await ctx.memo('k', () async {
          calls++;
          return 42;
        });
        final second = await ctx.memo('k', () async {
          calls++;
          return 43;
        });
        expect([first, second], [42, 42]);
        expect(calls, 1);
        await expectLater(
          ctx.memo('bad', () async => throw StateError('x')),
          throwsStateError,
        );
        await expectLater(
          ctx.memo('bad', () async => throw StateError('x')),
          throwsStateError,
        );
        ctx.setCookie('a', '1', httpOnly: true);
        ctx.clearCookie('a');
        expect(ctx.setCookies, [
          'a=1; Path=/; HttpOnly',
          'a=; Path=/; Max-Age=0',
        ]);
      },
    );

    test('memo shares in-flight work between concurrent callers', () async {
      final ctx = RequestContext(
        request: Request('GET', Uri.parse('http://localhost/')),
        path: '/',
      );
      var calls = 0;
      final gate = Completer<int>();
      final a = ctx.memo('slow', () {
        calls++;
        return gate.future;
      });
      final b = ctx.memo('slow', () async {
        calls++;
        return 2;
      });
      gate.complete(1);
      expect(await a, 1);
      expect(await b, 1);
      expect(calls, 1);
    });

    test('ApiRequest decodes json, form and text bodies', () async {
      Future<ApiRequest> make(
        String body, {
        String contentType = 'application/json',
      }) async => ApiRequest(
        Request(
          'POST',
          Uri.parse('http://localhost/x'),
          headers: {'content-type': contentType},
          body: body,
        ),
        path: '/x',
      );
      expect(await (await make('{"a":1}')).json(), {'a': 1});
      expect(await (await make('  ')).json(), {});
      expect(
        await (await make(
          'a=1&b=two',
          contentType: 'application/x-www-form-urlencoded',
        )).form(),
        {'a': '1', 'b': 'two'},
      );
      expect(
        await (await make('hello', contentType: 'text/plain')).text(),
        'hello',
      );
      await expectLater((await make('{')).json(), throwsA(isA<BadRequest>()));
      await expectLater((await make('[]')).json(), throwsA(isA<BadRequest>()));
      await expectLater(
        (await make(
          'a=%',
          contentType: 'application/x-www-form-urlencoded',
        )).form(),
        throwsA(isA<BadRequest>()),
      );
    });
  });

  group('middleware and API errors', () {
    test(
      'middleware short-circuit response still receives config headers',
      () async {
        final handler = createJasprNextHandler(
          config: _config(
            headers: const [
              HeaderRule(source: '/:path*', headers: {'x-cfg': '1'}),
            ],
          ),
          manifest: RouteManifest(
            middleware: MiddlewareModule(
              (ctx) async => Response(401, body: 'stop'),
            ),
            apis: [
              ApiRouteDef(
                path: '/api/thing',
                module: ApiRouteModule(
                  get: (req) async => Response.ok('never'),
                ),
              ),
            ],
          ),
        );
        final res = await _send(handler, 'GET', '/api/thing');
        expect(res.statusCode, 401);
        expect(res.bodyText, 'stop');
        expect(res.header('x-cfg'), '1');
      },
    );

    test('middleware exceptions map to redirects, HttpException and debug-aware 500', () async {
      Future<_Res> fromMiddleware(Object error, {bool debug = false}) async {
        final handler = createJasprNextHandler(
          config: _config(debug: debug),
          manifest: RouteManifest(
            middleware: MiddlewareModule((ctx) async => throw error),
            apis: [
              ApiRouteDef(
                path: '/api/thing',
                module: ApiRouteModule(get: (req) async => Response.ok('')),
              ),
            ],
          ),
        );
        return _send(handler, 'GET', '/api/thing');
      }

      final redirect = await fromMiddleware(
        const Redirect('/elsewhere', status: 302),
      );
      expect(redirect.statusCode, 302);
      expect(redirect.header('location'), '/elsewhere');
      final bad = await fromMiddleware(const BadRequest('nope'));
      expect(bad.statusCode, 400);
      expect(bad.header('content-type'), contains('text/html'));
      expect(bad.bodyText, contains('nope'));
      final hidden = await fromMiddleware(StateError('secret'));
      expect(hidden.statusCode, 500);
      expect(hidden.bodyText, contains('Internal Server Error'));
      expect(hidden.bodyText, isNot(contains('secret')));
      final shown = await fromMiddleware(StateError('secret'), debug: true);
      expect(shown.bodyText, contains('secret'));
    });

    test('API methods, 405 allow and error responses', () async {
      final handler = _apiHandler(
        methods: {
          'GET': (req) async => ApiResponse.json({'m': 'get'}),
          'POST': (req) async => ApiResponse.json({'m': 'post'}),
          'ANY': (req) async => ApiResponse.json({'m': 'any'}),
        },
      );
      expect((await _send(handler, 'GET', '/api/thing')).json(), {'m': 'get'});
      expect((await _send(handler, 'POST', '/api/thing')).json(), {
        'm': 'post',
      });
      expect((await _send(handler, 'DELETE', '/api/thing')).json(), {
        'm': 'any',
      });

      final getOnly = _apiHandler(
        methods: {'GET': (req) async => Response.ok('ok')},
      );
      final notAllowed = await _send(getOnly, 'DELETE', '/api/thing');
      expect(notAllowed.statusCode, 405);
      expect(notAllowed.header('allow'), 'GET, HEAD, OPTIONS');

      final head = await _send(getOnly, 'HEAD', '/api/thing');
      expect(head.statusCode, 200);
      expect(head.bodyText, isEmpty);
      final options = await _send(getOnly, 'OPTIONS', '/api/thing');
      expect(options.statusCode, 204);
      expect(options.header('allow'), 'GET, HEAD, OPTIONS');

      final errors = _apiHandler(
        methods: {
          'GET': (req) async {
            final mode = req.header('x-mode');
            if (mode == 'redirect') throw const Redirect('/target');
            if (mode == 'bad') throw const BadRequest('invalid');
            if (mode == 'notfound') throw const NotFound();
            throw StateError('boom');
          },
        },
      );
      final redirect = await _send(
        errors,
        'GET',
        '/api/thing',
        headers: {'x-mode': 'redirect'},
      );
      expect(redirect.statusCode, 307);
      expect(redirect.header('location'), '/target');
      final bad = await _send(
        errors,
        'GET',
        '/api/thing',
        headers: {'x-mode': 'bad'},
      );
      expect(bad.statusCode, 400);
      expect(bad.json(), {'error': 'invalid'});
      final nf = await _send(
        errors,
        'GET',
        '/api/thing',
        headers: {'x-mode': 'notfound'},
      );
      expect(nf.statusCode, 404);
      expect(nf.json(), {'error': 'Not Found'});
      final hidden = await _send(errors, 'GET', '/api/thing');
      expect(hidden.statusCode, 500);
      expect(hidden.json(), {'error': 'Internal Server Error'});

      final debugHandler = _apiHandler(
        config: _config(debug: true),
        methods: {'GET': (req) async => throw StateError('boom-detail')},
      );
      final shown = await _send(debugHandler, 'GET', '/api/thing');
      expect((shown.json()['error'] as String), contains('boom-detail'));
    });
  });

  group('pages and framework endpoints', () {
    PageRouteDef rootPage() => PageRouteDef(
      path: '/',
      page: PageModule(
        load: (ctx) async {
          ctx.meta.title = 'Home';
          return div([Component.text('hello-page')]);
        },
      ),
    );

    test('page methods, HEAD content length and /_nj/client.js', () async {
      final handler = createJasprNextHandler(
        config: _config(),
        manifest: RouteManifest(pages: [rootPage()]),
      );
      final get = await _send(handler, 'GET', '/');
      expect(get.statusCode, 200);
      expect(get.bodyText, contains('hello-page'));
      expect(get.bodyText, contains('<title>Home</title>'));
      expect(get.header('content-type'), contains('text/html'));
      final post = await _send(handler, 'POST', '/');
      expect(post.statusCode, 405);
      expect(post.header('allow'), 'GET, HEAD');
      final head = await _send(handler, 'HEAD', '/');
      expect(head.statusCode, 200);
      expect(head.bodyText, isEmpty);
      expect(head.header('content-length'), get.header('content-length'));

      final js = await _send(handler, 'GET', '/_nj/client.js');
      expect(js.statusCode, 200);
      expect(js.header('content-type'), contains('application/javascript'));
      expect(js.header('cache-control'), 'public, max-age=3600');
      expect(js.bodyText, contains('window.jasprNext'));
      final jsPost = await _send(handler, 'POST', '/_nj/client.js');
      expect(jsPost.statusCode, 405);
      expect(jsPost.header('allow'), 'GET, HEAD');
      final jsHead = await _send(handler, 'HEAD', '/_nj/client.js');
      expect(jsHead.statusCode, 200);
      expect(jsHead.bodyText, isEmpty);
      expect(jsHead.header('content-length'), isNotNull);

      final actionGet = await _send(handler, 'GET', '/_nj/action/nope');
      expect(actionGet.statusCode, 405);
      expect(actionGet.header('allow'), 'POST');
    });

    test('server render provides router state and Link attributes', () async {
      final handler = createJasprNextHandler(
        config: _config(),
        manifest: RouteManifest(
          pages: [
            PageRouteDef(
              path: '/about',
              page: PageModule(load: (ctx) async => const _RouterProbePage()),
            ),
          ],
        ),
      );
      final response = await _send(handler, 'GET', '/about?q=hi');
      expect(response.statusCode, 200);
      expect(response.bodyText, contains('data-nj-probe-path'));
      expect(response.bodyText, contains('/about'));
      expect(response.bodyText, contains('data-nj-link'));
      expect(response.bodyText, contains('href="/blog"'));
    });

    test('templates wrap segments in layout/template order', () async {
      final handler = createJasprNextHandler(
        config: _config(),
        manifest: RouteManifest(
          pages: [
            PageRouteDef(
              path: '/',
              page: PageModule(
                load: (ctx) async => div([Component.text('page-body')]),
              ),
              layouts: [
                LayoutModule(
                  render: (ctx, child, _) => div([
                    Component.text('root-layout['),
                    child,
                    Component.text(']'),
                  ]),
                ),
                LayoutModule(
                  render: (ctx, child, _) => div([
                    Component.text('blog-layout['),
                    child,
                    Component.text(']'),
                  ]),
                ),
              ],
              layoutKeys: const ['layout:', 'layout:blog'],
              templates: [
                TemplateModule(
                  (ctx, child) => div([
                    Component.text('root-template['),
                    child,
                    Component.text(']'),
                  ]),
                ),
                TemplateModule(
                  (ctx, child) => div([
                    Component.text('blog-template['),
                    child,
                    Component.text(']'),
                  ]),
                ),
              ],
              templateKeys: const ['template:', 'template:blog'],
            ),
          ],
        ),
      );
      final response = await _send(handler, 'GET', '/');
      expect(response.statusCode, 200);
      final body = response.bodyText;
      final order = [
        'root-layout[',
        'root-template[',
        'blog-layout[',
        'blog-template[',
        'page-body',
      ];
      var last = -1;
      for (final marker in order) {
        final index = body.indexOf(marker);
        expect(index, greaterThan(last), reason: '$marker order');
        last = index;
      }
      expect(body, contains('<!--nj:s:template:-->'));
      expect(body, contains('<!--nj:s:template:blog-->'));
    });

    test(
      'global-error renders without layouts when error boundary fails',
      () async {
        final handler = createJasprNextHandler(
          config: _config(),
          manifest: RouteManifest(
            pages: [
              PageRouteDef(
                path: '/boom',
                page: PageModule(load: (ctx) async => throw StateError('boom')),
              ),
            ],
            rootLayouts: [
              LayoutModule(
                render: (ctx, child, _) =>
                    div([Component.text('root-layout'), child]),
              ),
            ],
            globalError: ErrorModule((ctx) => throw StateError('error-broken')),
            globalErrorBoundary: GlobalErrorModule(
              (ctx) => div([Component.text('global-fallback:${ctx.error}')]),
            ),
          ),
        );
        final response = await _send(handler, 'GET', '/boom');
        expect(response.statusCode, 500);
        expect(response.bodyText, contains('global-fallback:Bad state: boom'));
        expect(response.bodyText, isNot(contains('root-layout')));
      },
    );

    test('dev reload endpoint and page marker', () async {
      final handler = createJasprNextHandler(
        config: _config(devReload: true),
        manifest: RouteManifest(
          pages: [
            PageRouteDef(
              path: '/',
              page: PageModule(
                load: (ctx) async => div([Component.text('dev-page')]),
              ),
            ),
          ],
        ),
      );
      final page = await _send(handler, 'GET', '/');
      expect(page.bodyText, contains('id="nj-dev"'));
      expect(page.bodyText, contains('"version"'));
      final version = await _send(handler, 'GET', '/_nj/dev/version');
      expect(version.statusCode, 200);
      expect(version.header('cache-control'), 'no-store');
      expect(version.json()['version'], isA<String>());
      final post = await _send(handler, 'POST', '/_nj/dev/version');
      expect(post.statusCode, 405);
    });

    test('streams the shell before resolving Suspense content', () async {
      final handler = createJasprNextHandler(
        config: _config(streaming: true),
        manifest: RouteManifest(
          pages: [
            PageRouteDef(
              path: '/stream',
              page: PageModule(
                load: (ctx) async => div([
                  Component.text('shell'),
                  Suspense(
                    fallback: div([Component.text('loading')]),
                    child: () async {
                      await Future<void>.delayed(
                        const Duration(milliseconds: 10),
                      );
                      return div([Component.text('dynamic')]);
                    },
                  ),
                ]),
              ),
            ),
          ],
        ),
      );
      final response = await handler(
        Request('GET', Uri.parse('http://localhost/stream')),
      );
      expect(response.statusCode, 200);
      final chunks = await response.read().map(utf8.decode).toList();
      final all = chunks.join();
      expect(chunks.first, contains('shell'));
      expect(chunks.first, contains('loading'));
      expect(chunks.first, isNot(contains('dynamic')));
      expect(all, contains('dynamic'));
      expect(all, contains('data-nj-suspense-content'));
      expect(all, contains('</html>'));
    });

    test('marks streamed client islands for hydration', () async {
      final handler = createJasprNextHandler(
        config: _config(streaming: true),
        manifest: RouteManifest(
          pages: [
            PageRouteDef(
              path: '/stream',
              page: PageModule(
                load: (ctx) async => div([
                  Suspense(
                    fallback: div([Component.text('loading')]),
                    child: () async => Component.fragment([
                      RawText('<!--@probe data<{}>-->'),
                      div([Component.text('island')]),
                      RawText('<!--/@probe-->'),
                    ]),
                  ),
                ]),
              ),
            ),
          ],
        ),
      );
      final response = await handler(
        Request('GET', Uri.parse('http://localhost/stream')),
      );
      final all = await response.read().map(utf8.decode).join();
      expect(all, contains('data-nj-hydrate="1"'));
      expect(all, contains('jasprnext:hydrate'));
    });

    test('streams Suspense chunks in completion order', () async {
      final handler = createJasprNextHandler(
        config: _config(streaming: true),
        manifest: RouteManifest(
          pages: [
            PageRouteDef(
              path: '/stream',
              page: PageModule(
                load: (ctx) async => div([
                  Component.text('shell'),
                  Suspense(
                    fallback: div([Component.text('slow-fallback')]),
                    child: () async {
                      await Future<void>.delayed(
                        const Duration(milliseconds: 30),
                      );
                      return div([Component.text('slow-content')]);
                    },
                  ),
                  Suspense(
                    fallback: div([Component.text('fast-fallback')]),
                    child: () async {
                      await Future<void>.delayed(
                        const Duration(milliseconds: 5),
                      );
                      return div([Component.text('fast-content')]);
                    },
                  ),
                ]),
              ),
            ),
          ],
        ),
      );
      final response = await handler(
        Request('GET', Uri.parse('http://localhost/stream')),
      );
      final all = await response.read().map(utf8.decode).join();
      expect(
        all.indexOf('fast-content'),
        lessThan(all.indexOf('slow-content')),
      );
    });

    test(
      'parallel slots render into ctx.slots with default fallback',
      () async {
        final handler = createJasprNextHandler(
          config: _config(),
          manifest: RouteManifest(
            pages: [
              PageRouteDef(
                path: '/',
                page: PageModule(
                  load: (ctx) async => div([Component.text('main-page')]),
                ),
                layouts: [
                  LayoutModule(
                    render: (ctx, child, _) => div([
                      Component.text('layout:'),
                      child,
                      ctx.slot('modal'),
                      ctx.slot('aside'),
                    ]),
                  ),
                ],
                layoutKeys: const ['layout:'],
                slots: {
                  'modal': SlotModule(
                    page: PageModule(
                      load: (ctx) async => div([Component.text('modal-page')]),
                    ),
                    key: 'slot:modal',
                  ),
                  'aside': SlotModule(
                    defaultPage: DefaultModule(
                      (ctx) async => div([Component.text('aside-default')]),
                    ),
                    key: 'slot:aside',
                  ),
                },
              ),
            ],
          ),
        );
        final response = await _send(handler, 'GET', '/');
        expect(response.statusCode, 200);
        expect(response.bodyText, contains('main-page'));
        expect(response.bodyText, contains('modal-page'));
        expect(response.bodyText, contains('aside-default'));
        expect(response.bodyText, contains('<!--nj:s:slot:modal-->'));
        expect(response.bodyText, contains('<!--nj:s:slot:aside-->'));
      },
    );

    test(
      'soft navigation selects an intercepting route for its source',
      () async {
        final normal = PageRouteDef(
          path: '/photo/[id]',
          page: PageModule(
            load: (ctx) async => div([Component.text('normal-photo')]),
          ),
        );
        final intercepted = PageRouteDef(
          path: '/photo/[id]',
          intercepting: true,
          interceptSource: '/feed',
          page: PageModule(
            load: (ctx) async => div([Component.text('modal-photo')]),
          ),
        );
        final handler = createJasprNextHandler(
          config: _config(),
          manifest: RouteManifest(pages: [intercepted, normal]),
        );
        Future<_Res> nav({String? from}) => _send(
          handler,
          'GET',
          '/photo/1',
          headers: {
            'x-jasprnext-nav': '1',
            'x-jasprnext-segments': Uri.encodeComponent(
              jsonEncode(['page:/feed']),
            ),
            'x-jasprnext-from': ?from,
          },
        );
        final interceptedNav = await nav(from: '/feed');
        expect(interceptedNav.json()['html'], contains('modal-photo'));
        expect(interceptedNav.json()['html'], isNot(contains('normal-photo')));
        final normalNav = await nav();
        expect(normalNav.json()['html'], contains('normal-photo'));
        expect(normalNav.json()['html'], isNot(contains('modal-photo')));
      },
    );

    test('non-intercepting routes win over intercepting routes', () async {
      final normal = PageRouteDef(
        path: '/photo/[id]',
        page: PageModule(
          load: (ctx) async => div([Component.text('normal-photo')]),
        ),
      );
      final intercepted = PageRouteDef(
        path: '/photo/[id]',
        intercepting: true,
        page: PageModule(
          load: (ctx) async => div([Component.text('intercepted-photo')]),
        ),
      );
      final both = createJasprNextHandler(
        config: _config(),
        manifest: RouteManifest(pages: [intercepted, normal]),
      );
      final direct = await _send(both, 'GET', '/photo/1');
      expect(direct.bodyText, contains('normal-photo'));
      expect(direct.bodyText, isNot(contains('intercepted-photo')));

      final onlyIntercepting = createJasprNextHandler(
        config: _config(),
        manifest: RouteManifest(pages: [intercepted]),
      );
      final fallback = await _send(onlyIntercepting, 'GET', '/photo/1');
      expect(fallback.bodyText, contains('intercepted-photo'));
    });

    test(
      'soft navigation returns slot replacements for shared layouts',
      () async {
        final layout = LayoutModule(
          render: (ctx, child, _) => div([child, ctx.slot('modal')]),
        );
        PageRouteDef page(String path, String label, String modal) =>
            PageRouteDef(
              path: path,
              page: PageModule(
                load: (ctx) async => div([Component.text(label)]),
              ),
              layouts: [layout],
              layoutKeys: const ['layout:'],
              slots: {
                'modal': SlotModule(
                  page: PageModule(
                    load: (ctx) async => div([Component.text(modal)]),
                  ),
                  key: 'slot:modal',
                ),
              },
            );
        final handler = createJasprNextHandler(
          config: _config(),
          manifest: RouteManifest(
            pages: [
              page('/feed', 'feed-page', 'modal-v1'),
              page('/feed/photo', 'photo-page', 'modal-v2'),
            ],
          ),
        );
        final response = await _send(
          handler,
          'GET',
          '/feed/photo',
          headers: {
            'x-jasprnext-nav': '1',
            'x-jasprnext-segments': Uri.encodeComponent(
              jsonEncode(['layout:', 'page:/feed']),
            ),
          },
        );
        final data = response.json();
        expect(data['html'], contains('photo-page'));
        expect(data['replacements'], isA<List>());
        final replacements = data['replacements'] as List;
        expect(replacements, hasLength(1));
        expect((replacements.first as Map)['key'], 'slot:modal');
        expect((replacements.first as Map)['html'], contains('modal-v2'));
      },
    );

    test('embeds all per-layout loading templates', () async {
      final handler = createJasprNextHandler(
        config: _config(),
        manifest: RouteManifest(
          pages: [
            PageRouteDef(
              path: '/blog',
              page: PageModule(
                load: (ctx) async => div([Component.text('blog-page')]),
              ),
              loadings: [
                LoadingModule(() => div([Component.text('root-loading')])),
                LoadingModule(() => div([Component.text('blog-loading')])),
              ],
              loadingKeys: const ['loading:', 'loading:blog'],
              loading: LoadingModule(
                () => div([Component.text('blog-loading')]),
              ),
              loadingKey: 'loading:blog',
            ),
          ],
        ),
      );
      final response = await _send(handler, 'GET', '/blog');
      expect(response.bodyText, contains('data-nj-loading="loading:"'));
      expect(response.bodyText, contains('data-nj-loading="loading:blog"'));
      expect(response.bodyText, contains('root-loading'));
      expect(response.bodyText, contains('blog-loading'));
    });

    test(
      'serves metadata routes with content types and method rules',
      () async {
        final handler = createJasprNextHandler(
          config: _config(),
          manifest: RouteManifest(
            metadataRoutes: [
              MetadataRouteDef(
                path: '/sitemap.xml',
                contentType: 'application/xml; charset=utf-8',
                build: () async => renderSitemap([
                  const SitemapEntry('https://example.com/', priority: 1),
                ]),
              ),
              MetadataRouteDef(
                path: '/robots.txt',
                contentType: 'text/plain; charset=utf-8',
                build: () async => renderRobots(
                  const RobotsConfig(
                    rules: [
                      RobotsRule(userAgent: '*', allow: ['/']),
                    ],
                    sitemap: 'https://example.com/sitemap.xml',
                  ),
                ),
              ),
              MetadataRouteDef(
                path: '/manifest.webmanifest',
                contentType: 'application/manifest+json; charset=utf-8',
                build: () async =>
                    renderWebManifest({'name': 'Demo', 'short_name': 'D'}),
              ),
            ],
          ),
        );
        final sitemap = await _send(handler, 'GET', '/sitemap.xml');
        expect(sitemap.statusCode, 200);
        expect(sitemap.header('content-type'), contains('application/xml'));
        expect(sitemap.bodyText, contains('<loc>https://example.com/</loc>'));
        final robots = await _send(handler, 'GET', '/robots.txt');
        expect(robots.header('content-type'), contains('text/plain'));
        expect(
          robots.bodyText,
          contains('Sitemap: https://example.com/sitemap.xml'),
        );
        final manifest = await _send(handler, 'GET', '/manifest.webmanifest');
        expect(
          manifest.header('content-type'),
          contains('application/manifest+json'),
        );
        expect(manifest.json(), {'name': 'Demo', 'short_name': 'D'});
        final post = await _send(handler, 'POST', '/sitemap.xml');
        expect(post.statusCode, 405);
        expect(post.header('allow'), 'GET, HEAD');
        final head = await _send(handler, 'HEAD', '/sitemap.xml');
        expect(head.statusCode, 200);
        expect(head.bodyText, isEmpty);
      },
    );

    test('client runtime handles error reset buttons', () async {
      final handler = createJasprNextHandler(
        config: _config(),
        manifest: RouteManifest(
          pages: [
            PageRouteDef(
              path: '/boom',
              page: PageModule(load: (ctx) async => throw StateError('boom')),
            ),
          ],
          globalError: ErrorModule(
            (ctx) => div([
              Component.text('failed'),
              errorResetButton(label: 'Retry'),
            ]),
          ),
        ),
      );
      final errorPage = await _send(handler, 'GET', '/boom');
      expect(errorPage.statusCode, 500);
      expect(errorPage.bodyText, contains('data-nj-error-reset'));
      expect(errorPage.bodyText, contains('Retry'));
      final js = await _send(handler, 'GET', '/_nj/client.js');
      expect(js.bodyText, contains('data-nj-error-reset'));
      expect(js.bodyText, contains('reset: function'));
    });

    test(
      'not_found/error pages use fresh scopes and fall back to plain HTML',
      () async {
        final handler = createJasprNextHandler(
          config: _config(debug: true),
          manifest: RouteManifest(
            pages: [
              PageRouteDef(
                path: '/boom',
                page: PageModule(
                  load: (ctx) async {
                    ctx.meta.title = 'Boom';
                    throw StateError('boom');
                  },
                ),
              ),
            ],
            globalNotFound: NotFoundModule(
              (ctx) => div([Component.text('missing:${ctx.path}')]),
            ),
            globalError: ErrorModule(
              (ctx) => div([Component.text('error:${ctx.error}')]),
            ),
          ),
        );
        final missing = await _send(handler, 'GET', '/nope');
        expect(missing.statusCode, 404);
        expect(missing.bodyText, contains('missing:/nope'));
        final boom = await _send(handler, 'GET', '/boom');
        expect(boom.statusCode, 500);
        expect(boom.bodyText, contains('error:'));
        expect(boom.bodyText, isNot(contains('<title>Boom</title>')));
      },
    );
  });

  group('prerender endpoint', () {
    test(
      'HIT, query passthrough, HEAD, nav bypass and tag invalidation',
      () async {
        final dir = Directory.systemTemp.createTempSync(
          'nj_behavior_prerender_',
        );
        addTearDown(() => dir.deleteSync(recursive: true));
        final manifest = RouteManifest(
          pages: [
            PageRouteDef(
              path: '/about',
              page: PageModule(
                prerender: const PrerenderConfig(tags: {'about'}),
                load: (ctx) async {
                  ctx.meta.title = 'About';
                  return div([Component.text('about-v1')]);
                },
              ),
            ),
          ],
        );
        final config = _config(prerenderDir: dir.path);
        expect(
          await prerenderApp(
            config: config,
            manifest: manifest,
            outputDir: dir.path,
          ),
          1,
        );
        final handler = createJasprNextHandler(
          config: config,
          manifest: manifest,
        );

        final hit = await _send(handler, 'GET', '/about');
        expect(hit.statusCode, 200);
        expect(hit.header('x-jasprnext-prerender'), 'HIT');
        expect(hit.bodyText, contains('about-v1'));

        final withQuery = await _send(handler, 'GET', '/about?x=1');
        expect(withQuery.header('x-jasprnext-prerender'), 'HIT');
        expect(withQuery.bodyText, contains('about-v1'));

        final head = await _send(handler, 'HEAD', '/about');
        expect(head.statusCode, 200);
        expect(head.bodyText, isEmpty);
        expect(head.header('x-jasprnext-prerender'), 'HIT');
        expect(head.header('content-length'), hit.header('content-length'));

        final nav = await _send(
          handler,
          'GET',
          '/about?x=1',
          headers: {
            'x-jasprnext-nav': '1',
            'x-jasprnext-segments': Uri.encodeComponent(
              jsonEncode(['page:/about']),
            ),
          },
        );
        expect(nav.header('content-type'), contains('application/json'));
        final data = nav.json();
        expect(data['type'], 'segment');
        expect(data['replace'], 'page:/about');
        expect(data['html'], contains('about-v1'));

        revalidateTag('about');
        final stale = await _send(handler, 'GET', '/about');
        expect(stale.header('x-jasprnext-prerender'), 'STALE');
        expect(stale.bodyText, contains('about-v1'));

        for (var i = 0; i < 150; i++) {
          await Future<void>.delayed(const Duration(milliseconds: 20));
          final candidate = await _send(handler, 'GET', '/about');
          if (candidate.header('x-jasprnext-prerender') == 'HIT') return;
        }
        fail('prerendered page was not regenerated');
      },
    );
  });

  test('partial prerender serves a static shell and streams holes', () async {
    final dir = Directory.systemTemp.createTempSync('nj_behavior_ppr_');
    addTearDown(() => dir.deleteSync(recursive: true));
    final manifest = RouteManifest(
      pages: [
        PageRouteDef(
          path: '/partial',
          page: PageModule(
            prerender: const PrerenderConfig(partial: true),
            load: (ctx) async => div([
              Component.text('ppr-shell'),
              Suspense(
                fallback: div([Component.text('ppr-fallback')]),
                child: () async => div([Component.text('ppr-dynamic')]),
              ),
            ]),
          ),
        ),
      ],
    );
    final config = _config(prerenderDir: dir.path, streaming: true);
    expect(
      await prerenderApp(
        config: config,
        manifest: manifest,
        outputDir: dir.path,
      ),
      1,
    );
    final shell = File('${dir.path}/partial.html').readAsStringSync();
    expect(shell, contains('ppr-fallback'));
    expect(shell, isNot(contains('ppr-dynamic')));

    final handler = createJasprNextHandler(config: config, manifest: manifest);
    final response = await handler(
      Request('GET', Uri.parse('http://localhost/partial')),
    );
    expect(response.statusCode, 200);
    expect(response.headers['x-jasprnext-ppr'], 'HIT');
    final chunks = await response.read().map(utf8.decode).toList();
    expect(chunks.first, contains('ppr-shell'));
    expect(chunks.first, contains('ppr-fallback'));
    expect(chunks.first, isNot(contains('ppr-dynamic')));
    expect(chunks.join(), contains('ppr-dynamic'));
  });

  group('static assets', () {
    test(
      'serves files, directories, shadows routes and never hijacks /',
      () async {
        final dir = Directory.systemTemp.createTempSync('nj_behavior_static_');
        addTearDown(() => dir.deleteSync(recursive: true));
        File('${dir.path}/hello.txt').writeAsStringSync('hello');
        File('${dir.path}/index.html').writeAsStringSync('ROOTINDEX');
        File('${dir.path}/api/posts').parent.createSync(recursive: true);
        File('${dir.path}/api/posts').writeAsStringSync('STATIC');
        File('${dir.path}/docs/index.html').parent.createSync(recursive: true);
        File('${dir.path}/docs/index.html').writeAsStringSync('DOCS');

        final handler = createJasprNextHandler(
          config: _config(webDir: dir.path),
          manifest: RouteManifest(
            apis: [
              ApiRouteDef(
                path: '/api/posts',
                module: ApiRouteModule(
                  get: (req) async => ApiResponse.json({'from': 'route'}),
                ),
              ),
            ],
          ),
        );
        final file = await _send(handler, 'GET', '/hello.txt?cache=1');
        expect(file.statusCode, 200);
        expect(file.bodyText, 'hello');
        final shadowed = await _send(handler, 'GET', '/api/posts');
        expect(shadowed.statusCode, 200);
        expect(shadowed.bodyText, 'STATIC');
        final notGet = await _send(handler, 'DELETE', '/api/posts');
        expect(notGet.statusCode, 405);
        final directoryFile = await _send(handler, 'GET', '/docs/index.html');
        expect(directoryFile.statusCode, 200);
        expect(directoryFile.bodyText, 'DOCS');
        final slashHandler = createJasprNextHandler(
          config: _config(webDir: dir.path, trailingSlash: true),
          manifest: const RouteManifest(),
        );
        final directory = await _send(slashHandler, 'GET', '/docs/');
        expect(directory.statusCode, 200);
        expect(directory.bodyText, 'DOCS');
        final root = await _send(handler, 'GET', '/');
        expect(root.statusCode, 404);
        expect(root.bodyText, isNot(contains('ROOTINDEX')));
      },
    );
  });

  group('server actions', () {
    late List<ServerAction> actions;

    setUp(() {
      actions = [
        ServerAction(
          'echo',
          (ctx, args) async => {
            'title': args.requireString('title'),
            'n': args.requireInt('n'),
            'done': args.boolean('done'),
          },
        ),
        ServerAction(
          'redir',
          (ctx, args) async => throw const Redirect('/next'),
        ),
        ServerAction(
          'bad',
          (ctx, args) async => throw const BadRequest('oops'),
        ),
        ServerAction('boom', (ctx, args) async => throw StateError('kaboom')),
        ServerAction('notjson', (ctx, args) async => Object()),
        ServerAction('cookies', (ctx, args) async {
          ctx.setCookie('a', '1', httpOnly: true);
          ctx.clearCookie('a');
          return 'ok';
        }),
      ];
    });

    Handler handler({bool debug = false}) => createJasprNextHandler(
      config: _config(debug: debug),
      manifest: RouteManifest(actions: actions),
    );

    test(
      'form POST parses fields and redirects 303 to same-origin referer',
      () async {
        final res = await _send(
          handler(),
          'POST',
          actionUrl(actions.first),
          headers: {
            'content-type': 'application/x-www-form-urlencoded',
            'referer': 'http://localhost/todos?a=1',
          },
          body: 'title=Hi+there&n=4&done=on',
        );
        expect(res.statusCode, 303);
        expect(res.header('location'), '/todos?a=1');
      },
    );

    test('referer fallback rejects missing or cross-origin referers', () async {
      final missing = await _send(
        handler(),
        'POST',
        actionUrl(actions.first),
        headers: {'content-type': 'application/x-www-form-urlencoded'},
        body: 'title=Hi&n=1',
      );
      expect(missing.header('location'), '/');
      final cross = await _send(
        handler(),
        'POST',
        actionUrl(actions.first),
        headers: {
          'content-type': 'application/x-www-form-urlencoded',
          'referer': 'https://evil.example/x',
        },
        body: 'title=Hi&n=1',
      );
      expect(cross.header('location'), '/');
    });

    test('JSON and form with x-nj-action return JSON results', () async {
      final json = await _send(
        handler(),
        'POST',
        actionUrl(actions.first),
        headers: {'content-type': 'application/json'},
        body: jsonEncode({'title': 'Hi', 'n': 2, 'done': true}),
      );
      expect(json.statusCode, 200);
      expect(json.json(), {
        'ok': true,
        'result': {'title': 'Hi', 'n': 2, 'done': true},
      });
      final form = await _send(
        handler(),
        'POST',
        actionUrl(actions.first),
        headers: {
          'content-type': 'application/x-www-form-urlencoded',
          'x-nj-action': '1',
        },
        body: 'title=Form&n=3',
      );
      expect(form.statusCode, 200);
      expect((form.json()['result'] as Map)['title'], 'Form');
      final accept = await _send(
        handler(),
        'POST',
        actionUrl(actions.first),
        headers: {
          'content-type': 'application/x-www-form-urlencoded',
          'accept': 'application/json',
        },
        body: 'title=Accept&n=1',
      );
      expect(accept.header('content-type'), contains('application/json'));
    });

    test(
      'redirect and error handling differ between form and JSON requests',
      () async {
        final formRedirect = await _send(
          handler(),
          'POST',
          actionUrl(actions[1]),
          headers: {'content-type': 'application/x-www-form-urlencoded'},
          body: '',
        );
        expect(formRedirect.statusCode, 303);
        expect(formRedirect.header('location'), '/next');
        final jsonRedirect = await _send(
          handler(),
          'POST',
          actionUrl(actions[1]),
          headers: {'content-type': 'application/json'},
          body: '{}',
        );
        expect(jsonRedirect.statusCode, 200);
        expect(jsonRedirect.json(), {'ok': true, 'redirect': '/next'});
        final badForm = await _send(
          handler(),
          'POST',
          actionUrl(actions[2]),
          headers: {'content-type': 'application/x-www-form-urlencoded'},
          body: '',
        );
        expect(badForm.statusCode, 400);
        expect(badForm.bodyText, contains('oops'));
        final badJson = await _send(
          handler(),
          'POST',
          actionUrl(actions[2]),
          headers: {'content-type': 'application/json'},
          body: '{}',
        );
        expect(badJson.statusCode, 400);
        expect(badJson.json(), {'ok': false, 'error': 'oops'});
        final hidden = await _send(
          handler(),
          'POST',
          actionUrl(actions[3]),
          headers: {'content-type': 'application/json'},
          body: '{}',
        );
        expect(hidden.statusCode, 500);
        expect(hidden.json()['ok'], isFalse);
        expect(hidden.json()['error'], 'Internal Server Error');
        expect(hidden.json()['digest'], isA<String>());
        final shown = await _send(
          handler(debug: true),
          'POST',
          actionUrl(actions[3]),
          headers: {'content-type': 'application/json'},
          body: '{}',
        );
        expect((shown.json()['error'] as String), contains('kaboom'));
      },
    );

    test(
      'action argument validation, bodies and JSON encoding errors',
      () async {
        final missing = await _send(
          handler(),
          'POST',
          actionUrl(actions.first),
          headers: {'content-type': 'application/json'},
          body: '{"n":1}',
        );
        expect(missing.statusCode, 400);
        expect((missing.json()['error'] as String), contains('title'));
        final malformed = await _send(
          handler(),
          'POST',
          actionUrl(actions.first),
          headers: {'content-type': 'application/json'},
          body: '{',
        );
        expect(malformed.statusCode, 400);
        expect(malformed.json(), {'ok': false, 'error': 'Invalid JSON body'});
        final array = await _send(
          handler(),
          'POST',
          actionUrl(actions.first),
          headers: {'content-type': 'application/json'},
          body: '[1]',
        );
        expect(array.json(), {
          'ok': false,
          'error': 'Expected a JSON object of arguments',
        });
        final multipart = await _send(
          handler(),
          'POST',
          actionUrl(actions.first),
          headers: {'content-type': 'multipart/form-data; boundary=x'},
          body: '--x--',
        );
        expect(multipart.statusCode, 400);
        expect(
          (multipart.json()['error'] as String),
          contains('multipart/form-data'),
        );
        final notJson = await _send(
          handler(),
          'POST',
          actionUrl(actions[4]),
          headers: {'content-type': 'application/json'},
          body: '{}',
        );
        expect(notJson.statusCode, 500);
        expect(notJson.json(), {
          'ok': false,
          'error': 'Action result is not JSON-encodable',
        });
        final badForm = await _send(
          handler(),
          'POST',
          actionUrl(actions.first),
          headers: {'content-type': 'application/x-www-form-urlencoded'},
          body: 'title=%ZZ&n=1',
        );
        expect(badForm.statusCode, 400);
        expect(badForm.json(), {'ok': false, 'error': 'Invalid form body'});
      },
    );

    test('origin checks and cookie responses', () async {
      Future<_Res> post(String origin) => _send(
        handler(),
        'POST',
        actionUrl(actions[5]),
        headers: {'content-type': 'application/json', 'origin': origin},
        body: '{}',
      );
      expect((await post('http://localhost')).statusCode, 200);
      expect((await post('null')).statusCode, 200);
      final rejected = await post('https://evil.example');
      expect(rejected.statusCode, 403);
      expect(rejected.bodyText, 'Cross-origin action rejected');
      expect(rejected.header('content-type'), contains('application/json'));
      expect((await post('::')).statusCode, 403);
      final cookies = await _send(
        handler(),
        'POST',
        actionUrl(actions[5]),
        headers: {'content-type': 'application/json'},
        body: '{}',
      );
      expect(cookies.headerAll('set-cookie'), [
        'a=1; Path=/; HttpOnly',
        'a=; Path=/; Max-Age=0',
      ]);
    });

    test('unknown actions, method restrictions and duplicate names', () async {
      final unknown = await _send(
        handler(),
        'POST',
        '/_nj/action/nope',
        headers: {'content-type': 'application/x-www-form-urlencoded'},
        body: '',
      );
      expect(unknown.statusCode, 404);
      expect(unknown.json(), {'error': 'Unknown action "nope"'});
      expect(
        () => createJasprNextHandler(
          config: _config(),
          manifest: RouteManifest(
            actions: [
              ServerAction('dup', (ctx, args) async => null),
              ServerAction('dup', (ctx, args) async => null),
            ],
          ),
        ),
        throwsArgumentError,
      );
    });
  });
}

class _RouterProbePage extends StatelessComponent {
  const _RouterProbePage();

  @override
  Component build(BuildContext context) {
    final pathname = usePathname(context);
    return div([
      span(
        attributes: const {'data-nj-probe-path': ''},
        [Component.text(pathname)],
      ),
      Link('/blog', children: [Component.text('to blog')]),
    ]);
  }
}
