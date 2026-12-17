import 'package:jaspr_next/server.dart';

final error = ErrorModule(
  (ctx) => div(classes: 'error', [
    h1([Component.text(ctx.t('error.title'))]),
    p([
      Component.text(
        ctx.isProduction ? ctx.t('error.production') : '${ctx.error}',
      ),
    ]),
    a([Component.text(ctx.t('error.home'))], href: ctx.localizedPath('/')),
  ]),
);
