import 'package:next_jaspr/server.dart';

final page = PageModule(
  prerender: const PrerenderConfig(),
  load: (ctx) async {
    ctx.meta.title = 'About';
    return div([
      h1(classes: 'text-3xl font-bold tracking-tight text-slate-900', [
        Component.text('About'),
      ]),
      p(classes: 'mt-3 text-slate-600', [
        Component.text(
          'This page lives in a route group, so it renders at /about.',
        ),
      ]),
    ]);
  },
);
