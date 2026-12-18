import 'package:jaspr_next/server.dart';

/// Loader for the error-boundary demo route.
Future<Component> loadBoomPage(PageContext ctx) async {
  ctx.meta.title = 'Boom';
  throw StateError('boom');
}
