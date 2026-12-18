import 'package:blog_example/services/post_repo.dart';
import 'package:jaspr_next/server.dart';

import 'home_view.dart';

/// Loads the latest posts and page metadata, then renders the home view.
Future<Component> loadHomePage(PageContext ctx) async {
  ctx.locals['posts'] = await ctx.get<PostRepo>().latest();
  ctx.meta.title = ctx.t('home.title');
  ctx.meta.description = ctx.t('home.description');
  return const HomeView();
}
