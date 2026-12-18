import 'package:blog_example/data/todos.dart';
import 'package:blog_example/models/todo.dart';
import 'package:jaspr_next/server.dart';

import 'actions.dart';

final page = PageModule(
  load: (ctx) async {
    final todos = await getTodos();
    ctx.meta.title = ctx.t('todos.title');
    return TodosPage(todos: todos);
  },
);

class TodosPage extends StatelessComponent {
  const TodosPage({super.key, required this.todos});

  final List<Todo> todos;

  @override
  Component build(BuildContext context) {
    final t = context.watch(translationsProvider);
    return section([
      h1(classes: 'text-3xl font-bold tracking-tight text-slate-900', [
        Component.text(t.t('todos.title')),
      ]),
      form(
        action: actionUrl(createTodo),
        method: FormMethod.post,
        classes: 'mt-4 flex flex-wrap items-center gap-3',
        [
          input(
            type: InputType.text,
            name: 'title',
            value: '',
            classes: 'rounded border border-slate-300 px-3 py-1.5 outline-none focus:border-blue-500',
          ),
          input(type: InputType.checkbox, name: 'done'),
          button(
            classes:
                'rounded bg-blue-700 px-3 py-1.5 text-white hover:bg-blue-800',
            [Component.text(t.t('todos.add'))],
          ),
        ],
      ),
      if (todos.isEmpty)
        p(classes: 'mt-4 text-slate-500', [Component.text(t.t('todos.empty'))])
      else
        ul(classes: 'mt-4 space-y-2', [
          for (final todo in todos)
            li(
              classes: 'rounded border border-slate-200 bg-white px-3 py-2 text-slate-800',
              [Component.text('${todo.done ? '✓' : '○'} ${todo.title}')],
            ),
        ]),
    ]);
  }
}
