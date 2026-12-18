import 'package:blog_example/services/post_repo.dart';
import 'package:jaspr_next/server.dart';

import 'blog_post_view.dart';

/// Loads one post by slug and maps it to [BlogPostView].
Future<Component> loadBlogPostPage(PageContext ctx) async {
  final slug = ctx.params['slug']!;
  final post = await ctx.get<PostRepo>().bySlug(slug);
  if (post == null) throw NotFound('No post with slug "$slug"');

  ctx.meta.title = post.title;
  ctx.meta.description = post.summary;
  return BlogPostView(post: post);
}
