import 'package:next_jaspr/server.dart';

final error = ErrorModule(
  (ctx) => div(classes: 'error', [
    h1([Component.text('Something went wrong')]),
    p([
      Component.text(
        ctx.isProduction ? 'Please try again later.' : '${ctx.error}',
      ),
    ]),
    a([Component.text('Go home')], href: '/'),
  ]),
);
