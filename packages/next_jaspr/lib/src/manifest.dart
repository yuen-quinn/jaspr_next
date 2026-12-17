import 'dart:async';

import 'package:jaspr/jaspr.dart';
import 'package:shelf/shelf.dart';

import 'package:next_jaspr_middleware/next_jaspr_middleware.dart';

import 'actions.dart';
import 'context.dart';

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
  const PrerenderConfig({this.paths, this.revalidate, this.tags = const {}});
}

class PageModule {
  final PageLoad load;
  final RouteCache? cache;
  final PrerenderConfig? prerender;
  const PageModule({required this.load, this.cache, this.prerender});
}

/// Layout data loading, run concurrently with the page and other layouts.
typedef LayoutLoad = FutureOr<Object?> Function(LayoutContext ctx);

/// Builds the layout around [child]. [data] is the value returned by [load].
typedef LayoutRender =
    FutureOr<Component> Function(LayoutContext ctx, Component child, Object? data);

class LayoutModule {
  final LayoutLoad? load;
  final LayoutRender render;
  const LayoutModule({required this.render, this.load});
}

class ErrorModule {
  final FutureOr<Component> Function(ErrorContext ctx) error;
  const ErrorModule(this.error);
}

class NotFoundModule {
  final FutureOr<Component> Function(NotFoundContext ctx) notFound;
  const NotFoundModule(this.notFound);
}

class LoadingModule {
  final FutureOr<Component> Function() build;
  const LoadingModule(this.build);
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

  Map<String, ApiFn> get methods => {
    if (get != null) 'GET': get!,
    if (post != null) 'POST': post!,
    if (put != null) 'PUT': put!,
    if (patch != null) 'PATCH': patch!,
    if (delete != null) 'DELETE': delete!,
    if (head != null) 'HEAD': head!,
    if (options != null) 'OPTIONS': options!,
    if (any != null) 'ANY': any!,
  };
}

class PageRouteDef {
  final String path;
  final PageModule page;
  final List<LayoutModule> layouts;
  final List<String> layoutKeys;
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

class RouteManifest {
  final List<PageRouteDef> pages;
  final List<ApiRouteDef> apis;
  final List<ServerAction> actions;
  final MiddlewareModule? middleware;
  final List<LayoutModule> rootLayouts;
  final List<String> rootLayoutKeys;
  final ErrorModule? globalError;
  final NotFoundModule? globalNotFound;

  const RouteManifest({
    this.pages = const [],
    this.apis = const [],
    this.actions = const [],
    this.middleware,
    this.rootLayouts = const [],
    this.rootLayoutKeys = const [],
    this.globalError,
    this.globalNotFound,
  });
}
