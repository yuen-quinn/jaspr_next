import 'package:jaspr/jaspr.dart';
import 'package:jaspr_riverpod/jaspr_riverpod.dart';
import 'package:jaspr_riverpod/misc.dart' show Override;

import 'context.dart';

/// Provider exposing the current request inside the render-time [ProviderScope].
final requestContextProvider = Provider<RequestContext>((ref) {
  throw StateError('requestContextProvider is only available while rendering a next_jaspr page.');
});

/// Builder for extra Riverpod overrides applied to the request-scoped scope.
typedef ProviderOverridesBuilder = List<Override> Function(RequestContext ctx);

List<Override> _scopedOverrides(RequestContext context, List<Override> overrides) => [
  requestContextProvider.overrideWithValue(context),
  ...overrides,
];

/// Wraps [body] in a request-scoped [ProviderScope].
Component wrapWithProviderScope(
  Component body, {
  required RequestContext context,
  List<Override> overrides = const [],
}) => ProviderScope(overrides: _scopedOverrides(context, overrides), child: body);

/// Creates a standalone [ProviderContainer] bound to [context].
ProviderContainer createRequestProviderContainer(
  RequestContext context, {
  List<Override> overrides = const [],
}) => ProviderContainer(overrides: _scopedOverrides(context, overrides));
