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
        i18n?.detectLocale(cookieLocale: null, acceptLanguage: null);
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
        final result = await _runMiddleware(
          middleware,
          ctx,
          targetPath,
          targetSegments,
        );
        if (result.plan != null) return null;
        if (result.path != targetPath) {
          final matched = _matchPageRoute(result.path, result.segments);
          if (matched == null) return null;
          targetDef = matched.def;
          targetSegments = result.segments;
          targetPath = result.path;
          ctx.params = matched.params;
        } else {
          ctx.params =
              PathPattern(targetDef.path).match(targetSegments) ?? const {};
        }
      } on Redirect {
        return null;
      } on HttpException {
        return null;
      }
    } else {
      ctx.params =
          PathPattern(targetDef.path).match(targetSegments) ?? const {};
    }
    final content = (await _renderSegmentFor(targetDef, ctx)).content;
    return content.status >= 200 && content.status < 300 ? content : null;
  }

  void _regeneratePrerender(PrerenderEntry entry) {
    // Partial prerender shells stay static; dynamic holes are rendered per
    // request instead of regenerating the shell.
    if (entry.partial) return;
    if (!_regenerating.add(entry.path)) return;
    unawaited(() async {
      try {
        final page = _entries
            .where((route) => route.page != null && route.path == entry.pattern)
            .firstOrNull
            ?.page;
        if (page == null) return;
        final content = await _renderPrerenderPage(
          page,
          entry.path,
          locale: entry.locale,
        );
        if (content != null) await _prerenderStore!.update(entry, content.body);
      } catch (error, stack) {
        _logError(error, stack);
      } finally {
        _regenerating.remove(entry.path);
      }
    }());
  }

  Future<ResponsePlan> _pagePlan(
    PageRouteDef def,
    ApiRequest ctx, [
    NavRequest? nav,
  ]) async {
    final page = def.page;
    ctx.segmentDynamic = page.dynamic;
    ctx.segmentFetchCache = page.fetchCache;
    ctx.segmentRevalidate = page.revalidate;
    if (nav != null) {
      return _guardPage(def, ctx, () => _navPagePlan(def, ctx, nav));
    }
    var cache = page.dynamic == RouteDynamic.forceDynamic ? null : page.cache;
    if (page.dynamic != RouteDynamic.forceDynamic &&
        cache == null &&
        page.revalidate != null) {
      cache = RouteCache(ttl: page.revalidate);
    }
    if (ctx.dynamicApiUsed) cache = null;
    final routeCache = cache;
    if (config.streaming &&
        routeCache == null &&
        _JasprNextServer._isGetOrHead(ctx.method)) {
      return _guardPage(def, ctx, () => _streamPagePlan(def, ctx));
    }
    if (routeCache == null || !_JasprNextServer._isGetOrHead(ctx.method)) {
      return _guardPage(def, ctx, () => _renderSegmentFor(def, ctx));
    }
    final baseKey = 'page:${ctx.path}?locale=${ctx.locale}';
    final key = ctx.uri.hasQuery ? '$baseKey&${ctx.uri.query}' : baseKey;
    return _guardPage(def, ctx, () async {
      final content = await cacheStore.getOrCompute<RenderedContent>(
        key,
        () async => (await _renderSegmentFor(def, ctx)).content,
        tags: {'route:${def.path}', ...routeCache.tags},
        ttl: routeCache.ttl,
      );
      return RenderedPlan(content, ctx);
    });
  }

  Future<ResponsePlan> _streamPagePlan(
    PageRouteDef def,
    RequestContext ctx,
  ) async {
    final registry = StreamRenderRegistry();
    final built = await ctx.run(
      () => _buildSegmentTree(
        ctx: ctx,
        layouts: def.layouts,
        layoutKeys: _layoutKeysOf(def),
        templates: def.templates,
        templateKeys: _templateKeysOf(def),
        slots: def.slots,
        pageKey: _pageKeyOf(def),
        status: null,
        bodyBuilder: (scope) => _loadPage(def, scope),
        startLayout: 0,
      ),
    );
    final content = await runZoned(
      () => _renderDocument(built.scope, built.body),
      zoneValues: {StreamRenderRegistry.zoneKey: registry},
    );
    final split = splitDocumentForStreaming(content.body);
    return StreamedPlan(
      content.status,
      _streamSuspense(registry, split, built.scope.request, ctx),
      responseHeaders: content.responseHeaders,
      setCookies: content.setCookies,
      ctx: ctx,
    );
  }

  Future<ResponsePlan> _pagesPagePlan(PagesRouteDef def, ApiRequest ctx) async {
    try {
      if (def.page.getStaticPaths != null) {
        final staticPaths = await cacheStore.getOrCompute<PagesStaticPaths>(
          'pages-paths:${def.path}',
          () => ctx.run(() => Future.sync(() => def.page.getStaticPaths!())),
        );
        if (!staticPaths.fallback) {
          final allowed = staticPaths.paths.any(
            (candidate) => candidate.entries.every(
              (entry) => ctx.params[entry.key] == entry.value,
            ),
          );
          if (!allowed) return await _pagesNotFoundPlan(ctx);
        }
      }
      var props = const <String, Object?>{};
      final loader =
          def.page.getServerSideProps ??
          def.page.getInitialProps ??
          def.page.getStaticProps;
      if (loader != null) {
        final isStatic =
            def.page.getStaticProps != null &&
            def.page.getServerSideProps == null &&
            def.page.getInitialProps == null;
        final PagesResult result;
        if (isStatic) {
          final key = 'pages-static:${def.path}:${ctx.uri.query}';
          result = await cacheStore.getOrCompute<PagesResult>(
            key,
            () => ctx.run(() => Future.sync(() => loader(ctx))),
          );
        } else {
          result = await ctx.run(() => Future.sync(() => loader(ctx)));
        }
        if (result.redirectLocation case final location?) {
          return RedirectPlan(result.redirectStatus, location, ctx);
        }
        if (result.notFound) return await _pagesNotFoundPlan(ctx);
        props = result.props;
      }
      return await _renderPagesPage(
        def.page,
        ctx,
        props: props,
        pageKey: 'page:pages:${def.path}',
      );
    } on Redirect catch (redirect) {
      return RedirectPlan(redirect.status, redirect.location, ctx);
    } on NotFound {
      return _pagesNotFoundPlan(ctx);
    } catch (error, stack) {
      _logError(error, stack);
      return _pagesErrorPlan(ctx, error, stack);
    }
  }

  Future<RenderedPlan> _renderPagesPage(
    PagesPageModule page,
    RequestContext ctx, {
    required String pageKey,
    Map<String, Object?> props = const {},
    int? status,
  }) async {
    final scope = RenderScope(ctx);
    if (status != null) scope.status = status;
    var body = await ctx.run(() async {
      final pageComponent = await Future.sync(() => page.build(scope, props));
      final app = manifest.pagesApp;
      return app == null
          ? pageComponent
          : await app.render(scope, pageComponent);
    });
    final document = manifest.pagesDocument;
    if (document != null) {
      if (scope.meta.lang == null && document.lang != null) {
        scope.meta.lang = document.lang;
      }
      scope.meta.head.addAll(document.head);
      if (document.htmlAttributes.isNotEmpty) {
        body = Component.fragment([
          Document.html(attributes: document.htmlAttributes),
          body,
        ]);
      }
      if (document.bodyAttributes.isNotEmpty) {
        body = Component.fragment([
          Document.body(attributes: document.bodyAttributes),
          body,
        ]);
      }
      if (document.wrapBody case final wrap?) {
        body = await wrap(scope, body);
      }
    }
    return RenderedPlan(
      await _renderDocument(scope, _wrapSegment(pageKey, body)),
      ctx,
    );
  }

  Future<ResponsePlan> _pagesNotFoundPlan(
    RequestContext ctx, {
    bool allowGlobal = true,
  }) async {
    final page = manifest.pagesNotFound;
    if (page != null) {
      try {
        return await _renderPagesPage(
          page,
          ctx,
          status: 404,
          pageKey: 'page:pages:404',
        );
      } catch (error, stack) {
        _logError(error, stack);
      }
    }
    if (allowGlobal) return _notFoundPlan(null, ctx);
    return _plainPlan(404, 'The requested page could not be found.', ctx);
  }

  Future<ResponsePlan> _pagesErrorPlan(
    RequestContext ctx,
    Object error,
    StackTrace stack,
  ) async {
    final page = manifest.pagesError;
    if (page != null) {
      try {
        return await _renderPagesPage(
          page,
          ctx,
          status: 500,
          pageKey: 'page:pages:500',
          props: {'statusCode': 500, 'error': error},
        );
      } catch (pageError, pageStack) {
        _logError(pageError, pageStack);
      }
    }
    return _errorPlan(null, ctx, error, stack, 500);
  }

  Future<StreamRenderRegistry> _collectSuspenseRegistry(
    PageRouteDef def,
    RequestContext ctx,
  ) async {
    final registry = StreamRenderRegistry();
    final built = await ctx.run(
      () => _buildSegmentTree(
        ctx: ctx,
        layouts: def.layouts,
        layoutKeys: _layoutKeysOf(def),
        templates: def.templates,
        templateKeys: _templateKeysOf(def),
        slots: def.slots,
        pageKey: _pageKeyOf(def),
        status: null,
        bodyBuilder: (scope) => _loadPage(def, scope),
        startLayout: 0,
      ),
    );
    await runZoned(
      () => _renderDocument(built.scope, built.body),
      zoneValues: {StreamRenderRegistry.zoneKey: registry},
    );
    return registry;
  }

  Future<ResponsePlan> _partialPrerenderPlan(
    PrerenderEntry entry,
    PageRouteDef def,
    RequestContext ctx,
    Uint8List stored,
    bool stale,
  ) async {
    try {
      if (PathPattern(def.path).match(PathPattern.splitPath(ctx.path))
          case final params?) {
        ctx.params.addAll(params);
      }
      final registry = await _collectSuspenseRegistry(def, ctx);
      final split = splitDocumentForStreaming(stored);
      return StreamedPlan(
        200,
        _streamSuspense(registry, split, ctx.request, ctx),
        responseHeaders: {
          'x-jasprnext-prerender': stale ? 'STALE' : 'HIT',
          'x-jasprnext-ppr': 'HIT',
        },
        ctx: ctx,
      );
    } catch (error, stack) {
      _logError(error, stack);
      return RawPlan(
        Response(
          200,
          body: stored,
          headers: {
            'content-type': 'text/html; charset=utf-8',
            'x-jasprnext-prerender': stale ? 'STALE' : 'HIT',
          },
        ),
        ctx,
      );
    }
  }

  Stream<List<int>> _streamSuspense(
    StreamRenderRegistry registry,
    ({Uint8List prefix, Uint8List suffix}) split,
    Request request,
    RequestContext ctx,
  ) async* {
    yield split.prefix;
    if (request.headers['x-jasprnext-ppr-capture'] == '1') {
      yield split.suffix;
      return;
    }
    var scheduled = 0;
    final pending =
        <
          String,
          Future<
            ({
              String id,
              Component? component,
              Object? error,
              StackTrace? stack,
            })
          >
        >{};
    void scheduleNewTasks() {
      while (scheduled < registry.tasks.length) {
        final task = registry.tasks[scheduled++];
        pending[task.id] = () async {
          try {
            final component = await ctx.run(() => Future.sync(task.load));
            return (
              id: task.id,
              component: component,
              error: null,
              stack: null,
            );
          } catch (error, stack) {
            return (id: task.id, component: null, error: error, stack: stack);
          }
        }();
      }
    }

    scheduleNewTasks();
    while (pending.isNotEmpty) {
      final result = await Future.any(pending.values);
      pending.removeWhere((key, _) => key == result.id);
      if (result.error != null) {
        _logError(result.error!, result.stack!);
        continue;
      }
      try {
        final bytes = await runZoned(
          () => ctx.run(
            () => _renderer.renderFragment(result.component!, request),
          ),
          zoneValues: {StreamRenderRegistry.zoneKey: registry},
        );
        yield utf8.encode(suspenseChunk(result.id, utf8.decode(bytes)));
        // Nested boundaries discovered while rendering this chunk stream after
        // the parent so their placeholders exist when the swap script runs.
        scheduleNewTasks();
      } catch (error, stack) {
        _logError(error, stack);
      }
    }
    yield split.suffix;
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
      if (mapped != null) {
        return _errorPlan(def, ctx, error, stack, mapped.status);
      }
      _logError(error, stack);
      return _errorPlan(def, ctx, error, stack, null);
    }
  }

  Future<Component> _loadPage(PageRouteDef def, RenderScope scope) async {
    def.page.metadata?.apply(scope.meta);
    final generated = def.page.generateMetadata;
    if (generated != null) {
      final metadata = await Future.sync(() => generated(scope));
      metadata.apply(scope.meta);
    }
    return Future.sync(() => def.page.load(scope));
  }

  Future<RenderedPlan> _renderSegmentFor(
    PageRouteDef def,
    RequestContext ctx, {
    int startLayout = 0,
  }) => _renderSegment(
    ctx: ctx,
    def: def,
    status: null,
    bodyBuilder: (scope) => _loadPage(def, scope),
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
    List<LayoutModule>? layoutsOverride,
    List<String>? layoutKeysOverride,
    List<TemplateModule>? templatesOverride,
    List<String>? templateKeysOverride,
  }) async {
    final layouts = layoutsOverride ?? def?.layouts ?? manifest.rootLayouts;
    final layoutKeys =
        layoutKeysOverride ??
        (def != null ? _layoutKeysOf(def) : _rootLayoutKeysOf());
    final templates = startLayout == 0
        ? (templatesOverride ??
              (def != null ? def.templates : manifest.rootTemplates))
        : const <TemplateModule>[];
    final templateKeys = startLayout == 0
        ? (templateKeysOverride ??
              (def != null ? _templateKeysOf(def) : _rootTemplateKeysOf()))
        : const <String>[];
    final built = await ctx.run(
      () => _buildSegmentTree(
        ctx: ctx,
        layouts: layouts,
        layoutKeys: layoutKeys,
        templates: templates,
        templateKeys: templateKeys,
        slots: def?.slots ?? const {},
        pageKey: pageKey ?? (def != null ? _pageKeyOf(def) : 'page:not-found'),
        status: status,
        bodyBuilder: bodyBuilder,
        startLayout: startLayout,
      ),
    );
    return RenderedPlan(await _renderDocument(built.scope, built.body), ctx);
  }

  Future<({RenderScope scope, Component body})> _buildSegmentTree({
    required RequestContext ctx,
    required List<LayoutModule> layouts,
    required List<String> layoutKeys,
    List<TemplateModule> templates = const [],
    List<String> templateKeys = const [],
    Map<String, SlotModule> slots = const {},
    required String pageKey,
    required int? status,
    required FutureOr<Component> Function(RenderScope scope) bodyBuilder,
    required int startLayout,
  }) async {
    final scope = RenderScope(ctx);
    if (status != null) scope.status = status;
    final boundaries = _boundariesOf(
      layouts: layouts,
      layoutKeys: layoutKeys,
      templates: templates,
      templateKeys: templateKeys,
      startLayout: startLayout,
    );
    final layoutBoundaries = <int>[];
    final futures = <Future<Object?>>[
      Future<Component>.sync(() => bodyBuilder(scope)),
    ];
    for (var i = 0; i < boundaries.length; i++) {
      final layout = boundaries[i].layout;
      if (layout == null) continue;
      layoutBoundaries.add(i);
      futures.add(Future<Object?>.sync(() => layout.load?.call(scope)));
    }
    final slotEntries = <(String, SlotModule)>[];
    for (final entry in slots.entries) {
      final loader = entry.value.page?.load ?? entry.value.defaultPage?.load;
      if (loader == null) continue;
      slotEntries.add((entry.key, entry.value));
      futures.add(Future<Component>.sync(() => loader(scope)));
    }
    final results = await Future.wait<Object?>(futures);
    final dataByBoundary = <int, Object?>{};
    for (var j = 0; j < layoutBoundaries.length; j++) {
      dataByBoundary[layoutBoundaries[j]] = results[j + 1];
    }
    for (var j = 0; j < slotEntries.length; j++) {
      final (name, slot) = slotEntries[j];
      final component = results[1 + layoutBoundaries.length + j] as Component;
      scope.slots[name] = _wrapSegment(
        slot.key.isEmpty ? 'slot:$name' : slot.key,
        component,
      );
    }
    var child = _wrapSegment(pageKey, results.first as Component);
    for (var i = boundaries.length - 1; i >= 0; i--) {
      final boundary = boundaries[i];
      if (boundary.template case final template?) {
        child = await template.render(scope, child);
        child = _wrapSegment(boundary.templateKey ?? 'template:$i', child);
      }
      if (boundary.layout case final layout?) {
        child = await layout.render(scope, child, dataByBoundary[i]);
        child = _wrapSegment(boundary.layoutKey ?? 'layout:$i', child);
      }
    }
    return (scope: scope, body: child);
  }

  List<
    ({
      String rel,
      LayoutModule? layout,
      String? layoutKey,
      TemplateModule? template,
      String? templateKey,
    })
  >
  _boundariesOf({
    required List<LayoutModule> layouts,
    required List<String> layoutKeys,
    required List<TemplateModule> templates,
    required List<String> templateKeys,
    required int startLayout,
  }) {
    if (templates.isEmpty) {
      return [
        for (var i = startLayout; i < layouts.length; i++)
          (
            rel: '$i',
            layout: layouts[i],
            layoutKey: i < layoutKeys.length ? layoutKeys[i] : 'layout:$i',
            template: null,
            templateKey: null,
          ),
      ];
    }
    final entries =
        <
          String,
          ({
            String rel,
            LayoutModule? layout,
            String? layoutKey,
            TemplateModule? template,
            String? templateKey,
          })
        >{};
    void put(String key, {LayoutModule? layout, TemplateModule? template}) {
      final rel = key.contains(':') ? key.substring(key.indexOf(':') + 1) : key;
      final existing =
          entries[rel] ??
          (
            rel: rel,
            layout: null,
            layoutKey: null,
            template: null,
            templateKey: null,
          );
      entries[rel] = (
        rel: rel,
        layout: layout ?? existing.layout,
        layoutKey: layout != null ? key : existing.layoutKey,
        template: template ?? existing.template,
        templateKey: template != null ? key : existing.templateKey,
      );
    }

    for (var i = 0; i < layouts.length; i++) {
      put(
        i < layoutKeys.length ? layoutKeys[i] : 'layout:$i',
        layout: layouts[i],
      );
    }
    for (var i = 0; i < templates.length; i++) {
      put(
        i < templateKeys.length ? templateKeys[i] : 'template:$i',
        template: templates[i],
      );
    }
    final list = entries.values.toList();
    int depth(String rel) => rel.isEmpty ? 0 : rel.split('/').length;
    list.sort((a, b) {
      final cmp = depth(a.rel).compareTo(depth(b.rel));
      return cmp != 0 ? cmp : 0;
    });
    if (startLayout > 0) {
      final shared = {
        for (var i = 0; i < startLayout && i < layoutKeys.length; i++)
          layoutKeys[i].contains(':')
              ? layoutKeys[i].substring(layoutKeys[i].indexOf(':') + 1)
              : layoutKeys[i],
      };
      return [
        for (final entry in list)
          if (!shared.contains(entry.rel)) entry,
      ];
    }
    return list;
  }

  Component _wrapSegment(String key, Component child) => Component.fragment([
    RawText('<!--nj:s:$key-->'),
    child,
    RawText('<!--nj:e:$key-->'),
  ]);

  NavRequest? _parseNav(Request request, String method) {
    if (!_JasprNextServer._isGetOrHead(method) ||
        request.headers['x-jasprnext-nav'] != '1') {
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

  Future<ResponsePlan> _navPagePlan(
    PageRouteDef def,
    RequestContext ctx,
    NavRequest nav,
  ) async {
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
    final built = await ctx.run(
      () => _buildSegmentTree(
        ctx: ctx,
        layouts: def.layouts,
        layoutKeys: layoutKeys,
        templates: shared == 0 ? def.templates : const [],
        templateKeys: shared == 0 ? _templateKeysOf(def) : const [],
        slots: def.slots,
        pageKey: pageKey,
        status: null,
        bodyBuilder: (scope) => _loadPage(def, scope),
        startLayout: shared,
      ),
    );
    final bytes = await _renderer.renderFragment(
      wrapWithProviderScope(
        built.body,
        context: ctx,
        overrides: config.riverpodOverrides?.call(ctx) ?? const [],
      ),
      ctx.request,
    );
    final replacements = <Map<String, String>>[];
    if (shared > 0) {
      for (final entry in built.scope.slots.entries) {
        final slotBytes = await _renderer.renderFragment(
          entry.value,
          ctx.request,
        );
        replacements.add({
          'key': 'slot:${entry.key}',
          'html': utf8.decode(slotBytes),
        });
      }
    }
    return RawPlan(
      Response(
        200,
        body: jsonEncode(<String, Object?>{
          'type': 'segment',
          'status': built.scope.status,
          'replace': replaceKey,
          'html': utf8.decode(bytes),
          if (replacements.isNotEmpty) 'replacements': replacements,
          'title': built.scope.meta.title ?? '',
          if (built.scope.meta.description != null)
            'description': built.scope.meta.description,
          'meta': _metaMap(built.scope.meta),
          'locale': built.scope.locale,
          'lang': built.scope.meta.lang ?? built.scope.locale,
          'dir':
              built.scope.meta.dir ?? _i18n?.directionFor(built.scope.locale),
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

  List<String> _layoutKeysOf(PageRouteDef def) =>
      def.layoutKeys.length == def.layouts.length
      ? def.layoutKeys
      : [for (var i = 0; i < def.layouts.length; i++) 'layout:$i'];

  List<String> _rootLayoutKeysOf() =>
      manifest.rootLayoutKeys.length == manifest.rootLayouts.length
      ? manifest.rootLayoutKeys
      : [for (var i = 0; i < manifest.rootLayouts.length; i++) 'layout:$i'];

  List<String> _templateKeysOf(PageRouteDef def) =>
      def.templateKeys.length == def.templates.length
      ? def.templateKeys
      : [for (var i = 0; i < def.templates.length; i++) 'template:$i'];

  List<String> _rootTemplateKeysOf() =>
      manifest.rootTemplateKeys.length == manifest.rootTemplates.length
      ? manifest.rootTemplateKeys
      : [for (var i = 0; i < manifest.rootTemplates.length; i++) 'template:$i'];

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
        unawaited(_loadingHtmlFutures.remove(key));
        _logError(error, stack);
        return '';
      }
    }();
    _loadingHtmlFutures[key] = future;
    return future;
  }

  Future<String> _navAssetsHtml() async {
    if (_loadingModules.isEmpty && _i18n == null && !_devMode) return '';
    final buffer = StringBuffer();
    for (final entry in _loadingModules.entries) {
      final html = await _loadingHtml(entry.value, entry.key);
      if (html.isNotEmpty) {
        buffer.write(
          '<template data-nj-loading="${entry.key}">$html</template>',
        );
      }
    }
    if (_loadingModules.isNotEmpty) {
      buffer.write(
        '<script type="application/json" id="nj-routes">'
        '${jsonEncode([
          for (final r in _navRoutes) {'path': r.pattern, 'loading': r.loading},
        ])}'
        '</script>',
      );
    }
    if (_devMode) {
      buffer.write(
        '<script type="application/json" id="nj-dev">'
        '${jsonEncode({'version': _devVersion})}'
        '</script>',
      );
    }
    final i18n = _i18n;
    if (i18n != null) {
      buffer.write(
        '<script type="application/json" id="nj-i18n">'
        '${jsonEncode({'locales': i18n.config.locales, 'defaultLocale': i18n.config.defaultLocale, 'prefix': i18n.config.localePrefix.name})}'
        '</script>',
      );
    }
    return buffer.toString();
  }

  Future<RenderedContent> _renderDocument(
    RenderScope scope,
    Component body,
  ) async {
    final lang =
        scope.meta.lang ?? (scope.locale.isEmpty ? null : scope.locale);
    final dir =
        scope.meta.dir ??
        (scope.locale.isEmpty ? null : _i18n?.directionFor(scope.locale));
    final pathname = _i18n != null && scope.locale.isNotEmpty
        ? _i18n.localizePath(scope.path, scope.locale)
        : scope.path;
    final routerState = RouteState(
      pathname: pathname,
      search: scope.request.url.hasQuery ? '?${scope.request.url.query}' : '',
      query: scope.query,
      params: scope.params,
      locale: scope.locale,
      lang: lang ?? '',
      dir: dir ?? '',
      title: scope.meta.title,
      description: scope.meta.description,
      meta: _metaMap(scope.meta),
    );
    final appBody = wrapWithProviderScope(
      RouterScope(
        controller: StaticRouterController(routerState),
        state: routerState,
        child: body,
      ),
      context: scope.base,
      overrides: config.riverpodOverrides?.call(scope.base) ?? const [],
    );
    var documentBody = appBody;
    if (config.enableClientRuntime) {
      final assets = await _navAssetsHtml();
      if (assets.isNotEmpty) {
        documentBody = Component.fragment([appBody, RawText(assets)]);
      }
    }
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

  Future<ResponsePlan> _notFoundPlan(
    PageRouteDef? def,
    RequestContext ctx,
  ) async {
    if (def == null && manifest.pagesNotFound != null) {
      return _pagesNotFoundPlan(ctx, allowGlobal: false);
    }
    final module = def != null && def.notFounds.isNotEmpty
        ? def.notFounds.first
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
    final mapped = error is HttpException
        ? error
        : config.errorMapper?.call(error);
    final code = status ?? mapped?.status ?? 500;
    final module = def != null && def.errors.isNotEmpty
        ? def.errors.first
        : manifest.globalError;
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
    final globalBoundary = manifest.globalErrorBoundary;
    if (globalBoundary != null) {
      try {
        return await _renderSegment(
          ctx: ctx,
          pageKey: 'page:global-error',
          status: code,
          layoutsOverride: const [],
          layoutKeysOverride: const [],
          templatesOverride: const [],
          templateKeysOverride: const [],
          bodyBuilder: (scope) => globalBoundary.error(
            ErrorContext(scope: scope, error: error, stackTrace: stack),
          ),
        );
      } catch (globalError, globalStack) {
        _logError(globalError, globalStack);
      }
    }
    final message = mapped != null
        ? mapped.message
        : (config.debug ? '$error\n$stack' : 'Internal Server Error');
    return _plainPlan(code, message, ctx);
  }
}
