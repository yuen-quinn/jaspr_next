import 'package:blog_example/models/post.dart';
import 'package:blog_example/models/todo.dart';
import 'package:jaspr_next/server.dart';

/// Providers can reach the current request (services, cookies, ...) through
/// [requestContextProvider], which jaspr_next overrides for every render.
///
/// Page `load` functions await the ORM repositories and stash the rows in
/// `ctx.locals`, so components can still watch synchronous providers.
final postsProvider = Provider<List<Post>>((ref) {
  final ctx = ref.watch(requestContextProvider);
  return (ctx.locals['posts'] as List<Post>?) ?? const [];
});

final todosProvider = Provider<List<Todo>>((ref) {
  final ctx = ref.watch(requestContextProvider);
  return (ctx.locals['todos'] as List<Todo>?) ?? const [];
});
