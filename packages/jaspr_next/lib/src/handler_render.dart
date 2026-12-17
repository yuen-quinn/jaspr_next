part of 'handler.dart';

extension _RenderOps on _JasprNextServer {
  Future<RenderedContent?> _renderPrerenderPage(
    PageRouteDef def,
    String path, {
    String? locale,
  }) async {
    final i18n = _i18n;
    final requestUri = Uri.parse('http://localhost$path');
    final split = i18n == null
        ? (locale: locale, segments: PathPattern.splitPath(path))
        : i18n.splitLocaleSegments(PathPattern.splitPath(path));
    final resolvedLocale =
        locale ??
        split.locale ??
        i18n?.detectLocale(
          cookieLocale: null,
          acceptLanguage: null,
        );
    final canonicalPath = PathPattern.joinPath(split.segments);
    final ctx = ApiRequest(
      Request('GET', requestUri),
      path: canonicalPath,
      services: config.services,
      debug: config.debug,
      url: requestUri.replace(path: canonicalPath),
      i18nRuntime: i18n,
    );
    if (i18n != null && resolvedLocale != null) ctx.locale = resolvedLocale;
    var targetDef = def;
    var targetSegments = split.segments;
    var targetPath = canonicalPath;
    final middleware = manifest.middleware;
    if (middleware != null && (_middlewareMatchers?.matches(ctx) ?? true)) {
      try {
        final result = await _runMiddleware(middleware, ctx, targetPath, targetSegments);
        if (result.plan != null) return null;
        if (result.path != targetPath) {
          final matched = _matchPageRoute(result.path, result.segments);
          if (matched == null) return null;
          targetDef = matched.def;
          targetSegments = result.segments;
          targetPath = result.path;
          ctx.params = matched.params;
        } else {
          ctx.params = PathPattern(targetDef.path).match(targetSegments) ?? const {};
        }
      } on Redirect {
        return null;
      } on HttpException {
        return null;
      }
    } else {
      ctx.params = PathPattern(targetDef.path).match(targetSegments) ?? const {};
    }
    final content = (await _renderSegmentFor(targetDef, ctx)).content;
    return content.status >= 200 && content.status < 300 ? content : null;
  }

  void _regeneratePrerender(PrerenderEntry entry) {
    if (!_regenerating.add(entry.path)) return;
    unawaited(() async {
      try {
        final page = _entries
            .where((route) => route.page != null && route.path == entry.pattern)
            .firstOrNull
            ?.page;
        if (page == null) return;
        final content = await _renderPrerenderPage(page, entry.path, locale: entry.locale);
        if (content != null) await _prerenderStore!.update(entry, content.body);
      } catch (error, stack) {
        _logError(error, stack);
      } finally {
        _regenerating.remove(entry.path);
      }
    }());
  }

  Future<ResponsePlan> _pagePlan(PageRouteDef def, ApiRequest ctx, [NavRequest? nav]) async {
    if (nav != null) return _guardPage(def, ctx, () => _navPagePlan(def, ctx, nav));
    final cache = def.page.cache;
    if (cache == null || !_JasprNextServer._isGetOrHead(ctx.method)) {
      return _guardPage(def, ctx, () => _renderSegmentFor(def, ctx));
    }
    final baseKey = 'page:${ctx.path}?locale=${ctx.locale}';
    final key = ctx.uri.hasQuery ? '$baseKey&${ctx.uri.query}' : baseKey;
    return _guardPage(def, ctx, () async {
      final content = await cacheStore.getOrCompute<RenderedContent>(
        key,
        () async => (await _renderSegmentFor(def, ctx)).content,
        tags: {'route:${def.path}', ...cache.tags},
        ttl: cache.ttl,
      );
      return RenderedPlan(content, ctx);
    });
  }

  Future<ResponsePlan> _guardPage(
    PageRouteDef def,
    RequestContext ctx,
    Future<ResponsePlan> Function() run,
  ) async {
    try {
      return await run();
    } on Redirect catch (redirect) {
      return RedirectPlan(redirect.status, redirect.location, ctx);
    } on NotFound {
      return _notFoundPlan(def, ctx);
    } catch (error, stack) {
      final mapped = _mapError(error);
      if (mapped != null) return _errorPlan(def, ctx, error, stack, mapped.status);
      _logError(error, stack);
      return _errorPlan(def, ctx, error, stack, null);
    }
  }

  Future<RenderedPlan> _renderSegmentFor(
    PageRouteDef def,
    RequestContext ctx, {
    int startLayout = 0,
  }) => _renderSegment(
    ctx: ctx,
    def: def,
    status: null,
    bodyBuilder: (scope) => def.page.load(scope),
    startLayout: startLayout,
  );

