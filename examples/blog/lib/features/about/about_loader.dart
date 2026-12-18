import 'package:jaspr_next/server.dart';

import 'about_view.dart';

Future<Component> loadAboutPage(PageContext ctx) async {
  ctx.meta.title = ctx.t('about.title');
  return const AboutView();
}
