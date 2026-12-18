import 'package:jaspr/dom.dart';
import 'package:jaspr/jaspr.dart';

/// Client component demonstrating SSR + hydration with `@client`.
///
/// The initial HTML is rendered on the server and hydrated in the browser by
/// the Jaspr client entrypoint compiled from `lib/main.client.dart`.
@client
class Counter extends StatefulComponent {
  const Counter({super.key, this.initial = 0});

  final int initial;

  @override
  State<Counter> createState() => _CounterState();
}

class _CounterState extends State<Counter> {
  late int count = component.initial;

  @override
  Component build(BuildContext context) {
    return div(
      classes: 'mt-6 inline-flex items-center gap-3 rounded-lg border border-slate-200 bg-white p-2',
      attributes: const {'data-nj-counter': ''},
      [
        button(
          classes: 'h-8 w-8 rounded bg-slate-100 font-semibold text-slate-700 hover:bg-slate-200',
          attributes: const {'type': 'button', 'aria-label': 'decrement'},
          onClick: () => setState(() => count--),
          [const Component.text('-')],
        ),
        span(
          classes: 'min-w-8 text-center font-mono text-lg',
          attributes: const {'data-nj-counter-value': ''},
          [Component.text('$count')],
        ),
        button(
          classes: 'h-8 w-8 rounded bg-slate-100 font-semibold text-slate-700 hover:bg-slate-200',
          attributes: const {'type': 'button', 'aria-label': 'increment'},
          onClick: () => setState(() => count++),
          [const Component.text('+')],
        ),
      ],
    );
  }
}