  /// Executes a render attempt with a fresh [RenderScope]: body builder and all
  /// layout `load` functions (from [startLayout] onwards) run concurrently.
  Future<RenderedPlan> _renderSegment({
    required RequestContext ctx,
    PageRouteDef? def,
    String? pageKey,
    required int? status,
    required FutureOr<Component> Function(RenderScope scope) bodyBuilder,
    int startLayout = 0,
  }) async {
    final built = await _buildSegmentTree(
      ctx: ctx,
      layouts: def?.layouts ?? manifest.rootLayouts,
      layoutKeys: def != null ? _layoutKeysOf(def) : _rootLayoutKeysOf(),
      pageKey: pageKey ?? (def != null ? _pageKeyOf(def) : 'page:not-found'),
      status: status,
      bodyBuilder: bodyBuilder,
      startLayout: startLayout,
    );
    return RenderedPlan(await _renderDocument(built.scope, built.body), ctx);
  }

  Future<({RenderScope scope, Component body})> _buildSegmentTree({
    required RequestContext ctx,
    required List<LayoutModule> layouts,
    required List<String> layoutKeys,
    required String pageKey,
    required int? status,
    required FutureOr<Component> Function(RenderScope scope) bodyBuilder,
    required int startLayout,
  }) async {
    final scope = RenderScope(ctx);
    if (status != null) scope.status = status;
    final activeLayouts = startLayout == 0 ? layouts : layouts.sublist(startLayout);
    final results = await Future.wait<Object?>([
      Future<Component>.sync(() => bodyBuilder(scope)),
      for (final layout in activeLayouts) Future<Object?>.sync(() => layout.load?.call(scope)),
    ]);
    var child = _wrapSegment(pageKey, results.first as Component);
    for (var i = activeLayouts.length - 1; i >= 0; i--) {
      child = await activeLayouts[i].render(scope, child, results[i + 1]);
      final layoutIndex = startLayout + i;
      final key = layoutIndex < layoutKeys.length ? layoutKeys[layoutIndex] : 'layout:$layoutIndex';
      child = _wrapSegment(key, child);
    }
    return (scope: scope, body: child);
  }

  Component _wrapSegment(String key, Component child) => Component.fragment([
    RawText('<!--nj:s:$key-->'),
    child,
    RawText('<!--nj:e:$key-->'),
  ]);

  NavRequest? _parseNav(Request request, String method) {
    if (!_JasprNextServer._isGetOrHead(method) || request.headers['x-jasprnext-nav'] != '1') {
      return null;
    }
    final raw = request.headers['x-jasprnext-segments'];
    if (raw == null || raw.isEmpty) return null;
    try {
      final decoded = jsonDecode(Uri.decodeComponent(raw));
      if (decoded is! List || decoded.isEmpty) return null;
      final keys = [for (final key in decoded) '$key'];
      final pageKey = keys.removeLast();
      return NavRequest(clientLayoutKeys: keys, clientPageKey: pageKey);
    } catch (_) {
      return null;
    }
  }

  Future<ResponsePlan> _navPagePlan(PageRouteDef def, RequestContext ctx, NavRequest nav) async {
    final layoutKeys = _layoutKeysOf(def);
    final pageKey = _pageKeyOf(def);
    var shared = 0;
    while (shared < nav.clientLayoutKeys.length &&
        shared < layoutKeys.length &&
        nav.clientLayoutKeys[shared] == layoutKeys[shared]) {
      shared++;
    }
    final replaceKey = nav.clientLayoutKeys.length > shared
        ? nav.clientLayoutKeys[shared]
        : nav.clientPageKey;
    final built = await _buildSegmentTree(
      ctx: ctx,
      layouts: def.layouts,
      layoutKeys: layoutKeys,
      pageKey: pageKey,
      status: null,
      bodyBuilder: (scope) => def.page.load(scope),
      startLayout: shared,
    );
    final bytes = await _renderer.renderFragment(
      wrapWithProviderScope(
        built.body,
        context: ctx,
        overrides: config.riverpodOverrides?.call(ctx) ?? const [],
      ),
      ctx.request,
    );
    return RawPlan(
      Response(
        200,
        body: jsonEncode(<String, Object?>{
          'type': 'segment',
          'status': built.scope.status,
          'replace': replaceKey,
          'html': utf8.decode(bytes),
          'title': built.scope.meta.title ?? '',
          if (built.scope.meta.description != null)
            'description': built.scope.meta.description,
          'meta': _metaMap(built.scope.meta),
          'locale': built.scope.locale,
          'lang': built.scope.meta.lang ?? built.scope.locale,
          'dir': built.scope.meta.dir ?? _i18n?.directionFor(built.scope.locale),
          'state': [...layoutKeys, pageKey],
        }),
        headers: _jsonHeaders,
      ),
      ctx,
    );
  }

  Map<String, String> _metaMap(PageMeta meta) => {
    ...meta.meta,
    if (meta.description != null) 'description': meta.description!,
  };

  List<String> _layoutKeysOf(PageRouteDef def) => def.layoutKeys.length == def.layouts.length
      ? def.layoutKeys
      : [for (var i = 0; i < def.layouts.length; i++) 'layout:$i'];

  List<String> _rootLayoutKeysOf() => manifest.rootLayoutKeys.length == manifest.rootLayouts.length
      ? manifest.rootLayoutKeys
      : [for (var i = 0; i < manifest.rootLayouts.length; i++) 'layout:$i'];

  String _pageKeyOf(PageRouteDef def) =>
      def.pageKey.isEmpty ? 'page:${def.path}' : def.pageKey;

