import 'package:blog_example/components/post_list.dart';
import 'package:blog_example/data.dart';
import 'package:jaspr_next/server.dart';

final page = PageModule(
  load: (ctx) async {
    ctx.locals['posts'] = await ctx.get<PostRepo>().latest();
    ctx.meta.title = ctx.t('blog.title');
    return const PostList();
  },
);
