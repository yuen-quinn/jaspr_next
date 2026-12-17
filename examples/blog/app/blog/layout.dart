import 'package:blog_example/data.dart';
import 'package:next_jaspr/server.dart';

final layout = LayoutModule(
  load: (ctx) async => (await ctx.get<PostRepo>().latest()).length,
  render: (ctx, child, data) => section(classes: 'blog', [
    h2([Component.text('Blog ($data posts)')]),
    child,
  ]),
);
