import 'package:blog_example/.jaspr_next/route_paths.g.dart';
import 'package:blog_example/shared/components/post_list.dart';
import 'package:jaspr_next/server.dart';

/// Presentational home page: hero copy, recent posts and the linker CTA.
class HomeView extends StatelessComponent {
  const HomeView({super.key});

  @override
  Component build(BuildContext context) {
    final ctx = context.watch(requestContextProvider);
    final t = context.watch(translationsProvider);
    return section([
      h1(classes: 'text-3xl font-bold tracking-tight text-slate-900', [
        Component.text('jaspr_next'),
      ]),
      p(classes: 'mt-2 text-slate-600', [
        Component.text(t.t('home.subtitle')),
      ]),
      const PostList(),
      p(classes: 'mt-6 text-sm', [
        Component.text(t.t('home.try')),
        a(classes: 'text-blue-700 hover:underline', href: ctx.localizedPath(RoutePaths.todos), [
          Component.text(t.t('home.actionLink')),
        ]),
        Component.text(t.t('home.period')),
      ]),
    ]);
  }
}
