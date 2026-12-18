import 'dart:io';

import 'package:jaspr_next/server.dart';

const _noWeb = '/nonexistent-next-jaspr-web';
const _noPrerender = '/nonexistent-next-jaspr-prerender';

Future<double> _bench(
  String name,
  int iterations,
  Future<void> Function(int index) run,
) async {
  for (var i = 0; i < 5000; i++) {
    await run(i);
  }
  final sw = Stopwatch()..start();
  for (var i = 0; i < iterations; i++) {
    await run(i);
  }
  sw.stop();
  final ops = iterations / sw.elapsedMicroseconds * 1e6;
  stdout.writeln(
    '$name: ${ops.toStringAsFixed(0)} ops/s (${sw.elapsedMilliseconds} ms / $iterations)',
  );
  return ops;
}

Future<void> main() async {
  final apiHandler = createJasprNextHandler(
    config: const JasprNextConfig(
      webDir: _noWeb,
      prerenderDir: _noPrerender,
      enableClientRuntime: false,
    ),
    manifest: RouteManifest(
      apis: [
        ApiRouteDef(
          path: '/api/ping',
          module: ApiRouteModule(
            get: (req) async => ApiResponse.json({'ok': true}),
          ),
        ),
      ],
    ),
  );
  await _bench('api-route', 20000, (index) async {
    await apiHandler(Request('GET', Uri.parse('http://localhost/api/ping')));
  });

  final cachedHandler = createJasprNextHandler(
    config: const JasprNextConfig(
      webDir: _noWeb,
      prerenderDir: _noPrerender,
      enableClientRuntime: false,
    ),
    manifest: RouteManifest(
      pages: [
        PageRouteDef(
          path: '/cached',
          page: PageModule(
            cache: const RouteCache(tags: {'bench'}),
            load: (ctx) async => div([Component.text('cached-page')]),
          ),
        ),
      ],
    ),
  );
  await _bench('cached-page', 10000, (index) async {
    await cachedHandler(Request('GET', Uri.parse('http://localhost/cached')));
  });

  final ssrHandler = createJasprNextHandler(
    config: const JasprNextConfig(
      webDir: _noWeb,
      prerenderDir: _noPrerender,
      enableClientRuntime: false,
    ),
    manifest: RouteManifest(
      pages: [
        PageRouteDef(
          path: '/ssr',
          page: PageModule(
            load: (ctx) async => div([Component.text('ssr-page')]),
          ),
        ),
      ],
    ),
  );
  await _bench('ssr-page', 2000, (index) async {
    await ssrHandler(Request('GET', Uri.parse('http://localhost/ssr')));
  });
}
