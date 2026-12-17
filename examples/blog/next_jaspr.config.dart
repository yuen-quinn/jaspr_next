import 'package:blog_example/data.dart';
import 'package:next_jaspr/server.dart';

NextJasprConfig buildConfig({PostRepo? posts, TodoRepo? todos, String prerenderDir = 'static'}) {
  final postRepo = posts ?? PostRepo.seeded();
  final todoRepo = todos ?? TodoRepo();
  return NextJasprConfig(
    appDir: 'app',
    port: 8080,
    debug: true,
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
      HeaderRule(source: '/:path*', headers: {'x-powered-by': 'next_jaspr'}),
    ],
  );
}

final config = buildConfig();
