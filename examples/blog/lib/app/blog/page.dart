import 'package:blog_example/components/post_list.dart';
import 'package:blog_example/data/posts.dart';
import 'package:jaspr_next/server.dart';

final page = PageModule(
  load: (ctx) async {
    final posts = await getPosts();
    ctx.meta.title = ctx.t('blog.title');
    return PostList(posts: posts);
  },
);
