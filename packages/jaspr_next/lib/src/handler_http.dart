part of 'handler.dart';

extension _HttpOps on _JasprNextServer {
  Future<ResponsePlan> _apiPlan(ApiFn handler, ApiRequest ctx) async {
    try {
      return RawPlan(await ctx.run(() => handler(ctx)), ctx);
    } on Redirect catch (redirect) {
      return RedirectPlan(redirect.status, redirect.location, ctx);
    } catch (error, stack) {
      final mapped = _mapError(error);
      if (mapped != null) {
        return RawPlan(_jsonError(mapped.status, mapped.message), ctx);
      }
      _logError(error, stack);
      return RawPlan(
        _jsonError(500, config.debug ? '$error' : 'Internal Server Error'),
        ctx,
      );
    }
  }

  Future<(ActionArgs?, ResponsePlan?)> _parseActionArgs(
    Request request,
    RequestContext ctx,
    String contentType,
  ) async {
    if (contentType.contains('multipart/form-data')) {
      return (
        null,
        RawPlan(
          _actionError(
            400,
            'multipart/form-data is not supported, use urlencoded forms',
          ),
          ctx,
        ),
      );
    }
    final limit = config.serverActions.bodySizeLimit;
    final declaredLength = int.tryParse(
      request.headers['content-length'] ?? '',
    );
    if (declaredLength != null && declaredLength > limit) {
      return (
        null,
        RawPlan(_actionError(413, 'Action body exceeds $limit bytes'), ctx),
      );
    }
    final text = await request.readAsString();
    if (text.length > limit) {
      return (
        null,
        RawPlan(_actionError(413, 'Action body exceeds $limit bytes'), ctx),
      );
    }
    if (contentType.contains('application/json')) {
      final Object? decoded;
      try {
        decoded = text.trim().isEmpty ? <String, Object?>{} : jsonDecode(text);
      } catch (_) {
        return (null, RawPlan(_actionError(400, 'Invalid JSON body'), ctx));
      }
      if (decoded is! Map) {
        return (
          null,
          RawPlan(
            _actionError(400, 'Expected a JSON object of arguments'),
            ctx,
          ),
        );
      }
      return (
        ActionArgs({
          for (final entry in decoded.entries) '${entry.key}': entry.value,
        }),
        null,
      );
    }
    try {
      final form = text.trim().isEmpty
          ? const <String, String>{}
          : Uri.splitQueryString(text);
      return (
        ActionArgs({
          for (final entry in form.entries) entry.key: entry.value,
        }, fromForm: true),
        null,
      );
    } catch (_) {
      return (null, RawPlan(_actionError(400, 'Invalid form body'), ctx));
    }
  }

  Future<ResponsePlan> _actionPlan(
    Request request,
    String actionName,
    RequestContext ctx,
  ) async {
    final action = _actions[actionName];
    if (action == null) {
      return RawPlan(_jsonError(404, 'Unknown action "$actionName"'), ctx);
    }
    final origin = request.headers['origin'];
    if (origin != null && origin.isNotEmpty && origin != 'null') {
      final originUri = Uri.tryParse(origin);
      final sameOrigin =
          originUri != null &&
          originUri.authority == request.requestedUri.authority;
      final allowed =
          sameOrigin || config.serverActions.allowedOrigins.contains(origin);
      if (!allowed) {
        return RawPlan(
          Response(
            403,
            body: 'Cross-origin action rejected',
            headers: _jsonHeaders,
          ),
          ctx,
        );
      }
    }
    final contentType = request.headers['content-type'] ?? '';
    final wantsJson =
        contentType.contains('application/json') ||
        request.headers['x-nj-action'] == '1' ||
        (request.headers['accept'] ?? '').contains('application/json');
    final (args, parseError) = await _parseActionArgs(
      request,
      ctx,
      contentType,
    );
    if (parseError != null) return parseError;

    try {
      final result = await ctx.run(() => action.run(ctx, args!));
      if (wantsJson) {
        try {
          return RawPlan(
            Response(
              200,
              body: jsonEncode({'ok': true, 'result': result}),
              headers: _jsonHeaders,
            ),
            ctx,
          );
        } catch (_) {
          return RawPlan(
            _actionError(500, 'Action result is not JSON-encodable'),
            ctx,
          );
        }
      }
      return RedirectPlan(303, _safeReferer(request), ctx);
    } on Redirect catch (redirect) {
      if (wantsJson) {
        return RawPlan(
          Response(
            200,
            body: jsonEncode({'ok': true, 'redirect': redirect.location}),
            headers: _jsonHeaders,
          ),
          ctx,
        );
      }
      return RedirectPlan(303, redirect.location, ctx);
    } catch (error, stack) {
      final mapped = _mapError(error);
      if (mapped != null) {
        return wantsJson
            ? RawPlan(_actionError(mapped.status, mapped.message), ctx)
            : _plainPlan(mapped.status, mapped.message, ctx);
      }
      final digest = _actionDigest(error, stack);
      _logError(error, stack);
      final message = config.debug ? '$error' : 'Internal Server Error';
      return wantsJson
          ? RawPlan(_actionError(500, message, digest: digest), ctx)
          : _plainPlan(500, message, ctx);
    }
  }

