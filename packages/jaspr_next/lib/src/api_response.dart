import 'dart:convert';

import 'package:shelf/shelf.dart';

/// Small helpers for common API responses.
abstract final class ApiResponse {
  static Response json(
    Object? body, {
    int status = 200,
    Map<String, String>? headers,
  }) => Response(
    status,
    body: jsonEncode(body),
    headers: {'content-type': 'application/json; charset=utf-8', ...?headers},
  );

  static Response text(
    String body, {
    int status = 200,
    String contentType = 'text/plain; charset=utf-8',
    Map<String, String>? headers,
  }) => Response(
    status,
    body: body,
    headers: {'content-type': contentType, ...?headers},
  );

  static Response empty({int status = 204, Map<String, String>? headers}) =>
      Response(status, headers: headers);
}
