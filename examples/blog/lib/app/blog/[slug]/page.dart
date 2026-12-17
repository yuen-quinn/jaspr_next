import 'package:blog_example/.jaspr_next/route_paths.g.dart';
import 'package:blog_example/data.dart';
import 'package:jaspr_next/server.dart';

final page = PageModule(
  prerender: PrerenderConfig(
    paths: () async => [
      {'slug': 'hello'},
      {'slug': 'actions'},
    ],
    revalidate: const Duration(minutes: 5),
    tags: {'posts'},
  ),
  load: (ctx) async {
    final slug = ctx.params['slug']!;
    final post = await ctx.get<PostRepo>().bySlug(slug);
    if (post == null) throw NotFound('No post with slug "$slug"');

    ctx.meta.title = post.title;
    ctx.meta.description = post.summary;
    return article([
      h1([Component.text(post.title)]),
      p([Component.text(post.summary)]),
      p([Component.text(post.body)]),
      p([
        a([Component.text(ctx.t('blog.back'))], href: ctx.localizedPath(RoutePaths.blog)),
      ]),
    ]);
  },
);
