import 'package:blog_example/.jaspr_next/route_paths.g.dart';
import 'package:blog_example/components/router_probe.dart';
import 'package:blog_example/data/posts.dart';
import 'package:blog_example/models/post.dart';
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
    final post = await getPostBySlug(slug);
    if (post == null) throw NotFound('No post with slug "$slug"');
    ctx.meta.title = post.title;
    ctx.meta.description = post.summary;
    return BlogPostPage(post: post);
  },
);

class BlogPostPage extends StatelessComponent {
  const BlogPostPage({super.key, required this.post});

  final Post post;

  @override
  Component build(BuildContext context) {
    final ctx = context.watch(requestContextProvider);
    final t = context.watch(translationsProvider);
    return article([
      h1([Component.text(post.title)]),
      p([Component.text(post.summary)]),
      p([Component.text(post.body)]),
      p([
        a([
          Component.text(t.t('blog.back')),
        ], href: ctx.localizedPath(RoutePaths.blog)),
      ]),
      const RouterProbe(),
    ]);
  }
}
