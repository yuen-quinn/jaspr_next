import 'package:blog_example/data.dart';
import 'package:next_jaspr/server.dart';

import '../../../.next_jaspr/route_paths.g.dart';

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
        a([Component.text('← Back to blog')], href: RoutePaths.blog),
      ]),
    ]);
  },
);
