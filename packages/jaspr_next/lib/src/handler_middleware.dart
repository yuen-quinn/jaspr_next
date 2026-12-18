part of 'handler.dart';

extension _MiddlewareOps on _JasprNextServer {
  /// Executes [module] for [ctx].
  ///
  /// Returns a [ResponsePlan] to short-circuit the request, or `null` to
  /// continue with the (possibly rewritten) [path] / [segments].
  Future<({ResponsePlan? plan, String path, List<String> segments})>
  _runMiddleware(
    MiddlewareModule module,
    ApiRequest ctx,
    String path,
    List<String> segments,
  ) async {
    final response = await module.handler(ctx);
    if (response == null) {
      _applyRequestMutations(ctx);
      return (plan: null, path: path, segments: segments);
    }
    if (response is! NextResponse) {
      return (plan: RawPlan(response, ctx), path: path, segments: segments);
    }

    final type = response.type;
    if (type == NextResponseType.redirect) {
      _mergeNextResponseHeaders(ctx, response);
      final location = response.redirectLocation;
      if (location == null || location.isEmpty) {
        throw ArgumentError(
          'NextResponse.redirect requires a destination URL.',
        );
      }
      return (
        plan: RedirectPlan(response.redirectStatus ?? 307, location, ctx),
        path: path,
        segments: segments,
      );
    }
    if (type == NextResponseType.response) {
      _mergeNextResponseHeaders(ctx, response);
      final baked = response.change(headers: response.headers.toMap());
      return (plan: RawPlan(baked, ctx), path: path, segments: segments);
    }

    _mergeNextResponseHeaders(ctx, response);
    _applyRequestMutations(
      ctx,
      explicitHeaders: response.hasRequestInit ? response.requestHeaders : null,
    );

    if (type == NextResponseType.rewrite) {
      final target = response.rewriteTarget;
      if (target == null) {
        throw ArgumentError('NextResponse.rewrite requires a destination URL.');
      }
      final resolved = target.hasScheme
          ? target
          : ctx.request.requestedUri.resolveUri(target);
      final newSegments = _JasprNextServer._segmentsOf(resolved);
      final newPath = PathPattern.joinPath(newSegments);
      ctx
        ..path = newPath
        ..replaceQuery(resolved)
        ..nextUrl = NextURL.fromUri(resolved);
      return (plan: null, path: newPath, segments: newSegments);
    }
    return (plan: null, path: path, segments: segments);
  }

  void _mergeNextResponseHeaders(ApiRequest ctx, NextResponse response) {
    for (final entry in response.headers.entries) {
      ctx.setHeader(entry.key.toLowerCase(), entry.value);
    }
    ctx.setCookies.addAll(response.cookies.toSetCookieHeaders());
  }

  /// Applies request-header and cookie mutations made by middleware to [ctx]
  /// and its underlying shelf [Request].
  void _applyRequestMutations(
    ApiRequest ctx, {
    Map<String, String>? explicitHeaders,
  }) {
    if (explicitHeaders != null) {
      for (final entry in explicitHeaders.entries) {
        ctx.headers.set(entry.key, entry.value);
      }
    }
    final cookieHeader = ctx.headers.get('cookie');
    if (cookieHeader != ctx.cookies.toHeader()) {
      ctx.cookies.replaceFromHeader(cookieHeader);
    }
    final normalizedCookie = ctx.cookies.toHeader();
    if (normalizedCookie == null) {
      ctx.headers.delete('cookie');
    } else {
      ctx.headers.set('cookie', normalizedCookie);
    }
    final originalHeaders = ctx.request.headers;
    final updatedHeaders = ctx.headers.toMap();
    final delta = <String, Object?>{
      for (final key in originalHeaders.keys)
        if (!updatedHeaders.containsKey(key)) key: null,
      ...updatedHeaders,
    };
    ctx.request = ctx.request.change(headers: delta);
  }

  /// Finds a page route matching [path] (used when a middleware rewrite changes
  /// the route rendered during ISR background regeneration).
  ({PageRouteDef def, Map<String, String> params})? _matchPageRoute(
    String path,
    List<String> segments,
  ) {
    final staticEntry = _staticRoutes[path];
    if (staticEntry?.page != null) {
      return (def: staticEntry!.page!, params: const {});
    }
    for (final entry in _dynamicEntries) {
      if (entry.page == null) continue;
      final params = entry.pattern.match(segments);
      if (params != null) return (def: entry.page!, params: params);
    }
    return null;
  }
}
