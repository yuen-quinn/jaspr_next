import 'package:jaspr_next/server.dart';

final notFound = NotFoundModule(
  (ctx) => div(classes: 'not-found', [
    h1([Component.text(ctx.t('notFound.title'))]),
    p([
      Component.text(ctx.t('notFound.message', {'path': ctx.path})),
    ]),
    a([
      Component.text(ctx.t('notFound.backHome')),
    ], href: ctx.localizedPath('/')),
  ]),
);