  Future<String> _loadingHtml(LoadingModule module, String key) {
    final existing = _loadingHtmlFutures[key];
    if (existing != null) return existing;
    final future = () async {
      try {
        final bytes = await _renderer.renderFragment(
          await Future.sync(module.build),
          Request('GET', Uri.parse('http://localhost/')),
        );
        return utf8.decode(bytes);
      } catch (error, stack) {
        _loadingHtmlFutures.remove(key);
        _logError(error, stack);
        return '';
      }
    }();
    _loadingHtmlFutures[key] = future;
    return future;
  }

  Future<String> _navAssetsHtml() async {
    if (_loadingModules.isEmpty && _i18n == null) return '';
    final buffer = StringBuffer();
    for (final entry in _loadingModules.entries) {
      final html = await _loadingHtml(entry.value, entry.key);
      if (html.isNotEmpty) {
        buffer.write('<template data-nj-loading="${entry.key}">$html</template>');
      }
    }
    if (_loadingModules.isNotEmpty) {
      buffer.write(
        '<script type="application/json" id="nj-routes">'
        '${jsonEncode([for (final r in _navRoutes) {'path': r.pattern, 'loading': r.loading}])}'
        '</script>',
      );
    }
    final i18n = _i18n;
    if (i18n != null) {
      buffer.write(
        '<script type="application/json" id="nj-i18n">'
        '${jsonEncode({
          'locales': i18n.config.locales,
          'defaultLocale': i18n.config.defaultLocale,
          'prefix': i18n.config.localePrefix.name,
        })}'
        '</script>',
      );
    }
    return buffer.toString();
  }

  Future<RenderedContent> _renderDocument(RenderScope scope, Component body) async {
    final appBody = wrapWithProviderScope(
      body,
      context: scope.base,
      overrides: config.riverpodOverrides?.call(scope.base) ?? const [],
    );
    var documentBody = appBody;
    if (config.enableClientRuntime) {
      final assets = await _navAssetsHtml();
      if (assets.isNotEmpty) documentBody = Component.fragment([appBody, RawText(assets)]);
    }
    final lang = scope.meta.lang ?? (scope.locale.isEmpty ? null : scope.locale);
    final dir = scope.meta.dir ?? (scope.locale.isEmpty ? null : _i18n?.directionFor(scope.locale));
    return _renderer.renderDocument(
      title: scope.meta.title,
      lang: lang,
      dir: dir,
      meta: _metaMap(scope.meta),
      head: scope.meta.head,
      body: documentBody,
      request: scope.request,
      status: scope.status,
      responseHeaders: scope.responseHeaders,
      setCookies: scope.setCookies,
      includeClientRuntime: config.enableClientRuntime,
    );
  }

  Future<ResponsePlan?> _guardedBoundary(
    PageRouteDef? def,
    RequestContext ctx, {
    required int status,
    required String pageKey,
    required FutureOr<Component> Function(RenderScope scope) bodyBuilder,
    bool notFoundOnMissing = false,
  }) async {
    try {
      return await _renderSegment(
        ctx: ctx,
        def: def,
        pageKey: pageKey,
        status: status,
        bodyBuilder: bodyBuilder,
      );
    } on Redirect catch (redirect) {
      return RedirectPlan(redirect.status, redirect.location, ctx);
    } on NotFound catch (error, stack) {
      if (notFoundOnMissing) return _notFoundPlan(def, ctx);
      _logError(error, stack);
      return null;
    } catch (error, stack) {
      _logError(error, stack);
      return null;
    }
  }

  Future<ResponsePlan> _notFoundPlan(PageRouteDef? def, RequestContext ctx) async {
    final module = def != null
        ? (def.notFounds.isNotEmpty ? def.notFounds.first : null)
        : manifest.globalNotFound;
    if (module != null) {
      final plan = await _guardedBoundary(
        def,
        ctx,
        status: 404,
        pageKey: def != null ? _pageKeyOf(def) : 'page:not-found',
        bodyBuilder: (scope) => module.notFound(NotFoundContext(scope)),
      );
      if (plan != null) return plan;
    }
    return _plainPlan(404, 'The requested page could not be found.', ctx);
  }

  Future<ResponsePlan> _errorPlan(
    PageRouteDef? def,
    RequestContext ctx,
    Object error,
    StackTrace stack,
    int? status,
  ) async {
    final mapped = error is HttpException ? error : config.errorMapper?.call(error);
    final code = status ?? mapped?.status ?? 500;
    final module = def != null && def.errors.isNotEmpty ? def.errors.first : manifest.globalError;
    if (module != null) {
      final plan = await _guardedBoundary(
        def,
        ctx,
        status: code,
        pageKey: def != null ? _pageKeyOf(def) : 'page:error',
        notFoundOnMissing: true,
        bodyBuilder: (scope) => module.error(
          ErrorContext(scope: scope, error: error, stackTrace: stack),
        ),
      );
      if (plan != null) return plan;
    }
    final message = mapped != null
        ? mapped.message
        : (config.debug ? '$error\n$stack' : 'Internal Server Error');
    return _plainPlan(code, message, ctx);
  }
}
