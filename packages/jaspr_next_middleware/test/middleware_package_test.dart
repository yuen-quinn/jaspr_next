import 'package:jaspr_next_middleware/jaspr_next_middleware.dart';
import 'package:shelf/shelf.dart';
import 'package:test/test.dart';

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
      url.hash = 'section';
      expect(
        url.href,
        'http://localhost:8080/login?tag=a&tag=b&next=%2Fblog#section',
      );

      final copy = url.clone()..pathname = '/other';
      expect(url.pathname, '/login');
      expect(copy.pathname, '/other');
      expect(copy.searchParams.get('next'), '/blog');
    });

    test('relative URLs resolve against base', () {
      final url = NextURL.parse('/a?x=1', base: 'https://example.com/root');
      expect(url.href, 'https://example.com/a?x=1');
      url.searchParams.delete('x');
      expect(url.href, 'https://example.com/a');
    });
  });

  group('headers and cookies', () {
    test('NextHeaders is case-insensitive and implements Map', () {
      final headers = NextHeaders({'X-Test': 'one'});
      expect(headers.get('x-test'), 'one');
      expect(headers['X-TEST'], 'one');
      headers.set('x-test', 'two');
      headers.append('X-Test', 'three');
      expect(headers['x-test'], 'two, three');
      expect(headers.has('x-test'), isTrue);
      expect(headers.delete('X-TEST'), isTrue);
      expect(headers.has('x-test'), isFalse);
    });

    test('RequestCookies and ResponseCookies', () {
      final requestCookies = RequestCookies.fromHeader('a=1; b=two');
      expect(requestCookies['a'], '1');
      expect(requestCookies.get('b')?.value, 'two');
      requestCookies.set('c', '3');
      requestCookies.delete('a');
      expect(requestCookies.toHeader(), 'b=two; c=3');

      final responseCookies = ResponseCookies();
      responseCookies.set(
        'session',
        'abc',
        httpOnly: true,
        sameSite: 'Lax',
        maxAge: 60,
      );
      responseCookies.delete('old');
      expect(responseCookies.toSetCookieHeaders(), [
        'session=abc; Path=/; Max-Age=60; HttpOnly; SameSite=Lax',
        'old=; Path=/; Max-Age=0; Expires=Thu, 01 Jan 1970 00:00:00 GMT',
      ]);
      expect(responseCookies.get('session')?.value, 'abc');
      expect(responseCookies.has('old'), isFalse);
    });
  });

  group('matcher', () {
    test('compiles path-to-regexp patterns and regex groups', () {
      bool m(String pattern, String path) =>
          compileMiddlewarePathPattern(pattern).hasMatch(path);
      expect(m('/about/:path*', '/about'), isTrue);
      expect(m('/about/:path*', '/about/a/b'), isTrue);
      expect(m('/api/:path+', '/api/a'), isTrue);
      expect(m('/api/:path+', '/api'), isFalse);
      expect(m('/users/:id(\\d+)', '/users/42'), isTrue);
      expect(m('/users/:id(\\d+)', '/users/x'), isFalse);
      expect(m('/((?!api|_nj).*)', '/blog'), isTrue);
      expect(m('/((?!api|_nj).*)', '/api/posts'), isFalse);
    });

    test('evaluates has and missing conditions', () {
      final request = NextRequest(
        Request(
          'GET',
          Uri.parse('http://example.com/api/items?role=admin'),
          headers: {'x-api-key': 'key42', 'cookie': 'session=ok'},
        ),
        path: '/api/items',
      );
      final set = MiddlewareMatcherSet.compile([
        const MiddlewareMatcher(
          '/api/:path*',
          has: [
            MiddlewareCondition.header('x-api-key', value: r'^key\d+$'),
            MiddlewareCondition.cookie('session', value: r'^ok$'),
            MiddlewareCondition.query('role'),
            MiddlewareCondition.host('example\\.com'),
          ],
          missing: [MiddlewareCondition.query('debug')],
        ),
      ]);
      expect(set.matches(request), isTrue);

      final debug = NextRequest(
        Request(
          'GET',
          Uri.parse('http://example.com/api/items?role=admin&debug=1'),
        ),
        path: '/api/items',
      );
      expect(set.matches(debug), isFalse);
    });
  });

  group('NextRequest and NextResponse', () {
    test(
      'NextRequest exposes headers, cookies, nextUrl and response writers',
      () {
        final request = NextRequest(
          Request(
            'POST',
            Uri.parse('http://localhost/path?a=1'),
            headers: {'cookie': 'sid=1', 'x-token': 't'},
          ),
          path: '/path',
        );
        expect(request.method, 'POST');
        expect(request.header('X-Token'), 't');
        expect(request.cookies.get('sid')?.value, '1');
        expect(request.nextUrl.pathname, '/path');
        expect(request.queryAll('a'), ['1']);
        request.setHeader('x-out', '1');
        request.setCookie('c', 'v', httpOnly: true);
        expect(request.responseHeaders['x-out'], '1');
        expect(request.setCookies, ['c=v; Path=/; HttpOnly']);
      },
    );

    test('NextResponse factories and custom responses', () {
      final next = NextResponse.next();
      expect(next.type, NextResponseType.next);
      expect(next.statusCode, 200);

      final rewrite = NextResponse.rewrite('/dest?x=1');
      expect(rewrite.type, NextResponseType.rewrite);
      expect(rewrite.rewriteTarget, Uri.parse('/dest?x=1'));

      final redirect = NextResponse.redirect('/login', status: 302);
      expect(redirect.type, NextResponseType.redirect);
      expect(redirect.redirectStatus, 302);
      expect(redirect.redirectLocation, '/login');

      final json = NextResponse.json({'ok': true}, status: 201);
      expect(json.statusCode, 201);
      expect(json.headers.get('content-type'), contains('application/json'));

      final custom = NextResponse(418, body: 'tea');
      expect(custom.statusCode, 418);
      expect(custom.headers, isNotNull);
    });
  });
}
