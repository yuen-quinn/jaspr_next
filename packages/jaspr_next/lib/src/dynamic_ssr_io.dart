import 'package:jaspr/server.dart';

Component buildServerDynamic(
  Future<Component> Function() loader,
  Component fallback,
) => _ServerDynamic(loader: loader, fallback: fallback);

class _ServerDynamic extends AsyncStatelessComponent {
  const _ServerDynamic({required this.loader, required this.fallback});

  final Future<Component> Function() loader;
  final Component fallback;

  @override
  Future<Component> build(BuildContext context) async {
    try {
      return await loader();
    } catch (_) {
      return fallback;
    }
  }
}
