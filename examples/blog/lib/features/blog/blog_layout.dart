import 'package:blog_example/services/post_repo.dart';
import 'package:jaspr_next/server.dart';

/// Loads the post count shown in the blog layout.
Future<Object?> loadBlogLayout(LayoutContext ctx) async =>
    (await ctx.get<PostRepo>().latest()).length;

/// Renders the blog layout wrapper around blog pages.
Component renderBlogLayout(LayoutContext ctx, Component child, Object? data) =>
    section(classes: 'blog', [
      h2([Component.text(ctx.t('blog.postsCount', {'count': data}))]),
      child,
    ]);
