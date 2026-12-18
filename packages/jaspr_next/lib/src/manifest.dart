import 'dart:async';

import 'package:jaspr/jaspr.dart';
import 'package:jaspr_next_middleware/jaspr_next_middleware.dart';
import 'package:shelf/shelf.dart';

import 'actions.dart';
import 'context.dart';
import 'metadata.dart';
import 'segment_config.dart';

/// Opt-in route-level rendering cache configuration for a [PageModule].
class RouteCache {
  final Duration? ttl;
  final Set<String> tags;
  const RouteCache({this.ttl, this.tags = const {}});
}

/// Static generation / incremental static regeneration configuration.
typedef PrerenderPaths = FutureOr<List<Map<String, String>>> Function();

class PrerenderConfig {
  final PrerenderPaths? paths;
  final Duration? revalidate;
  final Set<String> tags;

  /// Store only the streaming shell and resolve Suspense boundaries per
  /// request (Partial Prerendering). Requires `JasprNextConfig.streaming`.
  final bool partial;

  const PrerenderConfig({
    this.paths,
    this.revalidate,
    this.tags = const {},
    this.partial = false,
  });
}

class PageModule {
  final PageLoad load;
  final RouteCache? cache;
  final PrerenderConfig? prerender;

  /// Static metadata applied before `load`.
  final Metadata? metadata;

  /// Dynamic metadata generated before `load`.
  final FutureOr<Metadata> Function(PageContext ctx)? generateMetadata;

  /// Next.js `dynamic` route segment config.
  final RouteDynamic dynamic;

  /// Next.js `revalidate` route segment config: default route cache TTL.
  final Duration? revalidate;

  /// Next.js `fetchCache` route segment config.
  final RouteFetchCache fetchCache;

  const PageModule({
    required this.load,
    this.cache,
    this.prerender,
    this.metadata,
    this.generateMetadata,
    this.dynamic = RouteDynamic.auto,
    this.revalidate,
    this.fetchCache = RouteFetchCache.auto,
  });
}

/// Layout data loading, run concurrently with the page and other layouts.
typedef LayoutLoad = FutureOr<Object?> Function(LayoutContext ctx);

/// Builds the layout around [child]. [data] is the value returned by [load].
typedef LayoutRender = FutureOr<Component> Function(
  LayoutContext ctx,
  Component child,
  Object? data,
);

class LayoutModule {
  final LayoutLoad? load;
  final LayoutRender render;
  const LayoutModule({required this.render, this.load});
}

/// Wraps a route segment and remounts on navigation (Next.js `template`).
typedef TemplateRender = FutureOr<Component> Function(
  LayoutContext ctx,
  Component child,
);

class TemplateModule {
  final TemplateRender render;
  const TemplateModule(this.render);
}

class ErrorModule {
  final FutureOr<Component> Function(ErrorContext ctx) error;
  const ErrorModule(this.error);
}

/// Root-level error boundary that renders without layouts (Next.js
/// `global-error`).
class GlobalErrorModule {
  final FutureOr<Component> Function(ErrorContext ctx) error;
  const GlobalErrorModule(this.error);
}

class NotFoundModule {
  final FutureOr<Component> Function(NotFoundContext ctx) notFound;
  const NotFoundModule(this.notFound);
}

class LoadingModule {
  final FutureOr<Component> Function() build;
  const LoadingModule(this.build);
}

/// Fallback content for an unmatched parallel route slot (Next.js `default`).
class DefaultModule {
  final PageLoad load;
  const DefaultModule(this.load);
}

/// Parallel route slot attached to a page segment (Next.js `@slot`).
class SlotModule {
  final PageModule? page;
  final DefaultModule? defaultPage;
  final String key;
  const SlotModule({this.page, this.defaultPage, this.key = ''});
}

typedef PageLoad = FutureOr<Component> Function(PageContext ctx);
typedef ApiFn = FutureOr<Response> Function(ApiRequest req);

class ApiRouteModule {
  final ApiFn? get, post, put, patch, delete, head, options, any;

  const ApiRouteModule({
    this.get,
    this.post,
    this.put,
    this.patch,
    this.delete,
    this.head,
    this.options,
    this.any,
  });

  static final Expando<Map<String, ApiFn>> _methodsCache = Expando();

  Map<String, ApiFn> get methods => _methodsCache[this] ??= {
    'GET': ?get,
    'POST': ?post,
    'PUT': ?put,
    'PATCH': ?patch,
    'DELETE': ?delete,
    'HEAD': ?head,
    'OPTIONS': ?options,
    'ANY': ?any,
  };
}

