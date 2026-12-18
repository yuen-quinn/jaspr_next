import 'package:jaspr/jaspr.dart';
import 'package:jaspr_riverpod/jaspr_riverpod.dart';
import 'package:jaspr_riverpod/misc.dart' show Override;

import 'context.dart';
import 'i18n.dart';

/// Provider exposing the current request inside the render-time [ProviderScope].
final requestContextProvider = Provider<RequestContext>((ref) {
  throw StateError(
    'requestContextProvider is only available while rendering a jaspr_next page.',
  );
});

/// Locale resolved for the current request.
final localeProvider = Provider<String>(
  (ref) => ref.watch(requestContextProvider).locale,
);

/// Translation lookup for the current request locale.
final translationsProvider = Provider<Translations>(
  (ref) => ref.watch(requestContextProvider).translations,
);

/// Builder for extra Riverpod overrides applied to the request-scoped scope.
typedef ProviderOverridesBuilder = List<Override> Function(RequestContext ctx);

List<Override> _scopedOverrides(
  RequestContext context,
  List<Override> overrides,
) => [requestContextProvider.overrideWithValue(context), ...overrides];

/// Wraps [body] in a request-scoped [ProviderScope].
Component wrapWithProviderScope(
  Component body, {
  required RequestContext context,
  List<Override> overrides = const [],
}) =>
    ProviderScope(overrides: _scopedOverrides(context, overrides), child: body);

/// Creates a standalone [ProviderContainer] bound to [context].
ProviderContainer createRequestProviderContainer(
  RequestContext context, {
  List<Override> overrides = const [],
}) => ProviderContainer(overrides: _scopedOverrides(context, overrides));
