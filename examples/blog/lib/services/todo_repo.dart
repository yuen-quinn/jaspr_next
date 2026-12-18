import 'package:blog_example/models/todo.dart';
import 'package:blog_example/services/orm_session.dart';
import 'package:jaspr_next_orm/jaspr_next_orm.dart';

/// Database-backed repository for todos created by server actions.
class TodoRepo {
  const TodoRepo();

  Future<List<Todo>> all() => Todos.all()
      .orderBy((t) => t.createdAt.asc())
      .toList(session: ormSession());

  Future<Todo> add(String title, bool done) => Todos.insert(
    TodoInsert(title: title, done: done),
    session: ormSession(),
  );

  Future<int> clear() =>
      Todos.all().allowAllRows().delete(session: ormSession());
}