class PageRouteDef {
  final String path;
  final PageModule page;
  final List<LayoutModule> layouts;
  final List<String> layoutKeys;
  final List<TemplateModule> templates;
  final List<String> templateKeys;
  final List<LoadingModule> loadings;
  final List<String> loadingKeys;
  final Map<String, SlotModule> slots;
  final bool intercepting;
  final String? interceptSource;
  final String pageKey;
  final List<ErrorModule> errors;
  final List<NotFoundModule> notFounds;
  final LoadingModule? loading;
  final String loadingKey;

  const PageRouteDef({
    required this.path,
    required this.page,
    this.layouts = const [],
    this.layoutKeys = const [],
    this.templates = const [],
    this.templateKeys = const [],
    this.loadings = const [],
    this.loadingKeys = const [],
    this.slots = const {},
    this.intercepting = false,
    this.interceptSource,
    this.pageKey = '',
    this.errors = const [],
    this.notFounds = const [],
    this.loading,
    this.loadingKey = '',
  });
}

class ApiRouteDef {
  final String path;
  final ApiRouteModule module;
  const ApiRouteDef({required this.path, required this.module});
}

/// Result returned by a Pages Router data function.
class PagesResult {
  final Map<String, Object?> props;
  final String? redirectLocation;
  final int redirectStatus;
  final bool notFound;
  final Duration? revalidate;

  const PagesResult.props(this.props)
    : redirectLocation = null,
      redirectStatus = 307,
      notFound = false,
      revalidate = null;

  const PagesResult.redirect(this.redirectLocation, {this.redirectStatus = 307})
    : props = const {},
      notFound = false,
      revalidate = null;

  const PagesResult.notFound()
    : props = const {},
      redirectLocation = null,
      redirectStatus = 307,
      notFound = true,
      revalidate = null;
}

typedef PagesDataLoad = FutureOr<PagesResult> Function(ApiRequest ctx);

class PagesStaticPaths {
  final List<Map<String, String>> paths;
  final bool fallback;

  const PagesStaticPaths(this.paths, {this.fallback = false});
}

typedef PagesStaticPathsLoad = FutureOr<PagesStaticPaths> Function();
typedef PagesBuild = FutureOr<Component> Function(
  PageContext ctx,
  Map<String, Object?> props,
);

/// Pages Router page module (`pages/**/*.dart`).
class PagesPageModule {
  final PagesBuild build;
  final PagesDataLoad? getServerSideProps;
  final PagesDataLoad? getStaticProps;
  final PagesStaticPathsLoad? getStaticPaths;
  final PagesDataLoad? getInitialProps;

  const PagesPageModule({
    required this.build,
    this.getServerSideProps,
    this.getStaticProps,
    this.getStaticPaths,
    this.getInitialProps,
  });
}

class PagesAppModule {
  final FutureOr<Component> Function(PageContext ctx, Component page) render;
  const PagesAppModule(this.render);
}

/// Custom Pages Router document shell (`_document.dart`).
class PagesDocumentModule {
  final String? lang;
  final List<Component> head;
  final Map<String, String> htmlAttributes;
  final Map<String, String> bodyAttributes;
  final FutureOr<Component> Function(PageContext ctx, Component body)? wrapBody;

  const PagesDocumentModule({
    this.lang,
    this.head = const [],
    this.htmlAttributes = const {},
    this.bodyAttributes = const {},
    this.wrapBody,
  });
}

class PagesRouteDef {
  final String path;
  final PagesPageModule page;
  const PagesRouteDef({required this.path, required this.page});
}

class RouteManifest {
  final List<PageRouteDef> pages;
  final List<ApiRouteDef> apis;
  final List<ServerAction> actions;
  final MiddlewareModule? middleware;
  final List<LayoutModule> rootLayouts;
  final List<String> rootLayoutKeys;
  final List<TemplateModule> rootTemplates;
  final List<String> rootTemplateKeys;
  final ErrorModule? globalError;
  final GlobalErrorModule? globalErrorBoundary;
  final NotFoundModule? globalNotFound;
  final List<MetadataRouteDef> metadataRoutes;
  final List<PagesRouteDef> pagesRoutes;
  final List<ApiRouteDef> pagesApis;
  final PagesAppModule? pagesApp;
  final PagesPageModule? pagesNotFound;
  final PagesPageModule? pagesError;
  final PagesDocumentModule? pagesDocument;

  const RouteManifest({
    this.pages = const [],
    this.apis = const [],
    this.actions = const [],
    this.middleware,
    this.rootLayouts = const [],
    this.rootLayoutKeys = const [],
    this.rootTemplates = const [],
    this.rootTemplateKeys = const [],
    this.globalError,
    this.globalErrorBoundary,
    this.globalNotFound,
    this.metadataRoutes = const [],
    this.pagesRoutes = const [],
    this.pagesApis = const [],
    this.pagesApp,
    this.pagesNotFound,
    this.pagesError,
    this.pagesDocument,
  });
}
