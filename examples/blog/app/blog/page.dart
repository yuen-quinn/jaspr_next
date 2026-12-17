import 'package:jaspr_next/server.dart';

import '../components/post_list.dart';
import '../data.dart';

final page = PageModule(
  load: (ctx) async {
    ctx.locals['posts'] = await ctx.get<PostRepo>().latest();
    ctx.meta.title = ctx.t('blog.title');
    return const PostList();
  },
);
