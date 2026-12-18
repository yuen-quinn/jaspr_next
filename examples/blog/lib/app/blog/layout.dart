import 'package:blog_example/features/blog/blog_layout.dart';
import 'package:jaspr_next/server.dart';

final layout = LayoutModule(
  load: loadBlogLayout,
  render: renderBlogLayout,
);
