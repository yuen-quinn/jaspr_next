import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:jaspr/dom.dart' show RawText;
import 'package:jaspr/jaspr.dart' show Component;
import 'package:jaspr/server.dart' show Document;
import 'package:jaspr_next_middleware/jaspr_next_middleware.dart';
import 'package:path/path.dart' as pkg_path;
import 'package:shelf/shelf.dart';
import 'package:shelf/shelf_io.dart' as shelf_io;
import 'package:shelf_static/shelf_static.dart';

import 'actions.dart';
import 'api_response.dart';
import 'cache.dart';
import 'client_runtime.dart';
import 'config.dart';
import 'context.dart';
import 'exceptions.dart';
import 'i18n.dart';
import 'manifest.dart';
import 'metadata.dart';
import 'pattern.dart';
import 'prerender.dart';
import 'provider_bridge.dart';
import 'renderer.dart';
import 'response_plan.dart';
import 'router_api.dart';
import 'segment_config.dart';
import 'suspense.dart';

export 'response_plan.dart';

part 'handler_http.dart';
part 'handler_middleware.dart';
part 'handler_render.dart';

const _jsonHeaders = {'content-type': 'application/json; charset=utf-8'};
final _clientJsBytes = utf8.encode(clientRuntimeJs);

/// Creates the shelf [Handler] that serves a jaspr_next application.
Handler createJasprNextHandler({
  required JasprNextConfig config,
  required RouteManifest manifest,
  String? webDir,
  Handler? staticHandler,
  JasprRenderer? renderer,
  bool enablePrerender = true,
}) => _JasprNextServer(
  config,
  manifest,
  webDir: webDir,
  staticHandler: staticHandler,
  renderer: renderer,
  enablePrerender: enablePrerender,
).handle;

/// Starts the HTTP server for a jaspr_next application.
Future<HttpServer> runJasprNext({
  required JasprNextConfig config,
  required RouteManifest manifest,
  int? port,
  String? webDir,
}) async {
  final resolvedPort =
      port ?? int.tryParse(Platform.environment['PORT'] ?? '') ?? config.port;
  final resolvedWebDir =
      webDir ?? Platform.environment['JASPR_NEXT_WEB_DIR'] ?? config.webDir;
  final server = await shelf_io.serve(
    createJasprNextHandler(
      config: config,
      manifest: manifest,
      webDir: resolvedWebDir,
    ),
    InternetAddress.anyIPv4,
    resolvedPort,
  );
  stdout.writeln('[jaspr_next] Serving at http://localhost:${server.port}');
  return server;
}

class _RouteEntry {
  final String path;
  final PathPattern pattern;
  final int index;
  final PageRouteDef? page;
  final ApiRouteDef? api;
  late final Map<String, ApiFn> methods = api?.module.methods ?? const {};

  _RouteEntry(this.path, this.index, {this.page, this.api})
    : pattern = PathPattern(path);

  bool get intercepting => page?.intercepting ?? false;
}

class _CompiledRule<T> {
  final T rule;
  final PathPattern pattern;
  _CompiledRule(this.rule, String source) : pattern = PathPattern(source);
}

class _PagesEntry {
  final String path;
  final PathPattern pattern;
  final int index;
  final PagesRouteDef? page;
  final ApiRouteDef? api;

  _PagesEntry(this.path, this.index, {this.page, this.api})
    : pattern = PathPattern(path);
}

class _JasprNextServer {
  final JasprNextConfig config;
  final RouteManifest manifest;
  final JasprRenderer _renderer;
  final Handler? _staticHandler;
  final String _webDir;
  final List<_RouteEntry> _entries;
  final List<_RouteEntry> _dynamicEntries = [];
  final Map<String, _RouteEntry> _staticRoutes = {};
  final Map<String, ServerAction> _actions;
  final List<_CompiledRule<RedirectRule>> _redirects;
  final List<_CompiledRule<RewriteRule>> _rewrites;
  final List<_CompiledRule<HeaderRule>> _headers;
  final MiddlewareMatcherSet? _middlewareMatchers;
  final I18nRuntime? _i18n;
  final Map<String, MetadataRouteDef> _metadataRoutes;
  final bool _devMode;
  final String _devVersion = DateTime.now().microsecondsSinceEpoch.toString();
  final List<_PagesEntry> _pagesEntries;
  final List<_PagesEntry> _pagesDynamicEntries = [];
  final Map<String, _PagesEntry> _pagesStaticRoutes = {};

