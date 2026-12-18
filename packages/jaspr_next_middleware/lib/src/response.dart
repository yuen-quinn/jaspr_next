/// Next.js-style middleware response.
library;

import 'dart:convert';

import 'package:shelf/shelf.dart';

import 'headers.dart';
import 'next_url.dart';

/// Request-header overrides passed to [NextResponse.next] or
/// [NextResponse.rewrite].
class NextRequestInit {
  final Map<String, String>? headers;

  const NextRequestInit({this.headers});
}

/// The kind of action a [NextResponse] asks the framework to perform.
enum NextResponseType { next, rewrite, redirect, response }

/// A Next.js-style middleware response.
///
/// Use the factories [NextResponse.next], [NextResponse.redirect],
/// [NextResponse.rewrite] and [NextResponse.json], or construct a custom
/// response with `NextResponse(status, body: ...)`.
///
/// It extends shelf's [Response], so `headers`, `cookies` and the body all
/// work as expected:
///
/// ```dart
/// final response = NextResponse.next();
/// response.headers.set('x-from-middleware', '1');
/// response.cookies.set('seen', '1', httpOnly: true);
/// return response;
/// ```
class NextResponse extends Response {
  final NextResponseType type;
  final NextHeaders _headers;
  final ResponseCookies cookies = ResponseCookies();
  final Object? _destination;
  final Map<String, String>? _requestHeaders;
  final bool _hasRequestInit;
  final int? _redirectStatus;

  NextResponse._(
    this.type, {
    required int statusCode,
    Object? body,
    Map<String, String>? headers,
    Object? destination,
    Map<String, String>? requestHeaders,
    bool hasRequestInit = false,
    int? redirectStatus,
  }) : _headers = NextHeaders(headers),
       _destination = destination,
       _requestHeaders = requestHeaders,
       _hasRequestInit = hasRequestInit,
       _redirectStatus = redirectStatus,
       super(statusCode, body: body, headers: headers);

  /// Creates a custom short-circuit response with [status] and [body].
  NextResponse(int status, {Object? body, Map<String, String>? headers})
    : this._(
        NextResponseType.response,
        statusCode: status,
        body: body,
        headers: headers,
      );

  /// Continues routing to the matched page/API route.
  ///
  /// Pass `request: NextRequestInit(headers: ...)` to explicitly replace
  /// request headers forwarded downstream. Mutations made directly to
  /// `request.headers` / `request.cookies` are forwarded automatically.
  factory NextResponse.next({NextRequestInit? request}) => NextResponse._(
    NextResponseType.next,
    statusCode: 200,
    requestHeaders: request?.headers,
    hasRequestInit: request != null,
  );

  /// Rewrites the request internally to [destination] while keeping the
  /// browser URL unchanged.
  factory NextResponse.rewrite(
    Object destination, {
    NextRequestInit? request,
  }) => NextResponse._(
    NextResponseType.rewrite,
    statusCode: 200,
    destination: destination,
    requestHeaders: request?.headers,
    hasRequestInit: request != null,
  );

  /// Redirects the client to [url]. [status] defaults to `307`.
  factory NextResponse.redirect(Object url, {int status = 307}) {
    if (status < 300 || status > 399) {
      throw ArgumentError.value(
        status,
        'status',
        'Redirect status must be in 300..399.',
      );
    }
    final parsed = switch (url) {
      final NextURL url => url.toUri(),
      final Uri url => url,
      final String value => Uri.tryParse(value),
      _ => null,
    };
    if (parsed == null) {
      throw ArgumentError.value(
        url,
        'url',
        'Must be a String, Uri or NextURL.',
      );
    }
    return NextResponse._(
      NextResponseType.redirect,
      statusCode: status,
      destination: url,
      redirectStatus: status,
    );
  }

  /// Returns a JSON response (short-circuits the request).
  factory NextResponse.json(
    Object? body, {
    int status = 200,
    Map<String, String>? headers,
  }) => NextResponse._(
    NextResponseType.response,
    statusCode: status,
    body: jsonEncode(body),
    headers: {'content-type': 'application/json; charset=utf-8', ...?headers},
  );

  @override
  NextHeaders get headers => _headers;

  /// Target URL of [NextResponse.redirect] as a `Location` header value.
  String? get redirectLocation => switch (_destination) {
    null => null,
    final NextURL url => url.href,
    final Uri url => url.toString(),
    _ => '$_destination',
  };

  /// Target of [NextResponse.rewrite] (possibly relative).
  Uri? get rewriteTarget => switch (_destination) {
    null => null,
    final NextURL url => url.toUri(),
    final Uri url => url,
    final String value => Uri.tryParse(value),
    _ => null,
  };

  /// Redirect status code for [NextResponse.redirect].
  int? get redirectStatus => _redirectStatus;

  /// Explicit request header overrides passed via [NextRequestInit].
  Map<String, String>? get requestHeaders => _requestHeaders;

  /// Whether a [NextRequestInit] was supplied to `next()` / `rewrite()`.
  bool get hasRequestInit => _hasRequestInit;
}
