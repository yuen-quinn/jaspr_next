import 'dart:convert';

import 'package:jaspr_next/server.dart';
import 'package:test/test.dart';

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

Handler _handler({required RouteManifest manifest, JasprNextConfig? config}) =>
    createJasprNextHandler(
      config:
          config ??
          const JasprNextConfig(
            webDir: '/nonexistent-next-jaspr-web',
            prerenderDir: '/nonexistent-next-jaspr-prerender',
          ),
      manifest: manifest,
    );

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

ApiRouteDef _api(String path, {ApiFn? get, ApiFn? post}) => ApiRouteDef(
  path: path,
  module: ApiRouteModule(
    get: get ?? (req) async => ApiResponse.json({'path': req.path}),
    post: post,
  ),
);

void main() {
  group('NextURL', () {
    test('parses and mutates pathname, query and hash', () {
      final url = NextURL.parse(
        'http://localhost:8080/blog/hello?tag=a&tag=b#top',
      );
      expect(url.pathname, '/blog/hello');
      expect(url.hostname, 'localhost');
      expect(url.host, 'localhost:8080');
      expect(url.origin, 'http://localhost:8080');
      expect(url.search, '?tag=a&tag=b');
      expect(url.searchParams.get('tag'), 'a');
      expect(url.searchParams.getAll('tag'), ['a', 'b']);
      expect(url.hash, '#top');

      url.pathname = '/login';
      url.searchParams.set('next', '/blog');
      url.searchParams.append('tag', 'c');
      url.hash = 'section';

      expect(url.pathname, '/login');
      expect(url.searchParams.get('next'), '/blog');
      expect(url.searchParams.getAll('tag'), ['a', 'b', 'c']);
      expect(
        url.href,
        'http://localhost:8080/login?tag=a&tag=b&tag=c&next=%2Fblog#section',
      );
    });

    test('clone is detached and relative URLs resolve against base', () {
      final url = NextURL.parse('/a?x=1', base: 'https://example.com/base');
      expect(url.href, 'https://example.com/a?x=1');

      final copy = url.clone()..pathname = '/b';
      expect(url.pathname, '/a');
      expect(copy.pathname, '/b');
      expect(copy.searchParams.get('x'), '1');
    });

    test('parse encodes search params and delete removes them', () {
      final url = NextURL.parse('/a?x=hello%20world', base: 'http://localhost');
      expect(url.searchParams.get('x'), 'hello world');
      url.searchParams.delete('x');
      expect(url.search, '');
      expect(url.href, 'http://localhost/a');
    });
  });

  group('NextHeaders and cookies', () {
    test('headers are case-insensitive and implement Map', () {
      final headers = NextHeaders({
        'X-Test': 'one',
        'content-type': 'text/plain',
      });
      expect(headers.get('x-test'), 'one');
      expect(headers['X-TEST'], 'one');
      expect(headers.has('Content-Type'), isTrue);
      headers.set('x-test', 'two');
      headers.append('X-Test', 'three');
      expect(headers['x-test'], 'two, three');
      expect(headers.delete('CONTENT-TYPE'), isTrue);
      expect(headers.containsKey('content-type'), isFalse);
      expect(headers.toMap(), {'x-test': 'two, three'});
    });

    test('RequestCookies supports map and Web-style access', () {
      final cookies = RequestCookies.fromHeader('a=1; b=two');
      expect(cookies['a'], '1');
      expect(cookies.get('b')?.value, 'two');
      expect(cookies.has('a'), isTrue);
      expect(cookies.getAll().map((c) => c.name), ['a', 'b']);
      cookies.set('c', '3');
      cookies.delete('a');
      expect(cookies['a'], isNull);
      expect(cookies.toHeader(), 'b=two; c=3');
    });

    test('ResponseCookies serializes attributes and deletions', () {
      final cookies = ResponseCookies();
      cookies.set(
        'session',
        'abc',
        httpOnly: true,
        secure: true,
        sameSite: 'Lax',
        maxAge: 60,
        path: '/app',
      );
      cookies.set('theme', 'dark');
      cookies.delete('gone');
      final headers = cookies.toSetCookieHeaders();
      expect(headers, [
        'session=abc; Path=/app; Max-Age=60; HttpOnly; Secure; SameSite=Lax',
        'theme=dark; Path=/',
        'gone=; Path=/; Max-Age=0; Expires=Thu, 01 Jan 1970 00:00:00 GMT',
      ]);
      expect(cookies.get('session')?.value, 'abc');
      expect(cookies.has('gone'), isFalse);
      cookies.delete('theme');
      expect(cookies.get('theme'), isNull);
    });
  });

  group('matcher compilation', () {
    test('path-to-regexp style patterns', () {
      bool m(String pattern, String path) =>
          compileMiddlewarePathPattern(pattern).hasMatch(path);
      expect(m('/about/:path*', '/about'), isTrue);
      expect(m('/about/:path*', '/about/a/b'), isTrue);
      expect(m('/about/:path*', '/aboutish'), isFalse);
      expect(m('/api/:path+', '/api/a'), isTrue);
      expect(m('/api/:path+', '/api'), isFalse);
      expect(m('/users/:id', '/users/42'), isTrue);
      expect(m('/users/:id', '/users/42/edit'), isFalse);
      expect(m('/users/:id(\\d+)', '/users/42'), isTrue);
      expect(m('/users/:id(\\d+)', '/users/abc'), isFalse);
      expect(m('/:path*', '/'), isTrue);
      expect(m('/:path*', '/a/b'), isTrue);
      expect(m('/((?!api|_nj).*)', '/blog'), isTrue);
      expect(m('/((?!api|_nj).*)', '/api/posts'), isFalse);
      expect(m('/files/*', '/files/a/b.txt'), isTrue);
      expect(m('/a.b', '/a.b'), isTrue);
      expect(m('/a.b', '/axb'), isFalse);
    });

    test('invalid matcher raises an informative error', () {
      expect(
        () => MiddlewareModule((req) async => null, matcher: 42),
        returnsNormally,
      );
      expect(() => MiddlewareMatcherSet.compile(42), throwsArgumentError);
      expect(
        () => MiddlewareMatcherSet.compile([
          const MiddlewareMatcher(
            '/x',
            has: [MiddlewareCondition(type: 'unknown', key: 'k')],
          ),
        ]),
        throwsFormatException,
      );
      expect(
        () => MiddlewareMatcherSet.fromModule(
          MiddlewareModule(
            (req) async => null,
            matcher: '/a',
            config: const MiddlewareConfig(),
          ),
        ),
        throwsArgumentError,
      );
    });

    test(
      'has and missing conditions match headers, cookies, query and host',
      () {
        final request = NextRequest(
          Request(
            'GET',
            Uri.parse('http://example.com/api/items?role=admin&role=owner'),
            headers: {'x-api-key': 'key123', 'cookie': 'session=ok'},
          ),
          path: '/api/items',
        );
        final set = MiddlewareMatcherSet.compile([
          const MiddlewareMatcher(
            '/api/:path*',
            has: [
              MiddlewareCondition.header('x-api-key', value: r'^key\d+$'),
              MiddlewareCondition.cookie('session', value: r'^ok$'),
              MiddlewareCondition.query('role', value: 'owner'),
            ],
            missing: [MiddlewareCondition.query('debug')],
          ),
        ]);
        expect(set.matches(request), isTrue);

        final noSession = MiddlewareMatcherSet.compile([
          const MiddlewareMatcher(
            '/api/:path*',
            has: [MiddlewareCondition.cookie('session')],
          ),
        ]);
        expect(noSession.matches(request), isTrue);
        expect(
          MiddlewareMatcherSet.compile([
            const MiddlewareMatcher(
              '/api/:path*',
              has: [MiddlewareCondition.header('x-api-key', value: 'nope')],
            ),
          ]).matches(request),
          isFalse,
        );
        expect(
          MiddlewareMatcherSet.compile([
            const MiddlewareMatcher(
              '/:path*',
              missing: [MiddlewareCondition.host('example\\.com')],
            ),
          ]).matches(request),
          isFalse,
        );
      },
    );
  });

  group('middleware pipeline', () {
    test('NextResponse.next forwards response headers and cookies', () async {
      final handler = _handler(
        manifest: RouteManifest(
          middleware: MiddlewareModule((req) async {
            final res = NextResponse.next();
            res.headers.set('x-middleware', 'on');
            res.cookies.set('seen', '1', httpOnly: true);
            return res;
          }),
          apis: [_api('/api/thing')],
        ),
      );
      final res = await _send(handler, 'GET', '/api/thing');
      expect(res.statusCode, 200);
      expect(res.header('x-middleware'), 'on');
      expect(res.headerAll('set-cookie'), ['seen=1; Path=/; HttpOnly']);
      expect(res.json(), {'path': '/api/thing'});
    });

    test(
      'request header and cookie mutation reaches API and page contexts',
      () async {
        final handler = _handler(
          manifest: RouteManifest(
            middleware: MiddlewareModule((req) async {
              req.headers.set('x-user', 'alice');
              req.headers.delete('x-remove-me');
              req.cookies.set('role', 'admin');
              req.cookies.delete('stale');
              return NextResponse.next();
            }),
            apis: [
              _api(
                '/api/echo',
                post: (req) async => ApiResponse.json({
                  'user': req.header('x-user'),
                  'removed': req.header('x-remove-me'),
                  'role': req.cookies['role'],
                  'stale': req.cookies['stale'],
                  'cookieHeader': req.headers.get('cookie'),
                  'body': await req.json(),
                }),
              ),
            ],
          ),
        );
        final res = await _send(
          handler,
          'POST',
          '/api/echo',
          headers: {
            'x-remove-me': 'yes',
            'cookie': 'stale=1; keep=yes',
            'content-type': 'application/json',
          },
          body: '{"hello":"world"}',
        );
        expect(res.statusCode, 200);
        final data = res.json();
        expect(data['user'], 'alice');
        expect(data['removed'], isNull);
        expect(data['role'], 'admin');
        expect(data['stale'], isNull);
        expect(data['cookieHeader'], 'keep=yes; role=admin');
        expect(data['body'], {'hello': 'world'});
      },
    );

    test('NextRequestInit headers are merged explicitly', () async {
      final handler = _handler(
        manifest: RouteManifest(
          middleware: MiddlewareModule(
            (req) async => NextResponse.next(
              request: const NextRequestInit(
                headers: {'x-from-init': 'yes', 'x-user': 'bob'},
              ),
            ),
          ),
          apis: [
            _api(
              '/api/who',
              get: (req) async => ApiResponse.json({
                'init': req.header('x-from-init'),
                'user': req.header('x-user'),
                'cookie': req.cookies['a'],
              }),
            ),
          ],
        ),
      );
      final res = await _send(
        handler,
        'GET',
        '/api/who',
        headers: {'x-user': 'alice', 'cookie': 'a=1'},
      );
      expect(res.json(), {'init': 'yes', 'user': 'bob', 'cookie': '1'});
    });

    test('page middleware mutations are visible in page load', () async {
      final handler = _handler(
        manifest: RouteManifest(
          middleware: MiddlewareModule((req) async {
            req.headers.set('x-tenant', 'acme');
            req.cookies.set('ab', 'test');
            return NextResponse.next();
          }),
          pages: [
            PageRouteDef(
              path: '/',
              page: PageModule(
                load: (ctx) async => div([
                  Component.text(
                    '${ctx.header('x-tenant')}|${ctx.cookies['ab']}|${ctx.request.headers['x-tenant']}',
                  ),
                ]),
              ),
            ),
          ],
        ),
      );
      final res = await _send(handler, 'GET', '/');
      expect(res.statusCode, 200);
      expect(res.bodyText, contains('acme|test|acme'));
    });

    test(
      'NextResponse.redirect supports status, headers, cookies and NextURL',
      () async {
        final handler = _handler(
          manifest: RouteManifest(
            middleware: MiddlewareModule((req) async {
              if (req.nextUrl.pathname == '/old') {
                return NextResponse.redirect('/new?from=old');
              }
              if (req.nextUrl.pathname == '/login-required') {
                final res = NextResponse.redirect(
                  req.nextUrl.clone()..pathname = '/login',
                  status: 301,
                );
                res.headers.set('x-reason', 'auth');
                res.cookies.set('returnTo', req.nextUrl.pathname);
                return res;
              }
              return NextResponse.next();
            }),
            apis: [_api('/api/thing')],
          ),
        );
        final old = await _send(handler, 'GET', '/old');
        expect(old.statusCode, 307);
        expect(old.header('location'), '/new?from=old');

        final login = await _send(handler, 'GET', '/login-required');
        expect(login.statusCode, 301);
        expect(login.header('location'), 'http://localhost/login');
        expect(login.header('x-reason'), 'auth');
        expect(login.headerAll('set-cookie'), [
          'returnTo=/login-required; Path=/',
        ]);
      },
    );

    test(
      'NextResponse.rewrite routes internally while preserving browser URL',
      () async {
        final handler = _handler(
          manifest: RouteManifest(
            middleware: MiddlewareModule((req) async {
              if (req.nextUrl.pathname == '/old-api') {
                return NextResponse.rewrite(
                  req.nextUrl.clone()
                    ..pathname = '/api/items/42'
                    ..searchParams.set('view', 'full'),
                );
              }
              return NextResponse.next();
            }),
            apis: [
              _api(
                '/api/items/[id]',
                get: (req) async => ApiResponse.json({
                  'id': req.params['id'],
                  'view': req.query['view'],
                  'queryAll': req.queryAll('view'),
                  'path': req.path,
                  'originalUrl': req.uri.path,
                }),
              ),
            ],
          ),
        );
        final res = await _send(handler, 'GET', '/old-api?ignored=1');
        expect(res.statusCode, 200);
        expect(res.header('location'), isNull);
        expect(res.json()['id'], '42');
        expect(res.json()['view'], 'full');
        expect(res.json()['queryAll'], ['full']);
        expect(res.json()['path'], '/api/items/42');
        expect(res.json()['originalUrl'], '/old-api');
      },
    );

    test('NextResponse.rewrite accepts a relative string target', () async {
      final handler = _handler(
        manifest: RouteManifest(
          middleware: MiddlewareModule((req) async {
            if (req.nextUrl.pathname == '/alias') {
              return NextResponse.rewrite('/api/target?x=1');
            }
            return NextResponse.next();
          }),
          apis: [
            _api(
              '/api/target',
              get: (req) async => ApiResponse.json({'x': req.query['x']}),
            ),
          ],
        ),
      );
      final res = await _send(handler, 'GET', '/alias');
      expect(res.statusCode, 200);
      expect(res.json(), {'x': '1'});
    });

    test('NextResponse.json short-circuits with headers and cookies', () async {
      final handler = _handler(
        manifest: RouteManifest(
          middleware: MiddlewareModule((req) async {
            if (req.nextUrl.pathname == '/blocked') {
              final res = NextResponse.json(
                {'error': 'blocked'},
                status: 403,
                headers: {'x-code': 'E_BLOCKED'},
              );
              res.cookies.set('blocked', '1');
              return res;
            }
            return NextResponse.next();
          }),
          apis: [_api('/api/thing')],
        ),
      );
      final res = await _send(handler, 'GET', '/blocked');
      expect(res.statusCode, 403);
      expect(res.header('content-type'), contains('application/json'));
      expect(res.header('x-code'), 'E_BLOCKED');
      expect(res.headerAll('set-cookie'), ['blocked=1; Path=/']);
      expect(res.json(), {'error': 'blocked'});
    });

    test('custom NextResponse body and status', () async {
      final handler = _handler(
        manifest: RouteManifest(
          middleware: MiddlewareModule(
            (req) async => NextResponse(
              418,
              body: 'short and stout',
              headers: {'x-teapot': '1'},
            ),
          ),
          apis: [_api('/api/thing')],
        ),
      );
      final res = await _send(handler, 'GET', '/api/thing');
      expect(res.statusCode, 418);
      expect(res.bodyText, 'short and stout');
      expect(res.header('x-teapot'), '1');
    });

    test('matcher filters which paths run middleware', () async {
      var calls = 0;
      final handler = _handler(
        manifest: RouteManifest(
          middleware: MiddlewareModule(
            (req) async {
              calls++;
              final res = NextResponse.next();
              res.headers.set('x-mw', '${req.nextUrl.pathname}:$calls');
              return res;
            },
            matcher: [
              '/dashboard/:path*',
              const MiddlewareMatcher(
                '/api/:path*',
                has: [MiddlewareCondition.header('x-api-key')],
              ),
            ],
          ),
          apis: [_api('/api/items'), _api('/api/public'), _api('/other')],
          pages: [
            PageRouteDef(
              path: '/dashboard',
              page: PageModule(
                load: (ctx) async => div([Component.text('dash')]),
              ),
            ),
          ],
        ),
      );
      final other = await _send(handler, 'GET', '/other');
      expect(other.header('x-mw'), isNull);
      expect(calls, 0);

      final dash = await _send(handler, 'GET', '/dashboard');
      expect(dash.header('x-mw'), '/dashboard:1');

      final publicApi = await _send(handler, 'GET', '/api/public');
      expect(publicApi.header('x-mw'), isNull);
      expect(calls, 1);

      final keyed = await _send(
        handler,
        'GET',
        '/api/items',
        headers: {'x-api-key': 'k'},
      );
      expect(keyed.header('x-mw'), '/api/items:2');
    });

    test('single string matcher and config object are accepted', () async {
      Future<_Res> run(
        Object? matcher, {
        MiddlewareConfig? config,
        String path = '/a',
      }) {
        final handler = _handler(
          manifest: RouteManifest(
            middleware: MiddlewareModule(
              (req) async {
                final res = NextResponse.next();
                res.headers.set('x-matched', 'yes');
                return res;
              },
              matcher: matcher,
              config: config,
            ),
            apis: [_api('/a'), _api('/b')],
          ),
        );
        return _send(handler, 'GET', path);
      }

      expect((await run('/a', path: '/a')).header('x-matched'), 'yes');
      expect((await run('/a', path: '/b')).header('x-matched'), isNull);
      expect(
        (await run(
          null,
          config: const MiddlewareConfig(matcher: ['/b']),
          path: '/b',
        )).header('x-matched'),
        'yes',
      );
      expect(
        (await run(
          null,
          config: const MiddlewareConfig(matcher: ['/b']),
          path: '/a',
        )).header('x-matched'),
        isNull,
      );
    });

    test('legacy middleware API still works', () async {
      final handler = _handler(
        manifest: RouteManifest(
          middleware: MiddlewareModule((ctx) async {
            ctx.setHeader('x-legacy', 'on');
            if (ctx.path == '/redirect') {
              throw const Redirect('/elsewhere', status: 302);
            }
            if (ctx.path == '/stop') {
              return Response(200, body: 'stopped', headers: {'x-stop': '1'});
            }
            return null;
          }),
          apis: [_api('/api/thing')],
        ),
      );
      final ok = await _send(handler, 'GET', '/api/thing');
      expect(ok.statusCode, 200);
      expect(ok.header('x-legacy'), 'on');

      final redirect = await _send(handler, 'GET', '/redirect');
      expect(redirect.statusCode, 302);
      expect(redirect.header('location'), '/elsewhere');

      final stop = await _send(handler, 'GET', '/stop');
      expect(stop.statusCode, 200);
      expect(stop.bodyText, 'stopped');
      expect(stop.header('x-stop'), '1');
      expect(stop.header('x-legacy'), 'on');
    });

    test('POST body survives request header mutation in middleware', () async {
      final handler = _handler(
        manifest: RouteManifest(
          middleware: MiddlewareModule((req) async {
            req.headers.set('x-tag', 'mid');
            return NextResponse.next();
          }),
          apis: [
            _api(
              '/api/echo',
              post: (req) async => ApiResponse.json(await req.form()),
            ),
          ],
        ),
      );
      final res = await _send(
        handler,
        'POST',
        '/api/echo',
        headers: {'content-type': 'application/x-www-form-urlencoded'},
        body: 'a=1&b=two',
      );
      expect(res.json(), {'a': '1', 'b': 'two'});
    });

    test('middleware exceptions still map to error responses', () async {
      final handler = _handler(
        manifest: RouteManifest(
          middleware: MiddlewareModule(
            (req) async => throw const BadRequest('nope'),
          ),
          apis: [_api('/api/thing')],
        ),
      );
      final res = await _send(handler, 'GET', '/api/thing');
      expect(res.statusCode, 400);
    });

    test('nextUrl is available to middleware', () async {
      final handler = _handler(
        manifest: RouteManifest(
          middleware: MiddlewareModule((req) async {
            final res = NextResponse.next();
            res.headers.set('x-url', req.nextUrl.href);
            res.headers.set('x-method', req.method);
            res.headers.set('x-ip', req.ip ?? '');
            res.headers.set('x-host', req.host ?? '');
            return res;
          }),
          apis: [_api('/api/thing')],
        ),
      );
      final res = await _send(
        handler,
        'GET',
        '/api/thing?x=1',
        headers: {'x-forwarded-for': '1.2.3.4, 10.0.0.1'},
      );
      expect(res.header('x-url'), 'http://localhost/api/thing?x=1');
      expect(res.header('x-method'), 'GET');
      expect(res.header('x-ip'), '1.2.3.4');
      expect(res.header('x-host'), 'localhost');
    });
  });
}
