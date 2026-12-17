import 'package:blog_example/.jaspr_next/route_paths.g.dart';
import 'package:blog_example/components/post_list.dart';
import 'package:blog_example/data.dart';
import 'package:jaspr_next/server.dart';

final page = PageModule(
  cache: const RouteCache(tags: {'posts'}),
  load: (ctx) async {
    ctx.locals['posts'] = await ctx.get<PostRepo>().latest();
    ctx.meta.title = ctx.t('home.title');
    ctx.meta.description = ctx.t('home.description');

    return section([
      h1(classes: 'text-3xl font-bold tracking-tight text-slate-900', [
        Component.text('jaspr_next'),
      ]),
      p(classes: 'mt-2 text-slate-600', [
        Component.text(ctx.t('home.subtitle')),
      ]),
      const PostList(),
      p(classes: 'mt-6 text-sm', [
        Component.text(ctx.t('home.try')),
        a(classes: 'text-blue-700 hover:underline', href: ctx.localizedPath(RoutePaths.todos), [
          Component.text(ctx.t('home.actionLink')),
        ]),
        Component.text(ctx.t('home.period')),
      ]),
    ]);
  },
);
