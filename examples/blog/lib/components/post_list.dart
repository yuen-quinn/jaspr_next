import 'package:blog_example/models/post.dart';
import 'package:jaspr_next/server.dart';

/// Shared post list used by the home and blog index pages.
class PostList extends StatelessComponent {
  const PostList({super.key, required this.posts});

  final List<Post> posts;

  @override
  Component build(BuildContext context) {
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
