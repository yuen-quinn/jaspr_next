import 'package:blog_example/services/todo_repo.dart';
import 'package:jaspr_next/server.dart';

import 'todos_view.dart';

/// Loads todos into `ctx.locals` for the provider and renders the todo page.
Future<Component> loadTodosPage(PageContext ctx) async {
  ctx.locals['todos'] = await ctx.get<TodoRepo>().all();
  ctx.meta.title = ctx.t('todos.title');
  return const TodosPageView();
}
