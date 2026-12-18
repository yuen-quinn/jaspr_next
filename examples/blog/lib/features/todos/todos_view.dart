import 'package:blog_example/actions/todos.dart';
import 'package:blog_example/providers.dart';
import 'package:jaspr_next/server.dart';

class TodosPageView extends StatelessComponent {
  const TodosPageView({super.key});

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
            classes:
                'rounded border border-slate-300 px-3 py-1.5 outline-none focus:border-blue-500',
          ),
          input(type: InputType.checkbox, name: 'done'),
          button(
            classes:
                'rounded bg-blue-700 px-3 py-1.5 text-white hover:bg-blue-800',
            [Component.text(t.t('todos.add'))],
          ),
        ],
      ),
      const TodosView(),
    ]);
  }
}

class TodosView extends StatelessComponent {
  const TodosView({super.key});

  @override
  Component build(BuildContext context) {
    final items = context.watch(todosProvider);
    final t = context.watch(translationsProvider);
    if (items.isEmpty) {
      return p(classes: 'mt-4 text-slate-500', [
        Component.text(t.t('todos.empty')),
      ]);
    }
    return ul(classes: 'mt-4 space-y-2', [
      for (final item in items)
        li(
          classes:
              'rounded border border-slate-200 bg-white px-3 py-2 text-slate-800',
          [Component.text('${item.done ? '✓' : '○'} ${item.title}')],
        ),
    ]);
  }
}
