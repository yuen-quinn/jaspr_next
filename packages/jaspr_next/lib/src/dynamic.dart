import 'package:jaspr/jaspr.dart';

import 'dynamic_ssr_stub.dart'
    if (dart.library.io) 'dynamic_ssr_io.dart'
    as server_rendering;

/// Next.js `next/dynamic`-style lazy component.
class Dynamic extends StatelessComponent {
  const Dynamic({
    super.key,
    required this.loader,
    this.loading,
    this.ssr = true,
  });

  final Future<Component> Function() loader;
  final Component? loading;
  final bool ssr;

  @override
  Component build(BuildContext context) {
    final fallback = loading ?? const Component.fragment([]);
    if (!ssr) return fallback;
    if (context.binding.isClient) {
      return _ClientDynamic(loader: loader, fallback: fallback);
    }
    return server_rendering.buildServerDynamic(loader, fallback);
  }
}

class _ClientDynamic extends StatefulComponent {
  const _ClientDynamic({required this.loader, required this.fallback});

  final Future<Component> Function() loader;
  final Component fallback;

  @override
  State<_ClientDynamic> createState() => _ClientDynamicState();
}

class _ClientDynamicState extends State<_ClientDynamic> {
  late final Future<Component> _future;

  @override
  void initState() {
    super.initState();
    _future = component.loader();
  }

  @override
  Component build(BuildContext context) {
    return FutureBuilder<Component>(
      future: _future,
      builder: (context, snapshot) =>
          snapshot.hasData ? snapshot.data! : component.fallback,
    );
  }
}
