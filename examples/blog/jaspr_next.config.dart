import 'package:blog_example/services/post_repo.dart';
import 'package:blog_example/services/todo_repo.dart';
import 'package:jaspr_next/server.dart';

import '.jaspr_next/i18n.g.dart';

JasprNextConfig buildConfig({PostRepo? posts, TodoRepo? todos, String prerenderDir = 'static'}) {
  final postRepo = posts ?? PostRepo.seeded();
  final todoRepo = todos ?? TodoRepo();
  return JasprNextConfig(
    appDir: 'lib/app',
    port: int.tryParse(env('PORT', defaultValue: '8080')) ?? 8080,
    debug: env('JASPR_NEXT_DEBUG', defaultValue: 'true') != 'false',
    webDir: 'web',
    prerenderDir: prerenderDir,
    services: (ctx) => {
      PostRepo: postRepo,
      TodoRepo: todoRepo,
    },
    i18n: I18nConfig(
      locales: i18nLocales,
      defaultLocale: 'en',
      messages: i18nMessages,
    ),
    redirects: [
      RedirectRule(from: '/old-blog', to: '/blog', permanent: true),
    ],
    headers: [
      HeaderRule(source: '/:path*', headers: {'x-powered-by': 'jaspr_next'}),
    ],
  );
}

final config = buildConfig();
