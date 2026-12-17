import 'package:blog_example/components/post_list.dart';
import 'package:blog_example/data.dart';
import 'package:next_jaspr/server.dart';

import '../.next_jaspr/route_paths.g.dart';

final page = PageModule(
  cache: const RouteCache(tags: {'posts'}),
  load: (ctx) async {
    ctx.locals['posts'] = await ctx.get<PostRepo>().latest();
    ctx.meta.title = 'Home · next_jaspr example';
    ctx.meta.description = 'A file-system routed backend framework for Jaspr.';

    return section([
      h1(classes: 'text-3xl font-bold tracking-tight text-slate-900', [
        Component.text('next_jaspr'),
      ]),
      p(classes: 'mt-2 text-slate-600', [
        Component.text('A Next.js-style backend framework for Dart and Jaspr.'),
      ]),
      const PostList(),
      p(classes: 'mt-6 text-sm', [
        Component.text('Try the '),
        a(classes: 'text-blue-700 hover:underline', href: RoutePaths.todos, [
          Component.text('server action form'),
        ]),
        Component.text('.'),
      ]),
    ]);
  },
);
