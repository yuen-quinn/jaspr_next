import 'package:jaspr_next/server.dart';

final page = PageModule(
  prerender: const PrerenderConfig(),
  load: (ctx) async {
    ctx.meta.title = ctx.t('about.title');
    return div([
      h1(classes: 'text-3xl font-bold tracking-tight text-slate-900', [
        Component.text(ctx.t('about.title')),
      ]),
      p(classes: 'mt-3 text-slate-600', [
        Component.text(ctx.t('about.body')),
      ]),
    ]);
  },
);
