import 'package:blog_example/services/post_repo.dart';
import 'package:blog_example/shared/components/post_list.dart';
import 'package:jaspr_next/server.dart';

/// Loads the blog index (post rows are stashed in `ctx.locals` for [PostList]).
Future<Component> loadBlogPage(PageContext ctx) async {
  ctx.locals['posts'] = await ctx.get<PostRepo>().latest();
  ctx.meta.title = ctx.t('blog.title');
  return const PostList();
}
