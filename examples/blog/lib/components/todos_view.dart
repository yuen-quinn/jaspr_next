import 'package:blog_example/providers.dart';
import 'package:jaspr_next/server.dart';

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
