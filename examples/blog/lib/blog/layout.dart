import 'package:blog_example/data.dart';
import 'package:jaspr_next/server.dart';

final layout = LayoutModule(
  load: (ctx) async => (await ctx.get<PostRepo>().latest()).length,
  render: (ctx, child, data) => section(classes: 'blog', [
    h2([Component.text(ctx.t('blog.postsCount', {'count': data}))]),
    child,
  ]),
);
