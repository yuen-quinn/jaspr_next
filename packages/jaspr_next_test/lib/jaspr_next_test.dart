/// Test helpers for jaspr_next applications.
library;

import 'dart:convert';

import 'package:jaspr_next/server.dart';

class TestResponse {
  final int statusCode;
  final Map<String, List<String>> headers;
  final String bodyText;

  TestResponse(this.statusCode, this.headers, this.bodyText);

  String? header(String name) => headers[name.toLowerCase()]?.firstOrNull;

  List<String> headerAll(String name) =>
      headers[name.toLowerCase()] ?? const [];

  Map<String, String> get cookies {
    final result = <String, String>{};
    for (final value in headerAll('set-cookie')) {
      final pair = value.split(';').first;
      final index = pair.indexOf('=');
      if (index > 0) {
        result[pair.substring(0, index).trim()] = pair
            .substring(index + 1)
            .trim();
      }
    }
    return result;
  }

  dynamic json() => jsonDecode(bodyText);

  @override
  String toString() => 'TestResponse($statusCode, ${bodyText.length} chars)';
}

/// A tiny in-process client that sends shelf requests to a jaspr_next handler.
class TestApp {
  final Handler _handler;

  TestApp(this._handler);

  Future<TestResponse> get(
    String path, {
    Map<String, String>? headers,
    Map<String, String>? cookies,
  }) => request('GET', path, headers: headers, cookies: cookies);

  Future<TestResponse> post(
    String path, {
    Object? body,
    Map<String, String>? headers,
    Map<String, String>? cookies,
  }) => request('POST', path, body: body, headers: headers, cookies: cookies);

  Future<TestResponse> request(
    String method,
    String path, {
    Object? body,
    Map<String, String>? headers,
    Map<String, String>? cookies,
  }) async {
    final requestHeaders = <String, String>{...?headers};
    if (cookies != null && cookies.isNotEmpty) {
      requestHeaders['cookie'] = cookies.entries
          .map((e) => '${e.key}=${e.value}')
          .join('; ');
    }
    var encodedBody = body;
    if (body is Map || body is List) {
      encodedBody = jsonEncode(body);
      requestHeaders.putIfAbsent('content-type', () => 'application/json');
    }
    final response = await _handler(
      Request(
        method.toUpperCase(),
        Uri.parse('http://localhost$path'),
        headers: requestHeaders,
        body: encodedBody,
      ),
    );
    return TestResponse(
      response.statusCode,
      response.headersAll,
      await response.readAsString(),
    );
  }
}

/// Creates a [TestApp] backed by [manifest] and [config].
TestApp testApp({
  required JasprNextConfig config,
  required RouteManifest manifest,
  String? webDir,
  Handler? staticHandler,
  Handler Function(Handler)? wrap,
}) {
  final handler = createJasprNextHandler(
    config: config,
    manifest: manifest,
    webDir: webDir,
    staticHandler: staticHandler,
  );
  return TestApp(wrap == null ? handler : wrap(handler));
}
