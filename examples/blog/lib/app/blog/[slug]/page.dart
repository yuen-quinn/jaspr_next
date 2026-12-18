import 'package:blog_example/features/blog/blog_post_loader.dart';
import 'package:jaspr_next/server.dart';

final page = PageModule(
  prerender: PrerenderConfig(
    paths: () async => [
      {'slug': 'hello'},
      {'slug': 'actions'},
    ],
    revalidate: const Duration(minutes: 5),
    tags: {'posts'},
  ),
  load: loadBlogPostPage,
);
