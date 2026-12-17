import 'package:next_jaspr/server.dart';

final middleware = MiddlewareModule(
  (request) async {
    final path = request.nextUrl.pathname;
    if (path == '/admin') {
      return NextResponse.redirect('/');
    }
    if (path == '/legacy-blog') {
      final response = NextResponse.rewrite('/blog');
      response.headers.set('x-middleware', 'on');
      return response;
    }

    // Mutations are forwarded to pages, API routes and actions.
    request.headers.set('x-tenant', 'demo');

    final response = NextResponse.next();
    response.headers.set('x-middleware', 'on');
    response.cookies.set('visited', '1', path: '/', httpOnly: true, sameSite: 'lax');
    return response;
  },
  matcher: ['/((?!_nj).*)'],
);