  PrerenderStore? _prerenderStore;
  final Set<String> _regenerating = {};
  final Map<String, LoadingModule> _loadingModules = {};
  final Map<String, Future<String>> _loadingHtmlFutures = {};
  final List<({String pattern, String? loading})> _navRoutes = [];

  _JasprNextServer(
    this.config,
    this.manifest, {
    String? webDir,
    Handler? staticHandler,
    JasprRenderer? renderer,
    bool enablePrerender = true,
  }) : _renderer = renderer ?? JasprRenderer(options: config.serverOptions),
       _webDir = webDir ?? config.webDir,
       _staticHandler =
           staticHandler ?? _createStaticHandler(webDir ?? config.webDir),
       _entries = _compileEntries(manifest),
       _actions = _compileActions(manifest.actions),
       _redirects = [
         for (final r in config.redirects) _CompiledRule(r, r.from),
       ],
       _rewrites = [for (final r in config.rewrites) _CompiledRule(r, r.from)],
       _headers = [for (final r in config.headers) _CompiledRule(r, r.source)],
       _i18n = config.i18n == null ? null : I18nRuntime(config.i18n!),
       _middlewareMatchers = manifest.middleware == null
           ? null
           : MiddlewareMatcherSet.fromModule(manifest.middleware!),
       _metadataRoutes = {
         for (final route in manifest.metadataRoutes) route.path: route,
       },
       _devMode =
           config.devReload || Platform.environment['JASPR_NEXT_DEV'] == '1',
       _pagesEntries = _compilePagesEntries(manifest) {
    for (final entry in _entries) {
      if (entry.pattern.isStatic) {
        _staticRoutes.putIfAbsent(
          PathPattern.joinPath(PathPattern.splitPath(entry.path)),
          () => entry,
        );
      } else {
        _dynamicEntries.add(entry);
      }
      final page = entry.page;
      if (page == null) continue;
      String? loadingKey;
      final loadings = page.loadings.isNotEmpty
          ? page.loadings
          : [if (page.loading != null) page.loading!];
      final loadingKeys = page.loadingKeys.length == loadings.length
          ? page.loadingKeys
          : [
              for (var i = 0; i < loadings.length; i++)
                'loading:${page.path}:$i',
            ];
      for (var i = 0; i < loadings.length; i++) {
        _loadingModules[loadingKeys[i]] = loadings[i];
      }
      if (page.loading != null) {
        loadingKey = page.loadingKey.isEmpty
            ? 'loading:${page.path}'
            : page.loadingKey;
        _loadingModules.putIfAbsent(loadingKey, () => page.loading!);
      } else if (loadingKeys.isNotEmpty) {
        loadingKey = loadingKeys.last;
      }
      _navRoutes.add((pattern: entry.path, loading: loadingKey));
    }
    for (final entry in _pagesEntries) {
      if (entry.pattern.isStatic) {
        _pagesStaticRoutes.putIfAbsent(entry.path, () => entry);
      } else {
        _pagesDynamicEntries.add(entry);
      }
    }
    if (enablePrerender) {
      _prerenderStore = PrerenderStore.open(
        Platform.environment['JASPR_NEXT_PRERENDER_DIR'] ?? config.prerenderDir,
      );
    }
  }

  static Handler? _createStaticHandler(String webDir) =>
      Directory(webDir).existsSync()
      ? createStaticHandler(webDir, defaultDocument: 'index.html')
      : null;

  static List<_RouteEntry> _compileEntries(RouteManifest manifest) {
    final entries =
        [
          for (var i = 0; i < manifest.pages.length; i++)
            _RouteEntry(manifest.pages[i].path, i, page: manifest.pages[i]),
          for (var i = 0; i < manifest.apis.length; i++)
            _RouteEntry(
              manifest.apis[i].path,
              manifest.pages.length + i,
              api: manifest.apis[i],
            ),
        ]..sort((a, b) {
          final cmp = PathPattern.compareSpecificity(a.pattern, b.pattern);
          if (cmp != 0) return cmp;
          if (a.intercepting != b.intercepting) return a.intercepting ? 1 : -1;
          return a.index.compareTo(b.index);
        });
    return entries;
  }

  HttpException? _mapError(Object error) =>
      error is HttpException ? error : config.errorMapper?.call(error);

