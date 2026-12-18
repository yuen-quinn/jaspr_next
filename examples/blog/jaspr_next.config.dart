import 'package:blog_example/main.server.options.dart';
import 'package:jaspr_next/server.dart';

import '.jaspr_next/i18n.g.dart';

JasprNextConfig buildConfig({String prerenderDir = 'static'}) {
  return JasprNextConfig(
    appDir: 'lib/app',
    port: int.tryParse(env('PORT', defaultValue: '8080')) ?? 8080,
    debug: env('JASPR_NEXT_DEBUG', defaultValue: 'true') != 'false',
    webDir: 'web',
    prerenderDir: prerenderDir,
    serverOptions: defaultServerOptions,
    i18n: I18nConfig(
      locales: i18nLocales,
      defaultLocale: 'en',
      messages: i18nMessages,
    ),
    redirects: [RedirectRule(from: '/old-blog', to: '/blog', permanent: true)],
    headers: [
      HeaderRule(source: '/:path*', headers: {'x-powered-by': 'jaspr_next'}),
    ],
  );
}

final config = buildConfig();
