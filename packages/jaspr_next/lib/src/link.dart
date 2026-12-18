import 'package:jaspr/dom.dart';
import 'package:jaspr/jaspr.dart';

/// Next.js-style `<Link>` that opts into Jaspr client soft navigation.
///
/// The rendered anchor is intercepted by the Jaspr client router. When
/// JavaScript is unavailable it behaves as a normal link.
class Link extends StatelessComponent {
  const Link(
    this.href, {
    super.key,
    this.children = const [],
    this.classes,
    this.prefetch = true,
    this.replace = false,
    this.scroll = true,
    this.reload = false,
    this.target,
    this.attributes = const {},
  });

  final String href;
  final List<Component> children;
  final String? classes;
  final bool prefetch;
  final bool replace;
  final bool scroll;
  final bool reload;
  final String? target;
  final Map<String, String> attributes;

  @override
  Component build(BuildContext context) {
    return a(
      href: href,
      classes: classes,
      attributes: {
        'target': ?target,
        if (reload) 'data-nj-reload': '',
        if (!reload) 'data-nj-link': '',
        if (!prefetch) 'data-nj-prefetch': 'false',
        if (replace) 'data-nj-replace': '',
        if (!scroll) 'data-nj-scroll': 'false',
        ...attributes,
      },
      children,
    );
  }
}
