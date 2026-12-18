import 'package:blog_example/db.dart';
import 'package:blog_example/models/todo.dart';
import 'package:jaspr_next_orm/jaspr_next_orm.dart';

/// Returns all todos, oldest first.
Future<List<Todo>> getTodos() => Todos.all()
    .orderBy((todo) => todo.createdAt.asc())
    .toList(session: ormSession());

/// Inserts a todo and returns the stored row.
Future<Todo> addTodo(String title, bool done) => Todos.insert(
  TodoInsert(title: title, done: done),
  session: ormSession(),
);

/// Deletes every todo and returns the number of removed rows.
Future<int> clearAllTodos() =>
    Todos.all().allowAllRows().delete(session: ormSession());
