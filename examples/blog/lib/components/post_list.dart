import 'package:blog_example/providers.dart';
import 'package:next_jaspr/server.dart';

/// Riverpod-powered post list: reads [postsProvider] with `context.watch`.
class PostList extends StatelessComponent {
  const PostList({super.key});

  @override
  Component build(BuildContext context) {
    final posts = context.watch(postsProvider);
    return ul(classes: 'mt-6 space-y-3', [
      for (final post in posts)
        li(
          classes: 'rounded-lg border border-slate-200 bg-white p-4 shadow-sm',
          [
            a(
              classes: 'font-semibold text-blue-700 hover:underline',
              href: '/blog/${post.slug}',
              [Component.text(post.title)],
            ),
            p(classes: 'mt-1 text-sm text-slate-600', [
              Component.text(post.summary),
            ]),
          ],
        ),
    ]);
  }
}
