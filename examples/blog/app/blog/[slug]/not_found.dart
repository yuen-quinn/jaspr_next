import 'package:next_jaspr/server.dart';

final notFound = NotFoundModule(
  (ctx) => div(classes: 'not-found', [
    h1([Component.text('Post not found')]),
    p([Component.text('No article at ${ctx.path}.')]),
    a([Component.text('Back to the blog')], href: '/blog'),
  ]),
);