  static List<_PagesEntry> _compilePagesEntries(RouteManifest manifest) {
    final entries =
        [
          for (var i = 0; i < manifest.pagesRoutes.length; i++)
            _PagesEntry(
              manifest.pagesRoutes[i].path,
              i,
              page: manifest.pagesRoutes[i],
            ),
          for (var i = 0; i < manifest.pagesApis.length; i++)
            _PagesEntry(
              manifest.pagesApis[i].path,
              manifest.pagesRoutes.length + i,
              api: manifest.pagesApis[i],
            ),
        ]..sort((a, b) {
          final cmp = PathPattern.compareSpecificity(a.pattern, b.pattern);
          return cmp != 0 ? cmp : a.index.compareTo(b.index);
        });
    return entries;
  }

  static Map<String, ServerAction> _compileActions(List<ServerAction> actions) {
    final result = <String, ServerAction>{};
    for (final action in actions) {
      if (result.containsKey(action.name)) {
        throw ArgumentError('Duplicate server action name "${action.name}".');
      }
      result[action.name] = action;
    }
    return result;
  }

  Future<Response> handle(Request request) async {
    try {
      final method = request.method.toUpperCase();
      final segments = _segmentsOf(request.url);
      final configSegments =
          _i18n?.splitLocaleSegments(segments).segments ?? segments;
      final configHeaders = _matchConfigHeaders(configSegments);
      final plan = await _buildPlan(request, method, segments);
      final response = _materialize(plan, configHeaders);
      final ctx = plan.ctx;
      if (ctx != null && ctx.hasAfterCallbacks) {
        unawaited(ctx.runAfterCallbacks());
      }
      if (method != 'HEAD') return response;
      final length = response.headers['content-length'];
      return response.change(
        body: const <int>[],
        headers: {'content-length': ?length},
      );
    } catch (error, stack) {
      final mapped = _mapError(error);
      if (mapped != null) {
        return Response(
          mapped.status,
          body: _plainHtml(
            mapped.status,
            _statusTitle(mapped.status),
            mapped.message,
          ),
          headers: {'content-type': 'text/html; charset=utf-8'},
        );
      }
      _logError(error, stack);
      final message = config.debug ? '$error\n$stack' : 'Internal Server Error';
      return Response(
        500,
        body: _plainHtml(500, 'Internal Server Error', message),
        headers: {'content-type': 'text/html; charset=utf-8'},
      );
    }
  }

  static List<String> _segmentsOf(Uri uri) {
    final raw = uri.pathSegments;
    return raw.any((s) => s.isEmpty)
        ? [
            for (final s in raw)
              if (s.isNotEmpty) s,
          ]
        : raw;
  }

  static bool _isGetOrHead(String method) =>
      method == 'GET' || method == 'HEAD';

