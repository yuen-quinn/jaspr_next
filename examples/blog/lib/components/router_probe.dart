import 'package:jaspr/dom.dart';
import 'package:jaspr_next/client.dart';

/// Client component exposing the active router state for hydration tests.
@client
class RouterProbe extends StatelessComponent {
  const RouterProbe({super.key});

  @override
  Component build(BuildContext context) {
    final pathname = usePathname(context);
    final query = useSearchParams(context);
    final params = useParams(context);
    return div(
      classes: 'mt-4 text-sm text-slate-500',
      attributes: const {'data-nj-probe': ''},
      [
        span(
          attributes: const {'data-nj-probe-path': ''},
          [Component.text(pathname)],
        ),
        span(
          attributes: const {'data-nj-probe-query': ''},
          [Component.text(query['q'] ?? '')],
        ),
        span(
          attributes: const {'data-nj-probe-param': ''},
          [Component.text(params.values.join(','))],
        ),
      ],
    );
  }
}
