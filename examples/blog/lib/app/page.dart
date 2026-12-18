import 'package:blog_example/features/home/home_loader.dart';
import 'package:jaspr_next/server.dart';

final page = PageModule(
  cache: const RouteCache(tags: {'posts'}),
  load: loadHomePage,
);