  // Planning pipeline: normalize -> locale -> rules -> middleware -> prerender
  // -> static -> /_nj -> dispatch.
  Future<ResponsePlan> _buildPlan(
    Request request,
    String method,
    List<String> segments,
  ) async {
    final originalSegments = segments;
    final originalPath = PathPattern.joinPath(originalSegments);
    final nav = _parseNav(request, method);
    var path = originalPath;
    final rawPath = request.url.path;
    final trailing = rawPath.length > 1 && rawPath.endsWith('/');
    if (path != '/') {
      if (!config.trailingSlash && trailing) {
        return RedirectPlan(308, _withQuery(request, path), null);
      }
      if (config.trailingSlash && !trailing && !_looksLikeFile(path)) {
        return RedirectPlan(308, _withQuery(request, '$path/'), null);
      }
    }

    final i18n = _i18n;
    String? explicitLocale;
    var hadLocalePrefix = false;
    String? detectedLocale;
    if (i18n != null) {
      final split = i18n.splitLocaleSegments(segments);
      explicitLocale = split.locale;
      hadLocalePrefix = explicitLocale != null;
      segments = split.segments;
      final cookieLocale = _cookieValue(request, i18n.config.cookieName);
      String? refererLocale;
      if (segments.isNotEmpty && segments.first == '_nj') {
        final referer = request.headers['referer'];
        if (referer != null) {
          final refUri = Uri.tryParse(referer);
          if (refUri != null) {
            final refSegments = PathPattern.splitPath(refUri.path);
            refererLocale = i18n.splitLocaleSegments(refSegments).locale;
          }
        }
      }
      detectedLocale =
          explicitLocale ??
          refererLocale ??
          i18n.detectLocale(
            cookieLocale: cookieLocale,
            acceptLanguage: request.headers['accept-language'],
          );
    }
    path = i18n == null ? originalPath : PathPattern.joinPath(segments);

    for (final entry in _redirects) {
      final params = entry.pattern.match(segments);
      if (params != null) {
        var target = entry.pattern.substitute(entry.rule.to, params);
        if (i18n != null && detectedLocale != null && _isLocalPath(target)) {
          target = i18n.localizePath(target, detectedLocale);
        }
        return RedirectPlan(entry.rule.status, target, null);
      }
    }
    for (var hop = 0; hop < 5; hop++) {
      var rewritten = false;
      for (final entry in _rewrites) {
        final params = entry.pattern.match(segments);
        if (params == null) continue;
        final target = entry.pattern.substitute(entry.rule.to, params);
        segments = PathPattern.splitPath(Uri.tryParse(target)?.path ?? target);
        path = PathPattern.joinPath(segments);
        rewritten = true;
        break;
      }
      if (!rewritten) break;
    }

    final requestedUri = request.requestedUri;
    final ctx = ApiRequest(
      request,
      path: path,
      services: config.services,
      debug: config.debug,
      url: requestedUri.path == path
          ? requestedUri
          : requestedUri.replace(path: path),
      i18nRuntime: i18n,
    );
    if (i18n != null && detectedLocale != null) ctx.locale = detectedLocale;

    final middleware = manifest.middleware;
    if (middleware != null && (_middlewareMatchers?.matches(ctx) ?? true)) {
      try {
        final result = await _runMiddleware(middleware, ctx, path, segments);
        if (result.plan != null) return result.plan!;
        path = result.path;
        segments = result.segments;
      } on Redirect catch (redirect) {
        return RedirectPlan(redirect.status, redirect.location, ctx);
      } catch (error, stack) {
        final mapped = _mapError(error);
        if (mapped != null) {
          return _plainPlan(mapped.status, mapped.message, ctx);
        }
        _logError(error, stack);
        return _plainPlan(
          500,
          config.debug ? '$error\n$stack' : 'Internal Server Error',
          ctx,
        );
      }
    }

    if (_metadataRoutes[path] case final metadata?) {
      if (hadLocalePrefix) return _notFoundPlan(null, ctx);
      if (!_isGetOrHead(method)) {
        return RawPlan(Response(405, headers: {'allow': 'GET, HEAD'}), ctx);
      }
      try {
        final body = await metadata.build();
        return RawPlan(
          Response(
            200,
            body: body,
            headers: {'content-type': metadata.contentType},
          ),
          ctx,
        );
      } catch (error, stack) {
        _logError(error, stack);
        return _plainPlan(
          500,
          config.debug ? '$error' : 'Internal Server Error',
          ctx,
        );
      }
    }

    if (i18n != null && _isGetOrHead(method)) {
      final isInternal =
          originalSegments.isNotEmpty && originalSegments.first == '_nj';
      final isApi = _matchesApi(segments);
      final isStatic =
          _staticHandler != null &&
          originalPath != '/' &&
          _staticCandidateExists(originalSegments);
      if (!isInternal && !isApi && !isStatic) {
        final locale = ctx.locale;
        final target = i18n.canonicalRedirectTarget(
          hadPrefix: hadLocalePrefix,
          explicitLocale: explicitLocale ?? '',
          detectedLocale: locale,
          canonicalPath: path,
          query: request.url.hasQuery ? request.url.query : '',
        );
        if (hadLocalePrefix && explicitLocale != null) {
          _rememberLocaleCookie(ctx, i18n, explicitLocale, request);
        }
        if (target != null) {
          if (!hadLocalePrefix && i18n.config.localeDetection) {
            ctx.setHeader('vary', 'Accept-Language, Cookie');
          }
          return RedirectPlan(308, target, ctx);
        }
      }
    }
    if (i18n != null &&
        hadLocalePrefix &&
        explicitLocale != null &&
        ctx.locale == explicitLocale) {
      _rememberLocaleCookie(ctx, i18n, explicitLocale, request);
    }

    final store = _prerenderStore;
    if (store != null &&
        _isGetOrHead(method) &&
        request.headers['x-jasprnext-nav'] != '1') {
      final lookupPath = i18n == null
          ? path
          : i18n.localizePath(path, ctx.locale);
      final entry = store.lookup(lookupPath);
      if (entry != null) {
        final canonicalEntryPath = i18n == null
            ? entry.path
            : i18n.stripLocaleFromPath(entry.path);
        final stale =
            (entry.revalidate != null &&
                entry.isStale(DateTime.now().toUtc())) ||
            isPrerenderInvalidated(
              entry.path,
              entry.generatedAt,
              tags: entry.tags,
            ) ||
            (canonicalEntryPath != entry.path &&
                isPrerenderInvalidated(
                  canonicalEntryPath,
                  entry.generatedAt,
                  tags: entry.tags,
                ));
        try {
          final bytes = await store.readBody(entry);
          if (entry.partial && config.streaming) {
            final pageDef = _entries
                .where(
                  (route) => route.page != null && route.path == entry.pattern,
                )
                .firstOrNull
                ?.page;
            if (pageDef != null) {
              return await _partialPrerenderPlan(
                entry,
                pageDef,
                ctx,
                bytes,
                stale,
              );
            }
          }
          if (stale) _regeneratePrerender(entry);
          return RawPlan(
            Response(
              200,
              body: bytes,
              headers: {
                'content-type': 'text/html; charset=utf-8',
                'x-jasprnext-prerender': stale ? 'STALE' : 'HIT',
              },
            ),
            ctx,
          );
        } catch (error, stack) {
          _logError(error, stack);
        }
      }
    }

    if (_staticHandler != null &&
        originalPath != '/' &&
        _isGetOrHead(method) &&
        _staticCandidateExists(originalSegments)) {
      final staticResponse = await _staticHandler(request);
      if (staticResponse.statusCode != 404) return RawPlan(staticResponse, ctx);
    }

    if (!hadLocalePrefix && segments.length >= 2 && segments[0] == '_nj') {
      if (segments.length == 2 && segments[1] == 'client.js') {
        if (!_isGetOrHead(method)) {
          return RawPlan(Response(405, headers: {'allow': 'GET, HEAD'}), ctx);
        }
        return RawPlan(
          Response(
            200,
            body: _clientJsBytes,
            headers: {
              'content-type': 'application/javascript; charset=utf-8',
              'cache-control': 'public, max-age=3600',
            },
          ),
          ctx,
        );
      }
      if (_devMode &&
          segments.length == 3 &&
          segments[1] == 'dev' &&
          segments[2] == 'version') {
        if (!_isGetOrHead(method)) {
          return RawPlan(Response(405, headers: {'allow': 'GET, HEAD'}), ctx);
        }
        return RawPlan(
          Response(
            200,
            body: jsonEncode({'version': _devVersion}),
            headers: {..._jsonHeaders, 'cache-control': 'no-store'},
          ),
          ctx,
        );
      }
      if (segments.length == 3 && segments[1] == 'locale' && i18n != null) {
        if (!_isGetOrHead(method)) {
          return RawPlan(Response(405, headers: {'allow': 'GET, HEAD'}), ctx);
        }
        return _localeSwitchPlan(segments[2], request, ctx, i18n);
      }
      if (segments.length == 3 && segments[1] == 'action') {
        if (method != 'POST') {
          return RawPlan(Response(405, headers: {'allow': 'POST'}), ctx);
        }
        return _actionPlan(request, segments[2], ctx);
      }
    }

    var matched = _staticRoutes[path];
    Map<String, String>? appParams;
    final from = request.headers['x-jasprnext-from'];
    if (nav != null && from != null && from.isNotEmpty) {
      final canonicalFrom = i18n == null
          ? from
          : i18n.stripLocaleFromPath(from);
      final normalizedFrom = PathPattern.joinPath(
        PathPattern.splitPath(canonicalFrom),
      );
      for (final entry in _entries) {
        final page = entry.page;
        if (page?.interceptSource == null) continue;
        final params = entry.pattern.match(segments);
        if (params == null) continue;
        if (page!.interceptSource == normalizedFrom) {
          matched = entry;
          appParams = params;
          break;
        }
      }
    }
    if (matched == null) {
      for (final entry in _dynamicEntries) {
        appParams = entry.pattern.match(segments);
        if (appParams != null) {
          matched = entry;
          break;
        }
      }
    }
    if (matched == null) {
      final pagesMatch = _matchPagesRoute(path, segments);
      if (pagesMatch == null) return _notFoundPlan(null, ctx);
      ctx.params.addAll(pagesMatch.params);
      final pagesApi = pagesMatch.entry.api;
      if (pagesApi != null) {
        return _dispatchApi(
          pagesApi.module,
          ctx,
          hadLocalePrefix: hadLocalePrefix,
        );
      }
      return _pagesPagePlan(pagesMatch.entry.page!, ctx);
    }
    if (appParams != null) ctx.params.addAll(appParams);
    final api = matched.api;
    if (api != null) {
      return _dispatchApi(api.module, ctx, hadLocalePrefix: hadLocalePrefix);
    }
    if (method != 'GET' && method != 'HEAD') {
      return RawPlan(Response(405, headers: {'allow': 'GET, HEAD'}), ctx);
    }
    return _pagePlan(matched.page!, ctx, nav);
  }

