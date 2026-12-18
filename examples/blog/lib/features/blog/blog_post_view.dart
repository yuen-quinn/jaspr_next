import 'package:blog_example/.jaspr_next/route_paths.g.dart';
import 'package:blog_example/models/post.dart';
import 'package:jaspr_next/server.dart';

class BlogPostView extends StatelessComponent {
  const BlogPostView({super.key, required this.post});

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
        a([Component.text(t.t('blog.back'))], href: ctx.localizedPath(RoutePaths.blog)),
      ]),
    ]);
  }
}
