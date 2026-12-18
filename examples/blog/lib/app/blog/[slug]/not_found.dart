import 'package:jaspr_next/server.dart';

final notFound = NotFoundModule(
  (ctx) => div(classes: 'not-found', [
    h1([Component.text(ctx.t('postNotFound.title'))]),
    p([
      Component.text(ctx.t('postNotFound.message', {'path': ctx.path})),
    ]),
    a([
      Component.text(ctx.t('postNotFound.back')),
    ], href: ctx.localizedPath('/blog')),
  ]),
);
