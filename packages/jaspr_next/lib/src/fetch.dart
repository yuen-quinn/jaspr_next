import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import 'cache.dart';
import 'context.dart';
import 'segment_config.dart';

/// Next.js-style cache mode for [fetch].
enum FetchCacheMode { auto, forceCache, noStore, onlyIfCached }

class FetchOptions {
  final String method;
  final Map<String, String> headers;
  final Object? body;
  final FetchCacheMode cache;

  /// Revalidation interval for cached responses.
  final Duration? revalidate;

  /// Cache tags used by [revalidateTag].
  final Set<String> tags;

  const FetchOptions({
    this.method = 'GET',
    this.headers = const {},
    this.body,
    this.cache = FetchCacheMode.auto,
    this.revalidate,
    this.tags = const {},
  });
}

class FetchResponse {
  final int statusCode;
  final Map<String, String> headers;
  final String body;

  const FetchResponse(this.statusCode, this.headers, this.body);

  bool get ok => statusCode >= 200 && statusCode < 300;

  dynamic json() => jsonDecode(body);

  String text() => body;
}

http.Client _fetchClient = http.Client();

/// Replaces the HTTP client used by [fetch] (tests or custom transports).
void configureFetchClient(http.Client client) => _fetchClient = client;

/// Fetches [input] with Next.js-style caching via the active [CacheStore].
///
/// `auto` caches only when `revalidate` or `tags` is provided. `forceCache`
/// caches until invalidated; `noStore` bypasses the cache; `onlyIfCached` is
/// currently treated as `noStore` because the cache backend has no peek API.
Future<FetchResponse> fetch(
  String input, {
  FetchOptions options = const FetchOptions(),
}) async {
  final context = RequestContext.current;
  final base = context == null
      ? null
      : Uri.tryParse(context.request.requestedUri.toString());
  final uri = base == null ? Uri.parse(input) : base.resolve(input);
  final method = options.method.toUpperCase();
  final cacheable = method == 'GET' || method == 'HEAD';
  final segmentMode = switch (context?.segmentFetchCache) {
    RouteFetchCache.forceCache => FetchCacheMode.forceCache,
    RouteFetchCache.noStore => FetchCacheMode.noStore,
    RouteFetchCache.onlyIfCached => FetchCacheMode.onlyIfCached,
    _ => FetchCacheMode.auto,
  };
  final mode = options.cache == FetchCacheMode.auto
      ? segmentMode
      : options.cache;
  Future<FetchResponse> run() => _send(uri, method, options);

  if (!cacheable ||
      mode == FetchCacheMode.noStore ||
      mode == FetchCacheMode.onlyIfCached) {
    return run();
  }
  final shouldCache =
      mode == FetchCacheMode.forceCache ||
      options.revalidate != null ||
      options.tags.isNotEmpty;
  if (!shouldCache) return run();

  final key = 'fetch:$method:$uri';
  final ttl = mode == FetchCacheMode.forceCache ? null : options.revalidate;
  return cached<FetchResponse>(key, run, tags: options.tags, ttl: ttl);
}

Future<FetchResponse> _send(
  Uri uri,
  String method,
  FetchOptions options,
) async {
  final request = http.Request(method, uri);
  request.headers.addAll(options.headers);
  if (options.body != null) {
    if (options.body is String) {
      request.body = options.body as String;
    } else if (options.body is List<int>) {
      request.bodyBytes = options.body as List<int>;
    } else {
      request.body = jsonEncode(options.body);
      request.headers.putIfAbsent('content-type', () => 'application/json');
    }
  }
  final response = await _fetchClient.send(request);
  final body = await response.stream.bytesToString();
  return FetchResponse(response.statusCode, {
    for (final entry in response.headers.entries)
      entry.key.toLowerCase(): entry.value,
  }, body);
}

/// Caches [compute] under `keys` with optional tags and revalidation
/// (Next.js `unstable_cache`).
Future<T> unstableCache<T>(
  Future<T> Function() compute,
  List<String> keys, {
  Set<String> tags = const {},
  Duration? revalidate,
}) => cached<T>(
  'unstable:${jsonEncode(keys)}',
  compute,
  tags: tags,
  ttl: revalidate,
);
