import 'package:blog_example/data/todos.dart';
import 'package:jaspr_next/server.dart';

@serverAction
final createTodo = ServerAction('createTodo', (ctx, args) async {
  final title = args.requireString('title');
  final done = args.boolean('done');
  final todo = await addTodo(title, done);
  revalidateTag('todos');
  return todo.toJson();
});

@serverAction
final clearTodos = ServerAction('clearTodos', (ctx, args) async {
  final count = await clearAllTodos();
  revalidateTag('todos');
  return count;
});
