import 'package:jaspr_next/server.dart';

final page = PageModule(
  prerender: const PrerenderConfig(),
  load: (ctx) async {
    ctx.meta.title = ctx.t('about.title');
    return const AboutPage();
  },
);

class AboutPage extends StatelessComponent {
  const AboutPage({super.key});

  @override
  Component build(BuildContext context) {
    final t = context.watch(translationsProvider);
    return div([
      h1(classes: 'text-3xl font-bold tracking-tight text-slate-900', [
        Component.text(t.t('about.title')),
      ]),
      p(classes: 'mt-3 text-slate-600', [Component.text(t.t('about.body'))]),
    ]);
  }
}
