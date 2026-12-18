import 'package:jaspr/dom.dart';
import 'package:jaspr/jaspr.dart';

enum ScriptStrategy { beforeInteractive, afterInteractive, lazyOnload }

/// Next.js-style script tag with a loading strategy.
class Script extends StatelessComponent {
  const Script(
    this.src, {
    super.key,
    this.strategy = ScriptStrategy.afterInteractive,
    this.id,
    this.async = false,
    this.defer,
    this.type,
    this.attributes = const {},
  });

  final String src;
  final ScriptStrategy strategy;
  final String? id;
  final bool async;
  final bool? defer;
  final String? type;
  final Map<String, String> attributes;

  @override
  Component build(BuildContext context) {
    final effectiveDefer =
        defer ?? strategy != ScriptStrategy.beforeInteractive;
    return script(
      src: src,
      async: async,
      defer: effectiveDefer,
      id: id,
      attributes: {
        'data-nj-script-strategy': strategy.name,
        'type': ?type,
        ...attributes,
      },
    );
  }
}
