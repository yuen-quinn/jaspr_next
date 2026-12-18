import 'dart:async';

import 'package:jaspr/jaspr.dart';

/// Current route snapshot exposed to client components.
class RouteState {
  final String pathname;
  final String search;
  final Map<String, String> query;
  final Map<String, String> params;
  final List<String> segments;
  final String locale;
  final String lang;
  final String dir;
  final String? title;
  final String? description;
  final Map<String, String> meta;

  const RouteState({
    required this.pathname,
    this.search = '',
    this.query = const {},
    this.params = const {},
    this.segments = const [],
    this.locale = '',
    this.lang = '',
    this.dir = '',
    this.title,
    this.description,
    this.meta = const {},
  });

  String get canonicalPath {
    if (locale.isEmpty) return pathname;
    final segments = pathname.split('/').where((s) => s.isNotEmpty).toList();
    if (segments.isNotEmpty && segments.first == locale) {
      return segments.length == 1 ? '/' : '/${segments.skip(1).join('/')}';
    }
    return pathname;
  }
}

/// Base router controller API shared by server SSR and the browser runtime.
abstract class RouterController extends ChangeNotifier {
  RouteState get state;

  Future<void> navigate(
    String href, {
    bool replace = false,
    bool scroll = true,
  });
  Future<void> refresh();
  Future<void> reset();
  void back();
  void forward();
  Future<void> prefetch(String href);
  Future<Object?> invokeAction(String name, Map<String, dynamic> args);
}

/// Read-only controller used while rendering on the server.
class StaticRouterController extends RouterController {
  StaticRouterController(this.state);

  @override
  final RouteState state;

  @override
  Future<void> navigate(
    String href, {
    bool replace = false,
    bool scroll = true,
  }) async {}

  @override
  Future<void> refresh() async {}

  @override
  Future<void> reset() async {}

  @override
  void back() {}

  @override
  void forward() {}

  @override
  Future<void> prefetch(String href) async {}

  @override
  Future<Object?> invokeAction(String name, Map<String, dynamic> args) =>
      Future.error(
        UnsupportedError('Server actions are only available in the browser.'),
      );
}

/// Provides the active [RouterController] and [RouteState] to client components.
class RouterScope extends InheritedComponent {
  const RouterScope({
    required this.controller,
    required this.state,
    required super.child,
    super.key,
  });

  final RouterController controller;
  final RouteState state;

  static RouterScope of(BuildContext context) {
    final scope = context.dependOnInheritedComponentOfExactType<RouterScope>();
    if (scope != null) return scope;
    // Hydrated @client slots can be mounted outside the inherited-element map
    // in some Jaspr 0.24 beta paths; fall back to an explicit ancestor lookup.
    RouterScope? found;
    InheritedElement? foundElement;
    context.visitAncestorElements((element) {
      if (element is InheritedElement && element.component is RouterScope) {
        foundElement = element;
        found = element.component as RouterScope;
        return false;
      }
      return true;
    });
    if (found != null && foundElement != null) {
      context.dependOnInheritedElement(foundElement!);
      return found!;
    }
    throw StateError(
      'RouterScope not found. Start the app with runJasprNextClient().',
    );
  }

  @override
  bool updateShouldNotify(RouterScope oldComponent) =>
      !identical(state, oldComponent.state) ||
      !identical(controller, oldComponent.controller);
}

/// Returns the active router controller.
RouterController useRouter(BuildContext context) =>
    RouterScope.of(context).controller;

/// Returns the current pathname.
String usePathname(BuildContext context) =>
    RouterScope.of(context).state.pathname;

/// Returns the current query parameters.
Map<String, String> useSearchParams(BuildContext context) =>
    RouterScope.of(context).state.query;

/// Returns the matched dynamic route parameters.
Map<String, String> useParams(BuildContext context) =>
    RouterScope.of(context).state.params;

/// Returns the layout segments currently mounted for the active route.
List<String> useSelectedLayoutSegments(BuildContext context) {
  final scope = RouterScope.of(context);
  return [
    for (final key in scope.state.segments)
      if (key.startsWith('layout:')) key.substring('layout:'.length),
  ];
}

/// Returns the innermost selected layout segment, if any.
String? useSelectedLayoutSegment(BuildContext context) {
  final segments = useSelectedLayoutSegments(context);
  return segments.isEmpty ? null : segments.last;
}

/// Builds a component with access to the active router (Pages Router `withRouter`).
class WithRouter extends StatelessComponent {
  const WithRouter(this.builder, {super.key});

  final Component Function(BuildContext context, RouterController router)
  builder;

  @override
  Component build(BuildContext context) => builder(context, useRouter(context));
}

/// Creates a [WithRouter] wrapper.
Component withRouter(
  Component Function(BuildContext context, RouterController router) builder,
) => WithRouter(builder);
