import 'package:blog_example/.jaspr_next/route_paths.g.dart';
import 'package:blog_example/components/post_list.dart';
import 'package:blog_example/data/posts.dart';
import 'package:blog_example/models/post.dart';
import 'package:jaspr_next/server.dart';

final page = PageModule(
  cache: const RouteCache(tags: {'posts'}),
  load: (ctx) async {
    final posts = await getPosts();
    ctx.meta.title = ctx.t('home.title');
    ctx.meta.description = ctx.t('home.description');
    return HomePage(posts: posts);
  },
);

class HomePage extends StatelessComponent {
  const HomePage({super.key, required this.posts});

  final List<Post> posts;

  @override
  Component build(BuildContext context) {
    final ctx = context.watch(requestContextProvider);
    final t = context.watch(translationsProvider);
    return section([
      h1(classes: 'text-3xl font-bold tracking-tight text-slate-900', [
        Component.text('jaspr_next'),
      ]),
      p(classes: 'mt-2 text-slate-600', [Component.text(t.t('home.subtitle'))]),
      PostList(posts: posts),
      p(classes: 'mt-6 text-sm', [
        Component.text(t.t('home.try')),
        a(
          classes: 'text-blue-700 hover:underline',
          href: ctx.localizedPath(RoutePaths.todos),
          [Component.text(t.t('home.actionLink'))],
        ),
        Component.text(t.t('home.period')),
      ]),
    ]);
  }
}
