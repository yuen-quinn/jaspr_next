import 'dart:math';

import 'package:jaspr_next/server.dart';
import 'package:jaspr_next/src/pattern.dart';
import 'package:test/test.dart';

Future<Response> _get(Handler handler, String path) async =>
    await handler(Request('GET', Uri.parse('http://localhost$path')));

int _sign(int value) => value == 0 ? 0 : (value < 0 ? -1 : 1);

void main() {
  setUp(() {
    resetCacheStore();
    clearPrerenderInvalidations();
  });

  group('PathPattern properties', () {
    test('build/match round-trip, matches agrees with match', () {
      final rnd = Random(12345);
      const staticValues = ['a', 'b', 'c'];
      const dynamicValues = ['v1', 'v 2', 'x', '7'];
      for (var i = 0; i < 300; i++) {
        final segments = <String>[];
        final params = <String, String>{};
        final count = 1 + rnd.nextInt(3);
        for (var j = 0; j < count; j++) {
          if (rnd.nextInt(3) == 0) {
            final name = 'p$j';
            segments.add('[$name]');
            params[name] = dynamicValues[rnd.nextInt(dynamicValues.length)];
          } else {
            segments.add(staticValues[rnd.nextInt(staticValues.length)]);
          }
        }
        var catchAll = false;
        final roll = rnd.nextInt(10);
        if (roll < 2) {
          catchAll = true;
          segments.add('[...rest]');
          final options = ['p/q', 'r', 's/t/u'];
          params['rest'] = options[rnd.nextInt(options.length)];
        } else if (roll == 2) {
          catchAll = true;
          segments.add(':rest*');
          final options = ['', 'p/q', 'r'];
          params['rest'] = options[rnd.nextInt(options.length)];
        }
        final pattern = PathPattern('/${segments.join('/')}');
        final built = pattern.build(params);
        final pathSegments = PathPattern.splitPath(built);
        final matched = pattern.match(pathSegments);
        expect(
          matched,
          params,
          reason: 'pattern=${pattern.source} built=$built',
        );
        expect(pattern.matches(pathSegments), isTrue);
        if (!catchAll) {
          expect(pattern.isStatic, params.isEmpty);
        }
        final arbitrary = [
          for (var k = 0; k < count + (catchAll ? rnd.nextInt(3) : 0); k++)
            ['a', 'b', 'c', 'z', 'v1'][rnd.nextInt(5)],
        ];
        expect(pattern.matches(arbitrary), pattern.match(arbitrary) != null);
        final otherSegments = [...segments.reversed];
        if (catchAll) {
          final ca = otherSegments.removeAt(0);
          otherSegments.add(ca);
        }
        final other = PathPattern('/${otherSegments.join('/')}');
        final cmp = _sign(PathPattern.compareSpecificity(pattern, other));
        expect(_sign(PathPattern.compareSpecificity(other, pattern)), -cmp);
      }
    });
  });

  group('MemoryCacheStore properties', () {
    test('LRU eviction and hits match a reference model', () async {
      final rnd = Random(777);
      final store = MemoryCacheStore(maxEntries: 5);
      final model = <String, int>{};
      var calls = 0;
      for (var i = 0; i < 500; i++) {
        final key = 'k${rnd.nextInt(8)}';
        final wasPresent = model.containsKey(key);
        final value = await store.getOrCompute(key, () async {
          calls++;
          return calls;
        });
        if (wasPresent) {
          expect(value, model[key]);
          model.remove(key);
        } else {
          expect(value, calls);
        }
        model[key] = value;
        while (model.length > 5) {
          model.remove(model.keys.first);
        }
        expect(store.size, model.length, reason: 'after op $i key=$key');
      }
    });

    test(
      'invalidatePath removes exactly path, descendants and query variants',
      () async {
        final rnd = Random(4242);
        final keys = [
          'page:/a',
          'page:/a/',
          'page:/a/b',
          'page:/a?x=1',
          'page:/ab',
          'page:/a/b/c',
          'page:/',
        ];
        final paths = ['/a', 'a', '/a/', '/a/b', '/', ''];
        for (var i = 0; i < 40; i++) {
          final store = MemoryCacheStore();
          var sequence = 0;
          final initial = <String, int>{};
          for (final key in keys) {
            initial[key] = await store.getOrCompute(
              key,
              () async => ++sequence,
            );
          }
          final path = paths[rnd.nextInt(paths.length)];
          final normalized = _normalize(path);
          final base = 'page:$normalized';
          final expectedRemoved = keys
              .where(
                (key) =>
                    key == base ||
                    key.startsWith('$base/') ||
                    key.startsWith('$base?'),
              )
              .toList();
          expect(store.invalidatePath(path), expectedRemoved.length);
          final removed = expectedRemoved.toSet();
          for (final key in keys) {
            final before = sequence;
            final value = await store.getOrCompute(key, () async => ++sequence);
            if (removed.contains(key)) {
              expect(value, isNot(initial[key]));
              expect(value, greaterThan(before));
            } else {
              expect(value, initial[key]);
            }
          }
        }
      },
    );
  });

  group('header merge precedence properties', () {
    Map<String, String> randomMap(
      Random rnd,
      String prefix,
      List<String> keys,
    ) => {
      for (final key in keys)
        if (rnd.nextBool()) key: '$prefix-${rnd.nextInt(3)}',
    };

    test(
      'API responses merge response < context < config for random keys',
      () async {
        final rnd = Random(2026);
        const rawKeys = ['x-a', 'X-B', 'x-C', 'X-d'];
        for (var i = 0; i < 35; i++) {
          final responseHeaders = randomMap(rnd, 'resp', rawKeys);
          final ctxHeaders = randomMap(rnd, 'ctx', rawKeys);
          final configHeaders = randomMap(rnd, 'cfg', rawKeys);
          final lower = <String, String>{};
          final ctxNorm = <String, String>{};
          final cfgNorm = <String, String>{};
          responseHeaders.forEach((k, v) => lower[k.toLowerCase()] = v);
          ctxHeaders.forEach((k, v) => ctxNorm[k.toLowerCase()] = v);
          configHeaders.forEach((k, v) => cfgNorm[k.toLowerCase()] = v);
          final expected = <String, String>{...lower, ...ctxNorm, ...cfgNorm};

          final handler = createJasprNextHandler(
            config: JasprNextConfig(
              webDir: '/nonexistent-next-jaspr-web',
              prerenderDir: '/nonexistent-next-jaspr-prerender',
              headers: [HeaderRule(source: '/:path*', headers: configHeaders)],
            ),
            manifest: RouteManifest(
              middleware: MiddlewareModule((ctx) async {
                ctxHeaders.forEach(ctx.setHeader);
                return null;
              }),
              apis: [
                ApiRouteDef(
                  path: '/api/thing',
                  module: ApiRouteModule(
                    get: (req) async =>
                        Response(200, body: 'ok', headers: responseHeaders),
                  ),
                ),
              ],
            ),
          );
          final response = await _get(handler, '/api/thing');
          expect(response.statusCode, 200);
          expect(await response.readAsString(), 'ok');
          for (final entry in expected.entries) {
            expect(
              response.headers[entry.key],
              entry.value,
              reason: 'sample $i key ${entry.key}',
            );
          }
        }
      },
    );

    test(
      'page scope overrides middleware headers; cookies concatenate context then scope',
      () async {
        final rnd = Random(9090);
        const rawKeys = ['x-a', 'X-B', 'x-C'];
        for (var i = 0; i < 15; i++) {
          final ctxHeaders = randomMap(rnd, 'ctx', rawKeys);
          final scopeHeaders = randomMap(rnd, 'scope', rawKeys);
          final configHeaders = randomMap(rnd, 'cfg', rawKeys);
          final ctxNorm = {
            for (final e in ctxHeaders.entries) e.key.toLowerCase(): e.value,
          };
          final scopeNorm = {
            for (final e in scopeHeaders.entries) e.key.toLowerCase(): e.value,
          };
          final cfgNorm = {
            for (final e in configHeaders.entries) e.key.toLowerCase(): e.value,
          };
          final expected = <String, String>{
            ...ctxNorm,
            ...scopeNorm,
            ...cfgNorm,
          };

          final handler = createJasprNextHandler(
            config: JasprNextConfig(
              webDir: '/nonexistent-next-jaspr-web',
              prerenderDir: '/nonexistent-next-jaspr-prerender',
              headers: [HeaderRule(source: '/:path*', headers: configHeaders)],
            ),
            manifest: RouteManifest(
              middleware: MiddlewareModule((ctx) async {
                ctxHeaders.forEach(ctx.setHeader);
                ctx.setCookie('mw', '$i');
                return null;
              }),
              pages: [
                PageRouteDef(
                  path: '/',
                  page: PageModule(
                    load: (ctx) async {
                      scopeHeaders.forEach(ctx.setHeader);
                      ctx.setCookie('page', '$i');
                      return div([Component.text('page-$i')]);
                    },
                  ),
                ),
              ],
            ),
          );
          final response = await _get(handler, '/');
          expect(response.statusCode, 200);
          expect(await response.readAsString(), contains('page-$i'));
          for (final entry in expected.entries) {
            expect(
              response.headers[entry.key],
              entry.value,
              reason: 'sample $i key ${entry.key}',
            );
          }
          final cookies = response.headersAll['set-cookie'] ?? const [];
          expect(cookies, containsAll(['mw=$i; Path=/', 'page=$i; Path=/']));
          expect(
            cookies.indexOf('mw=$i; Path=/'),
            lessThan(cookies.indexOf('page=$i; Path=/')),
          );
        }
      },
    );
  });

  group('prerender invalidation properties', () {
    test('path invalidation matches path-boundary semantics', () {
      final rnd = Random(31337);
      final now = DateTime.now().toUtc();
      final before = now.subtract(const Duration(seconds: 1));
      final after = now.add(const Duration(seconds: 1));
      final keys = ['/', '/a', '/a/b', '/a/a', '/ab', '/a/'];
      for (var i = 0; i < 40; i++) {
        clearPrerenderInvalidations();
        final target = keys[rnd.nextInt(keys.length)];
        markPrerenderPathInvalidated(target);
        final norm = _normalize(target);
        for (final key in keys) {
          final normalizedKey = _normalize(key);
          final expected =
              norm == '/' ||
              normalizedKey == norm ||
              normalizedKey.startsWith('$norm/');
          expect(
            isPrerenderInvalidated(key, before),
            expected,
            reason: 'target=$target key=$key',
          );
          expect(isPrerenderInvalidated(key, after), isFalse);
        }
        expect(isPrerenderInvalidated('/zzz', before), norm == '/');
        clearPrerenderInvalidations();
        for (final key in keys) {
          expect(isPrerenderInvalidated(key, before), isFalse);
        }
      }
    });
  });
}

String _normalize(String path) {
  if (path.isEmpty) return '/';
  final normalized = path.startsWith('/') ? path : '/$path';
  var end = normalized.length;
  while (end > 1 && normalized[end - 1] == '/') {
    end--;
  }
  return normalized.substring(0, end);
}