  // Materialization: the single exit point turning a plan into a Response.
  Response _materialize(
    ResponsePlan plan,
    Map<String, String> configHeaders,
  ) => switch (plan) {
    RenderedPlan(:final content, :final ctx) => _mergeHeaders(
      Response(
        content.status,
        body: content.body,
        headers: {'content-type': 'text/html; charset=utf-8'},
      ),
      ctx: ctx,
      extraHeaders: content.responseHeaders,
      extraCookies: content.setCookies,
      configHeaders: configHeaders,
    ),
    StreamedPlan(
      :final status,
      :final body,
      :final responseHeaders,
      :final setCookies,
      :final ctx,
    ) =>
      _mergeHeaders(
        Response(
          status,
          body: body,
          headers: {'content-type': 'text/html; charset=utf-8'},
        ),
        ctx: ctx,
        extraHeaders: responseHeaders,
        extraCookies: setCookies,
        configHeaders: configHeaders,
      ),
    RawPlan(:final response, :final ctx) => _mergeHeaders(
      response,
      ctx: ctx,
      configHeaders: configHeaders,
    ),
    RedirectPlan(:final status, :final location, :final ctx) => _mergeHeaders(
      Response(status, headers: {'location': location}),
      ctx: ctx,
      configHeaders: configHeaders,
    ),
    PlainPlan(:final status, :final contentType, :final body, :final ctx) =>
      _mergeHeaders(
        Response(status, body: body, headers: {'content-type': contentType}),
        ctx: ctx,
        configHeaders: configHeaders,
      ),
  };

  Response _mergeHeaders(
    Response response, {
    RequestContext? ctx,
    Map<String, String> extraHeaders = const {},
    List<String> extraCookies = const [],
    required Map<String, String> configHeaders,
  }) {
    final ctxHeaders = ctx?.responseHeaders, ctxCookies = ctx?.setCookies;
    if ((ctxHeaders == null || ctxHeaders.isEmpty) &&
        (ctxCookies == null || ctxCookies.isEmpty) &&
        extraHeaders.isEmpty &&
        extraCookies.isEmpty &&
        configHeaders.isEmpty) {
      return response;
    }
    final delta = <String, Object>{};
    final cookies = <String>[...?response.headersAll['set-cookie']];
    ctxHeaders?.forEach((key, value) => delta[key.toLowerCase()] = value);
    if (ctxCookies != null) cookies.addAll(ctxCookies);
    extraHeaders.forEach((key, value) => delta[key.toLowerCase()] = value);
    cookies.addAll(extraCookies);
    if (cookies.isNotEmpty) delta['set-cookie'] = cookies;
    configHeaders.forEach((key, value) => delta[key] = value);
    return response.change(headers: delta);
  }

  Map<String, String> _matchConfigHeaders(List<String> segments) {
    if (_headers.isEmpty) return const {};
    final result = <String, String>{};
    for (final entry in _headers) {
      if (entry.pattern.matches(segments)) {
        entry.rule.headers.forEach(
          (key, value) => result[key.toLowerCase()] = value,
        );
      }
    }
    return result;
  }

  PlainPlan _plainPlan(int status, String message, RequestContext? ctx) =>
      PlainPlan(
        status,
        'text/html; charset=utf-8',
        _plainHtml(status, _statusTitle(status), message),
        ctx,
      );

  Response _actionError(int status, String message, {String? digest}) =>
      Response(
        status,
        body: jsonEncode({'ok': false, 'error': message, 'digest': ?digest}),
        headers: _jsonHeaders,
      );

  String _actionDigest(Object error, StackTrace stack) =>
      'nj-${error.hashCode.toRadixString(16)}-${DateTime.now().microsecondsSinceEpoch.toRadixString(16)}';

  Response _jsonError(int status, String message) => ApiResponse.json({
    'error': message.isEmpty ? _statusTitle(status) : message,
  }, status: status);

  String _withQuery(Request request, String target) =>
      request.url.hasQuery ? '$target?${request.url.query}' : target;

  bool _looksLikeFile(String path) => path.split('/').last.contains('.');

  String _safeReferer(Request request) {
    final referer = request.headers['referer'];
    if (referer == null) return '/';
    final uri = Uri.tryParse(referer);
    if (uri == null ||
        (uri.hasScheme && uri.authority != request.requestedUri.authority)) {
      return '/';
    }
    final path = uri.path.isEmpty ? '/' : uri.path;
    return uri.hasQuery ? '$path?${uri.query}' : path;
  }

  String _statusTitle(int status) => switch (status) {
    400 => 'Bad Request',
    401 => 'Unauthorized',
    403 => 'Forbidden',
    404 => 'Not Found',
    405 => 'Method Not Allowed',
    409 => 'Conflict',
    500 => 'Internal Server Error',
    503 => 'Service Unavailable',
    _ => 'Error',
  };

  String _plainHtml(int status, String title, String message) =>
      '<!DOCTYPE html>'
      '<html><head><meta charset="utf-8"><title>${_escapeHtml(title)}</title></head>'
      '<body><h1>${_escapeHtml(title)}</h1><pre>${_escapeHtml(message)}</pre></body></html>';

  String _escapeHtml(String value) => value
      .replaceAll('&', '&amp;')
      .replaceAll('<', '&lt;')
      .replaceAll('>', '&gt;')
      .replaceAll('"', '&quot;');

  void _logError(Object error, StackTrace stack) =>
      stderr.writeln('[jaspr_next] Unhandled error: $error\n$stack');
}
