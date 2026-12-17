import 'package:blog_example/actions/todos.dart';
import 'package:blog_example/components/todos_view.dart';
import 'package:blog_example/data.dart';
import 'package:next_jaspr/server.dart';

final page = PageModule(
  load: (ctx) async {
    ctx.locals['todos'] = await ctx.get<TodoRepo>().all();
    ctx.meta.title = 'Todos';
    return section([
      h1(classes: 'text-3xl font-bold tracking-tight text-slate-900', [
        Component.text('Todos'),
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
            classes:
                'rounded border border-slate-300 px-3 py-1.5 outline-none focus:border-blue-500',
          ),
          input(type: InputType.checkbox, name: 'done'),
          button(
            classes:
                'rounded bg-blue-700 px-3 py-1.5 text-white hover:bg-blue-800',
            [Component.text('Add todo')],
          ),
        ],
      ),
      const TodosView(),
    ]);
  },
);
