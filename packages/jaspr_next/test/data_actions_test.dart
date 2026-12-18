import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:jaspr_next/server.dart';
import 'package:test/test.dart';

JasprNextConfig _config({
  ServerActionsConfig serverActions = const ServerActionsConfig(),
}) => JasprNextConfig(
  webDir: '/nonexistent-next-jaspr-web',
  prerenderDir: '/nonexistent-next-jaspr-prerender',
  serverActions: serverActions,
);

Future<String> _body(Handler handler, Request request) async =>
    (await handler(request)).readAsString();

void main() {
  setUp(() {
    resetCacheStore();
    configureFetchClient(http.Client());
  });

  test('cookies(), headers() and after() use the ambient request', () async {
    var afterRan = false;
    final handler = createJasprNextHandler(
      config: _config(),
      manifest: RouteManifest(
        pages: [
          PageRouteDef(
            path: '/',
            page: PageModule(
              load: (ctx) async {
                final cookie = cookies().get('session')?.value;
                final header = headers().get('x-test');
                after(() {
                  afterRan = true;
                });
                return div([Component.text('$cookie|$header')]);
              },
            ),
          ),
        ],
      ),
    );
    final body = await _body(
      handler,
      Request(
        'GET',
        Uri.parse('http://localhost/'),
        headers: {'cookie': 'session=abc', 'x-test': 'yes'},
      ),
    );
    expect(body, contains('abc|yes'));
    await Future<void>.delayed(const Duration(milliseconds: 10));
    expect(afterRan, isTrue);
  });

  test('fetch caches by revalidate/tags and invalidates by tag', () async {
    var calls = 0;
    configureFetchClient(
      MockClient((request) async {
        calls++;
        return http.Response(
          jsonEncode({'calls': calls}),
          200,
          headers: {'content-type': 'application/json'},
        );
      }),
    );
    final options = FetchOptions(
      revalidate: const Duration(minutes: 1),
      tags: const {'remote'},
    );
    final first = await fetch('https://example.test/data', options: options);
    final second = await fetch('https://example.test/data', options: options);
    expect(first.body, second.body);
    expect(calls, 1);
    revalidateTag('remote');
    final third = await fetch('https://example.test/data', options: options);
    expect(third.body, isNot(first.body));
    expect(calls, 2);
  });

  test('unstableCache caches by keys and supports tags', () async {
    var calls = 0;
    Future<int> load() async => ++calls;
    expect(await unstableCache(load, ['a'], tags: const {'k'}), 1);
    expect(await unstableCache(load, ['a'], tags: const {'k'}), 1);
    expect(calls, 1);
    revalidateTag('k');
    expect(await unstableCache(load, ['a'], tags: const {'k'}), 2);
  });

  test('route revalidate caches pages unless force-dynamic', () async {
    var calls = 0;
    Future<Response> page(
      String id, {
      RouteDynamic dynamic = RouteDynamic.auto,
    }) async {
      final handler = createJasprNextHandler(
        config: _config(),
        manifest: RouteManifest(
          pages: [
            PageRouteDef(
              path: '/',
              page: PageModule(
                revalidate: const Duration(minutes: 1),
                dynamic: dynamic,
                load: (ctx) async => div([Component.text('${++calls}')]),
              ),
            ),
          ],
        ),
      );
      return handler(Request('GET', Uri.parse('http://localhost/')));
    }

    final first = await (await page('cached')).readAsString();
    final second = await (await page('cached')).readAsString();
    expect(second, first);
    expect(calls, 1);

    final dynamicFirst = await (await page(
      'dynamic',
      dynamic: RouteDynamic.forceDynamic,
    )).readAsString();
    final dynamicSecond = await (await page(
      'dynamic',
      dynamic: RouteDynamic.forceDynamic,
    )).readAsString();
    expect(dynamicSecond, isNot(dynamicFirst));
  });

  test('server action body limit, origin policy and error digest', () async {
    final limitedHandler = createJasprNextHandler(
      config: _config(
        serverActions: const ServerActionsConfig(bodySizeLimit: 8),
      ),
      manifest: RouteManifest(
        actions: [
          ServerAction('echo', (ctx, args) async => args.string('value')),
        ],
      ),
    );
    final tooLarge = await limitedHandler(
      Request(
        'POST',
        Uri.parse('http://localhost/_nj/action/echo'),
        headers: {'content-type': 'application/json', 'x-nj-action': '1'},
        body: '{"value":"too-long"}',
      ),
    );
    expect(tooLarge.statusCode, 413);

    final handler = createJasprNextHandler(
      config: _config(
        serverActions: const ServerActionsConfig(
          allowedOrigins: {'https://allowed.test'},
        ),
      ),
      manifest: RouteManifest(
        actions: [
          ServerAction('echo', (ctx, args) async => args.string('value')),
        ],
      ),
    );
    final rejected = await handler(
      Request(
        'POST',
        Uri.parse('http://localhost/_nj/action/echo'),
        headers: {
          'content-type': 'application/json',
          'x-nj-action': '1',
          'origin': 'https://evil.test',
        },
        body: '{}',
      ),
    );
    expect(rejected.statusCode, 403);

    final allowed = await handler(
      Request(
        'POST',
        Uri.parse('http://localhost/_nj/action/echo'),
        headers: {
          'content-type': 'application/json',
          'x-nj-action': '1',
          'origin': 'https://allowed.test',
        },
        body: '{"value":"ok"}',
      ),
    );
    expect(allowed.statusCode, 200);
    expect(jsonDecode(await allowed.readAsString()), {
      'ok': true,
      'result': 'ok',
    });

    final broken = createJasprNextHandler(
      config: _config(),
      manifest: RouteManifest(
        actions: [
          ServerAction('boom', (ctx, args) async => throw StateError('boom')),
        ],
      ),
    );
    final error = await broken(
      Request(
        'POST',
        Uri.parse('http://localhost/_nj/action/boom'),
        headers: {'content-type': 'application/json', 'x-nj-action': '1'},
        body: '{}',
      ),
    );
    expect(error.statusCode, 500);
    final payload = jsonDecode(await error.readAsString()) as Map;
    expect(payload['ok'], isFalse);
    expect(payload['digest'], isA<String>());
  });
}
