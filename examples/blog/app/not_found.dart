import 'package:next_jaspr/server.dart';

final notFound = NotFoundModule(
  (ctx) => div(classes: 'not-found', [
    h1([Component.text('404')]),
    p([Component.text('No page at ${ctx.path}.')]),
    a([Component.text('Back home')], href: '/'),
  ]),
);
