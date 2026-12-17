import 'package:jaspr_next/server.dart';

final page = PageModule(
  load: (ctx) async {
    ctx.meta.title = 'Boom';
    throw StateError('boom');
  },
);
