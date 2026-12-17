import 'package:blog_example/data.dart';
import 'package:jaspr_next/server.dart';

JasprNextConfig buildConfig({PostRepo? posts, TodoRepo? todos, String prerenderDir = 'static'}) {
  final postRepo = posts ?? PostRepo.seeded();
  final todoRepo = todos ?? TodoRepo();
  return JasprNextConfig(
    appDir: 'app',
    port: int.tryParse(env('PORT', defaultValue: '8080')) ?? 8080,
    debug: env('JASPR_NEXT_DEBUG', defaultValue: 'true') != 'false',
    webDir: 'web',
    prerenderDir: prerenderDir,
    services: (ctx) => {
      PostRepo: postRepo,
      TodoRepo: todoRepo,
    },
    redirects: [
      RedirectRule(from: '/old-blog', to: '/blog', permanent: true),
    ],
    headers: [
      HeaderRule(source: '/:path*', headers: {'x-powered-by': 'jaspr_next'}),
    ],
  );
}

final config = buildConfig();
