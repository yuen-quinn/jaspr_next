import 'package:jaspr/dom.dart';
import 'package:jaspr/jaspr.dart';

/// Next.js `next/font`-style font declaration.
///
/// Add [head] to the document head (or `ctx.meta.head`) and use [className] on
/// the element that should use the font.
class Font {
  final String family;
  final String className;
  final List<Component> head;

  const Font._({
    required this.family,
    required this.className,
    required this.head,
  });

  factory Font.google(
    String family, {
    List<int> weights = const [400, 700],
    bool italic = false,
    String display = 'swap',
    String? className,
  }) {
    final encoded = family.trim().replaceAll(' ', '+');
    final axis = italic
        ? 'ital,wght@${[for (final w in weights) '1,$w'].join(';')}'
        : 'wght@${weights.join(';')}';
    return Font._(
      family: family,
      className:
          className ??
          'font-${family.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]+'), '-')}',
      head: [
        link(
          rel: 'stylesheet',
          href:
              'https://fonts.googleapis.com/css2?family=$encoded:$axis&display=$display',
        ),
      ],
    );
  }

  factory Font.local(
    String family, {
    required List<FontFaceSource> sources,
    String weight = '400',
    String style = 'normal',
    String display = 'swap',
    String? className,
  }) {
    final faces = sources
        .map(
          (face) =>
              "@font-face{font-family:'$family';src:url('${face.url}') format('${face.format}');"
              'font-weight:$weight;font-style:$style;font-display:$display;}',
        )
        .join();
    return Font._(
      family: family,
      className:
          className ??
          'font-${family.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]+'), '-')}',
      head: [
        Component.element(tag: 'style', children: [RawText(faces)]),
      ],
    );
  }
}

class FontFaceSource {
  final String url;
  final String format;

  const FontFaceSource(this.url, {this.format = 'woff2'});
}
