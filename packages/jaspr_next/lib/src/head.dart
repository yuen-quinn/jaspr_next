import 'package:jaspr/server.dart'
    show BuildContext, Component, Document, StatelessComponent;

/// Next.js `next/head`-style component for injecting title/meta from a page.
class Head extends StatelessComponent {
  const Head({
    super.key,
    this.title,
    this.meta = const {},
    this.children = const [],
  });

  final String? title;
  final Map<String, String> meta;
  final List<Component> children;

  @override
  Component build(BuildContext context) =>
      Document.head(title: title, meta: meta, children: children);
}
