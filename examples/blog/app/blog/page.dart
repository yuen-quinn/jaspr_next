import 'package:blog_example/components/post_list.dart';
import 'package:blog_example/data.dart';
import 'package:next_jaspr/server.dart';

final page = PageModule(
  load: (ctx) async {
    ctx.locals['posts'] = await ctx.get<PostRepo>().latest();
    ctx.meta.title = 'Blog';
    return const PostList();
  },
);
