import 'context.dart';
import 'exceptions.dart';
import 'i18n.dart';
import 'provider_bridge.dart';

/// Maps an application error to an HTTP response status/message.
///
/// Return `null` to fall back to the default 500 handling.
typedef ErrorMapper = HttpException? Function(Object error);

class RedirectRule {
  final String from;
  final String to;
  final int status;

  const RedirectRule({
    required this.from,
    required this.to,
    bool permanent = false,
    int? status,
  }) : status = status ?? (permanent ? 301 : 307);
}

class RewriteRule {
  final String from;
  final String to;
  const RewriteRule({required this.from, required this.to});
}

class HeaderRule {
  final String source;
  final Map<String, String> headers;
  const HeaderRule({required this.source, required this.headers});
}

class JasprNextConfig {
  /// Directory containing the file-system routes (Next.js-style `app/` root),
  /// relative to the project root. Defaults to `lib/app`.
  final String appDir;
  final int port;
  final bool trailingSlash;
  final String webDir;
  final String prerenderDir;
  final bool debug;
  final bool enableClientRuntime;
  final List<RedirectRule> redirects;
  final List<RewriteRule> rewrites;
  final List<HeaderRule> headers;

  /// Request-scoped service container exposed through `ctx.get<T>()`.
  final ServiceFactory? services;

  /// Extra Riverpod overrides added to the request-scoped `ProviderScope`.
  final ProviderOverridesBuilder? riverpodOverrides;

  /// Optional mapper for errors thrown by pages, API routes, actions and middleware.
  final ErrorMapper? errorMapper;

  /// Internationalization configuration. When `null`, locale routing and
  /// translation lookups are disabled.
  final I18nConfig? i18n;

  const JasprNextConfig({
    this.appDir = 'lib/app',
    this.port = 8080,
    this.trailingSlash = false,
    this.webDir = 'web',
    this.prerenderDir = 'static',
    this.debug = false,
    this.enableClientRuntime = true,
    this.redirects = const [],
    this.rewrites = const [],
    this.headers = const [],
    this.services,
    this.riverpodOverrides,
    this.errorMapper,
    this.i18n,
  });
}
