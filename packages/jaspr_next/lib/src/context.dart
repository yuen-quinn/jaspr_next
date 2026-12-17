import 'dart:async';
import 'dart:convert';

import 'package:jaspr/jaspr.dart' show Component;
import 'package:jaspr_next_middleware/jaspr_next_middleware.dart';
import 'package:shelf/shelf.dart';

import 'exceptions.dart';
import 'i18n.dart';

/// Metadata collected while a page and its layouts run.
class PageMeta {
  String? title;
  String? description;
  String? lang;
  String? dir;
  final Map<String, String> meta = {};
  final List<Component> head = [];

  void addMeta(String name, String content) => meta[name] = content;
}

typedef ServiceFactory = Map<Type, Object?> Function(RequestContext ctx);

/// Request-scoped state shared by middleware, pages, API handlers and actions.
///
/// Extends [NextRequest] from `jaspr_next_middleware`, so middleware and
/// pages/API routes operate on the same mutable request state.
class RequestContext extends NextRequest {
  RequestContext({
    required Request request,
    required String path,
    ServiceFactory? services,
    bool debug = false,
    this.i18nRuntime,
  }) : super(
         request,
         path: path,
         services: services == null ? null : ((req) => services(req as RequestContext)),
         debug: debug,
       );

  /// Internationalization runtime, when `JasprNextConfig.i18n` is configured.
  final I18nRuntime? i18nRuntime;

  @override
  String get locale => super.locale ?? i18nRuntime?.config.defaultLocale ?? '';

  @override
  set locale(String? value) => super.locale = value;

  I18nConfig? get i18n => i18nRuntime?.config;
  String get defaultLocale => i18nRuntime?.config.defaultLocale ?? '';
  List<String> get locales => i18nRuntime?.config.locales ?? const [];

  /// Translation lookup for the current locale.
  Translations get translations =>
      i18nRuntime?.translationsFor(locale, debug: debug) ??
      const Translations(locale: '', defaultLocale: '');

  /// Shorthand for `translations.t`.
  String t(String key, [Map<String, Object?> params = const {}]) =>
      translations.t(key, params);

  /// Builds a path prefixed for the current (or given) locale.
  String localizedPath(String path, {String? locale}) {
    final runtime = i18nRuntime;
    if (runtime == null) return path;
    return runtime.localizePath(path, locale ?? this.locale);
  }

  /// Link that switches the current page to [targetLocale].
  ///
  /// Always goes through the locale switch endpoint so the locale cookie is
  /// updated. Linking directly to an unprefixed default-locale URL (asNeeded)
  /// would otherwise be redirected back by locale detection using the stale
  /// cookie from the previous locale.
  String localeSwitchUrl(String targetLocale) {
    final runtime = i18nRuntime;
    if (runtime == null) return path;
    final query = uri.hasQuery ? '?${uri.query}' : '';
    final canonical = runtime.stripLocaleFromPath(path);
    final next = Uri.encodeQueryComponent('$canonical$query');
    return '/_nj/locale/$targetLocale?next=$next';
  }
}

class ApiRequest extends RequestContext {
  ApiRequest(
    Request request, {
    required String path,
    ServiceFactory? services,
    bool debug = false,
    Uri? url,
    I18nRuntime? i18nRuntime,
  }) : super(
         request: request,
         path: path,
         services: services,
         debug: debug,
         i18nRuntime: i18nRuntime,
       ) {
    if (url != null) nextUrl = NextURL.fromUri(url);
  }

  /// Decodes the request body as a JSON object.
  Future<Map<String, dynamic>> json() async {
    final text = await request.readAsString();
    if (text.trim().isEmpty) return {};
    try {
      final decoded = jsonDecode(text);
      if (decoded is Map<String, dynamic>) return decoded;
      if (decoded is Map) return decoded.cast<String, dynamic>();
      throw const BadRequest('Expected a JSON object body');
    } on HttpException {
      rethrow;
    } catch (_) {
      throw const BadRequest('Invalid JSON body');
    }
  }

  /// Decodes an `application/x-www-form-urlencoded` body.
  Future<Map<String, String>> form() async {
    final text = await request.readAsString();
    if (text.trim().isEmpty) return {};
    try {
      return Uri.splitQueryString(text);
    } catch (_) {
      throw const BadRequest('Invalid form body');
    }
  }

  Future<String> text() => request.readAsString();
}

class _RenderState {
  final PageMeta meta = PageMeta();
  int status = 200;
  final Map<String, String> headers = {};
  final List<String> cookies = [];
}

/// Output state for a single render attempt (page + layout chain, error page or
/// not-found page). Each attempt gets a fresh scope.
class RenderScope extends RequestContext {
  RenderScope(RequestContext base) : this._(base, _RenderState());

  RenderScope._(this.base, this._state)
    : super(
        request: base.request,
        path: base.path,
        debug: base.debug,
        i18nRuntime: base.i18nRuntime,
      );

  final RequestContext base;
  final _RenderState _state;

  @override
  String get locale => base.locale;

  @override
  set locale(String? value) => base.locale = value;

  PageMeta get meta => _state.meta;
  int get status => _state.status;
  set status(int value) => _state.status = value;
  bool get isProduction => !debug;

  @override
  Map<String, String> get responseHeaders => _state.headers;
  @override
  List<String> get setCookies => _state.cookies;
  @override
  Request get request => base.request;
  @override
  set request(Request value) => base.request = value;
  @override
  String get path => base.path;
  @override
  set path(String value) => base.path = value;
  @override
  NextURL get nextUrl => base.nextUrl;
  @override
  set nextUrl(NextURL value) => base.nextUrl = value;
  @override
  NextHeaders get headers => base.headers;
  @override
  RequestCookies get cookies => base.cookies;
  @override
  Map<String, String> get query => base.query;
  @override
  void replaceQuery(Uri uri) => base.replaceQuery(uri);
  @override
  List<String> queryAll(String name) => base.queryAll(name);
  @override
  Map<String, String> get params => base.params;
  @override
  set params(Map<String, String> value) => base.params = value;
  @override
  Map<String, Object?> get locals => base.locals;
  @override
  T get<T>() => base.get<T>();
  @override
  Future<T> memo<T>(String key, Future<T> Function() compute) => base.memo(key, compute);
}

/// Context passed to `error.dart`.
class ErrorContext extends RenderScope {
  ErrorContext({
    required RenderScope scope,
    required this.error,
    required this.stackTrace,
  }) : scope = scope,
       super._(scope.base, scope._state);

  final RenderScope scope;
  final Object error;
  final StackTrace stackTrace;
}

/// Context passed to `not_found.dart`.
class NotFoundContext extends RenderScope {
  NotFoundContext(RenderScope scope)
    : scope = scope,
      super._(scope.base, scope._state);

  final RenderScope scope;
}

typedef PageContext = RenderScope;
typedef LayoutContext = RenderScope;
typedef MiddlewareContext = RequestContext;
