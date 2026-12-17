import 'dart:convert';

import 'package:jaspr_next/server.dart';
import 'package:test/test.dart';

void main() {
  test('errorMapper maps API and action errors to HTTP responses', () async {
    final handler = createJasprNextHandler(
      config: JasprNextConfig(
        webDir: '/nonexistent-next-jaspr-web',
        prerenderDir: '/nonexistent-next-jaspr-prerender',
        errorMapper: (error) =>
            error is StateError ? const HttpException(409, 'conflict') : null,
      ),
      manifest: RouteManifest(
        apis: [
          ApiRouteDef(
            path: '/api/fail',
            module: ApiRouteModule(
              get: (req) async => throw StateError('boom'),
            ),
          ),
        ],
        actions: [
          ServerAction('boom', (ctx, args) async => throw StateError('boom')),
        ],
      ),
    );

    final api = await handler(
      Request('GET', Uri.parse('http://localhost/api/fail')),
    );
    expect(api.statusCode, 409);
    expect(jsonDecode(await api.readAsString()), {'error': 'conflict'});

    final action = await handler(
      Request(
        'POST',
        Uri.parse('http://localhost/_nj/action/boom'),
        headers: {'content-type': 'application/json', 'x-nj-action': '1'},
        body: '{}',
      ),
    );
    expect(action.statusCode, 409);
    expect(jsonDecode(await action.readAsString()), {
      'ok': false,
      'error': 'conflict',
    });
  });

  test('unmapped errors still return 500', () async {
    final handler = createJasprNextHandler(
      config: const JasprNextConfig(
        webDir: '/nonexistent-next-jaspr-web',
        prerenderDir: '/nonexistent-next-jaspr-prerender',
      ),
      manifest: RouteManifest(
        apis: [
          ApiRouteDef(
            path: '/api/fail',
            module: ApiRouteModule(
              get: (req) async => throw StateError('boom'),
            ),
          ),
        ],
      ),
    );
    final response = await handler(
      Request('GET', Uri.parse('http://localhost/api/fail')),
    );
    expect(response.statusCode, 500);
  });
}