  List<String> _allowedApiMethods(Map<String, ApiFn> methods) {
    final allowed = methods.keys.where((k) => k != 'ANY').toSet();
    if (allowed.contains('GET')) allowed.add('HEAD');
    if (allowed.isNotEmpty) allowed.add('OPTIONS');
    return allowed.toList()..sort();
  }

  Future<ResponsePlan> _dispatchApi(
    ApiRouteModule module,
    ApiRequest ctx, {
    required bool hadLocalePrefix,
  }) async {
    if (hadLocalePrefix) return _notFoundPlan(null, ctx);
    final method = ctx.method;
    final methods = module.methods;
    var handler = methods[method] ?? methods['ANY'];
    if (handler == null && method == 'HEAD') {
      handler = methods['GET'];
    }
    if (handler != null) return _apiPlan(handler, ctx);
    final allowed = _allowedApiMethods(methods);
    if (method == 'OPTIONS' && allowed.isNotEmpty) {
      return RawPlan(
        Response(204, headers: {'allow': allowed.join(', ')}),
        ctx,
      );
    }
    return RawPlan(Response(405, headers: {'allow': allowed.join(', ')}), ctx);
  }

  ({_PagesEntry entry, Map<String, String> params})? _matchPagesRoute(
    String path,
    List<String> segments,
  ) {
    final staticEntry = _pagesStaticRoutes[path];
    if (staticEntry != null) return (entry: staticEntry, params: const {});
    for (final entry in _pagesDynamicEntries) {
      final params = entry.pattern.match(segments);
      if (params != null) return (entry: entry, params: params);
    }
    return null;
  }

