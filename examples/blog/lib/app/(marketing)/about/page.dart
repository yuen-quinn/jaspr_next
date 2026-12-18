import 'package:blog_example/features/about/about_loader.dart';
import 'package:jaspr_next/server.dart';

final page = PageModule(
  prerender: const PrerenderConfig(),
  load: loadAboutPage,
);
