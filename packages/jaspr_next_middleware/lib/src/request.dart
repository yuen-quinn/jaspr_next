/// Next.js-style request object passed to middleware.
library;

import 'dart:async';

import 'package:shelf/shelf.dart';

import 'headers.dart';
import 'next_url.dart';

/// Resolves request-scoped services for [NextRequest.get].
typedef NextRequestServiceResolver = Map<Type, Object?> Function(NextRequest ctx);

/// The request passed to Next.js-style middleware.
///
/// It carries the request URL (`nextUrl`), mutable headers/cookies and a
/// request-scoped service container, and is the base class of jaspr_next's
/// `RequestContext` / `ApiRequest` so middleware can share state with pages,
/// API routes and actions.
class NextRequest {
  NextRequest(
    Request request, {
    required String path,
    NextRequestServiceResolver? services,
    this.debug = false,
    Uri? url,
  }) : _request = request,
       _path = path,
       _servicesFactory = services,
       _headers = NextHeaders(request.headers),
       _query = Map<String, String>.of(request.url.queryParameters),
       _queryAll = {
         for (final entry in request.url.queryParametersAll.entries)
           entry.key: [...entry.value],
       },
       _cookies = RequestCookies.fromHeader(request.headers['cookie']),
       _nextUrl = NextURL.fromUri(url ?? request.requestedUri) {
    _cookies.onChanged = () {
      final header = _cookies.toHeader();
      if (header == null) {
        _headers.delete('cookie');
      } else {
        _headers.set('cookie', header);
      }
    };
  }

  Request _request;
  String _path;
  final bool debug;
  final NextRequestServiceResolver? _servicesFactory;
  final NextHeaders _headers;
  final RequestCookies _cookies;
  final Map<String, String> _query;
  final Map<String, List<String>> _queryAll;
  final Map<String, Object?> locals = {};
  final Map<String, Future<Object?>> _memo = {};
  Map<Type, Object?>? _services;

  /// Route parameters (populated by the framework after route matching).
  Map<String, String> params = {};

  /// Locale resolved by the framework when internationalization is configured.
  String? locale;

  /// Headers to merge into the final response (`ctx.setHeader`).
  final Map<String, String> responseHeaders = {};

  /// `Set-Cookie` headers to merge into the final response (`ctx.setCookie`).
  final List<String> setCookies = [];

  NextURL _nextUrl;

  /// The URL being routed, as a mutable [NextURL] (`pathname`, `searchParams`,
  /// `clone()`, ...).
  NextURL get nextUrl => _nextUrl;

  set nextUrl(NextURL value) => _nextUrl = value;

  Request get request => _request;

  /// Replaces the underlying shelf request (used when middleware mutates
  /// request headers/cookies).
  set request(Request value) => _request = value;

  String get path => _path;

  /// Updates the routing path (used by rewrites).
  set path(String value) => _path = value;

  /// Case-insensitive, mutable request headers. Mutations made by middleware
  /// are visible to downstream pages, API routes and actions.
  NextHeaders get headers => _headers;

  /// Request cookies. Supports both `cookies['name']` and the Next.js-style
  /// `cookies.get('name')` / `set` / `delete` API.
  RequestCookies get cookies => _cookies;

  /// Query parameters of the incoming request.
  Map<String, String> get query => _query;

  String get method => request.method.toUpperCase();
  Uri get uri => request.requestedUri;
  String? get requestId => locals['requestId'] as String?;
  String? header(String name) => headers.get(name);
  List<String> queryAll(String name) => _queryAll[name] ?? const [];

  /// Full request URL string.
  String get url => request.requestedUri.toString();

  /// Best-effort client IP from proxy headers (`x-forwarded-for`, `x-real-ip`).
  String? get ip {
    final forwarded = headers.get('x-forwarded-for');
    if (forwarded != null && forwarded.trim().isNotEmpty) {
      return forwarded.split(',').first.trim();
    }
    return headers.get('x-real-ip');
  }

  /// The `Host` header value (falling back to the request URL authority).
  String? get host => headers.get('host') ?? request.requestedUri.authority;

  /// Replaces the query parameters (used by middleware rewrites).
  void replaceQuery(Uri uri) {
    _query
      ..clear()
      ..addAll(uri.queryParameters);
    _queryAll
      ..clear()
      ..addAll({
        for (final entry in uri.queryParametersAll.entries) entry.key: [...entry.value],
      });
  }

  /// Sets a response header on the eventual response.
  void setHeader(String name, String value) => responseHeaders[name] = value;

  /// Adds a `Set-Cookie` header to the eventual response.
  void setCookie(
    String name,
    String value, {
    String path = '/',
    bool httpOnly = false,
    bool secure = false,
    String? sameSite,
    int? maxAge,
  }) => setCookies.add(
    _buildSetCookie(
      name,
      value,
      path: path,
      httpOnly: httpOnly,
      secure: secure,
      sameSite: sameSite,
      maxAge: maxAge,
    ),
  );

  /// Clears a response cookie.
  void clearCookie(String name) => setCookie(name, '', maxAge: 0);

  /// Resolves a request-scoped service supplied by the host framework.
  T get<T>() {
    _services ??= _servicesFactory?.call(this) ?? const {};
    final service = _services![T];
    if (service == null) {
      throw StateError('Service $T is not registered.');
    }
    return service as T;
  }

  /// Request-scoped memoization: [compute] runs at most once per request per [key].
  Future<T> memo<T>(String key, Future<T> Function() compute) async {
    final existing = _memo[key];
    if (existing != null) return (await existing) as T;
    final future = compute();
    _memo[key] = future;
    try {
      return await future;
    } catch (_) {
      _memo.remove(key);
      rethrow;
    }
  }
}

String _buildSetCookie(
  String name,
  String value, {
  required String path,
  required bool httpOnly,
  required bool secure,
  String? sameSite,
  int? maxAge,
}) =>
    '$name=$value; Path=$path'
    '${maxAge == null ? '' : '; Max-Age=$maxAge'}'
    '${httpOnly ? '; HttpOnly' : ''}'
    '${secure ? '; Secure' : ''}'
    '${sameSite == null ? '' : '; SameSite=$sameSite'}';