  bool _matchesApi(List<String> segments) {
    for (final entry in _entries) {
      if (entry.api != null && entry.pattern.matches(segments)) return true;
    }
    return false;
  }

  static bool _isLocalPath(String target) =>
      target.startsWith('/') && !target.startsWith('//');

  String? _cookieValue(Request request, String name) {
    final header = request.headers['cookie'];
    if (header == null || header.isEmpty) return null;
    for (final part in header.split(';')) {
      final index = part.indexOf('=');
      if (index <= 0) continue;
      if (part.substring(0, index).trim() == name) {
        final raw = part.substring(index + 1).trim();
        try {
          return Uri.decodeComponent(raw);
        } catch (_) {
          return raw;
        }
      }
    }
    return null;
  }

  void _rememberLocaleCookie(
    RequestContext ctx,
    I18nRuntime i18n,
    String locale,
    Request request,
  ) {
    if (_cookieValue(request, i18n.config.cookieName) == locale) return;
    ctx.setCookie(i18n.config.cookieName, locale, path: '/', sameSite: 'lax');
  }

  ResponsePlan _localeSwitchPlan(
    String rawLocale,
    Request request,
    ApiRequest ctx,
    I18nRuntime i18n,
  ) {
    final locale = i18n.matchLocale(rawLocale);
    if (locale == null) {
      return _plainPlan(404, 'Unknown locale "$rawLocale".', ctx);
    }
    final requested = request.url.queryParameters['next'];
    final fallback = _safeReferer(request);
    var next = requested != null && requested.isNotEmpty ? requested : fallback;
    if (!_isLocalPath(next)) next = '/';
    final queryIndex = next.indexOf('?');
    final pathPart = queryIndex < 0 ? next : next.substring(0, queryIndex);
    final suffix = queryIndex < 0 ? '' : next.substring(queryIndex);
    final canonical = i18n.stripLocaleFromPath(pathPart);
    final target = '${i18n.localizePath(canonical, locale)}$suffix';
    ctx.setCookie(i18n.config.cookieName, locale, path: '/', sameSite: 'lax');
    return RedirectPlan(303, target, ctx);
  }

  // Cheap pre-check so non-asset requests (API/pages) skip shelf_static's file probing.
  bool _staticCandidateExists(List<String> segments) {
    if (segments.isEmpty || segments.contains('..')) return true;
    final candidate = pkg_path.joinAll([_webDir, ...segments]);
    return FileSystemEntity.typeSync(candidate) !=
        FileSystemEntityType.notFound;
  }
}
