import 'package:blog_example/services/todo_repo.dart';
import 'package:jaspr_next/server.dart';

@serverAction
final createTodo = ServerAction('createTodo', (ctx, args) async {
  final title = args.requireString('title');
  final done = args.boolean('done');
  final todo = await ctx.get<TodoRepo>().add(title, done);
  revalidateTag('todos');
  return todo.toJson();
});

@serverAction
final clearTodos = ServerAction('clearTodos', (ctx, args) async {
  final count = await ctx.get<TodoRepo>().clear();
  revalidateTag('todos');
  return count;
});
