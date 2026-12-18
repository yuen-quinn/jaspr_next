import 'package:jaspr/dom.dart';
import 'package:jaspr/jaspr.dart';

typedef ImageLoader = String Function(ImageLoaderArgs args);

class ImageLoaderArgs {
  final String src;
  final int width;
  final int quality;

  const ImageLoaderArgs({
    required this.src,
    required this.width,
    required this.quality,
  });
}

/// Next.js-style image component. The default loader returns [src] unchanged;
/// provide [loader] to generate optimized URLs.
class Image extends StatelessComponent {
  const Image(
    this.src, {
    super.key,
    required this.alt,
    this.width,
    this.height,
    this.sizes,
    this.quality = 75,
    this.priority = false,
    this.fill = false,
    this.classes,
    this.loader,
    this.attributes = const {},
  });

  final String src;
  final String alt;
  final int? width;
  final int? height;
  final String? sizes;
  final int quality;
  final bool priority;
  final bool fill;
  final String? classes;
  final ImageLoader? loader;
  final Map<String, String> attributes;

  static const _widths = [640, 750, 828, 1080, 1200, 1920, 2048];

  String _url({int? width}) {
    final selected = width ?? this.width ?? 0;
    return loader?.call(
          ImageLoaderArgs(src: src, width: selected, quality: quality),
        ) ??
        src;
  }

  @override
  Component build(BuildContext context) {
    final srcSet = sizes == null
        ? null
        : [for (final width in _widths) '${_url(width: width)} ${width}w']
              .join(', ');
    return img(
      src: _url(),
      alt: alt,
      classes: classes,
      attributes: {
        'srcset': ?srcSet,
        'sizes': ?sizes,
        if (width != null) 'width': '$width',
        if (height != null) 'height': '$height',
        'loading': priority ? 'eager' : 'lazy',
        'fetchpriority': priority ? 'high' : 'auto',
        'decoding': 'async',
        if (fill) 'style': 'position:absolute;inset:0;width:100%;height:100%;object-fit:cover',
        ...attributes,
      },
    );
  }
}
