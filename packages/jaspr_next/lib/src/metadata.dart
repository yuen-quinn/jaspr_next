import 'dart:async';
import 'dart:convert' show jsonEncode;

import 'package:jaspr/dom.dart';

import 'context.dart';

/// Next.js-style page metadata returned from `PageModule.metadata` or
/// `PageModule.generateMetadata`.
class Metadata {
  final String? title;
  final String? description;
  final List<String> keywords;
  final List<IconLink> icons;
  final OpenGraphMetadata? openGraph;
  final TwitterMetadata? twitter;
  final RobotsMetadata? robots;
  final String? manifest;
  final String? themeColor;
  final Map<String, String> other;

  const Metadata({
    this.title,
    this.description,
    this.keywords = const [],
    this.icons = const [],
    this.openGraph,
    this.twitter,
    this.robots,
    this.manifest,
    this.themeColor,
    this.other = const {},
  });

  void apply(PageMeta meta) {
    if (title != null) meta.title = title;
    if (description != null) meta.description = description;
    if (keywords.isNotEmpty) meta.addMeta('keywords', keywords.join(', '));
    if (manifest != null) {
      meta.head.add(link(rel: 'manifest', href: manifest!));
    }
    if (themeColor != null) {
      meta.addMeta('theme-color', themeColor!);
    }
    for (final icon in icons) {
      meta.head.add(
        link(
          rel: icon.rel,
          href: icon.url,
          attributes: {
            if (icon.type != null) 'type': icon.type!,
            if (icon.sizes != null) 'sizes': icon.sizes!,
          },
        ),
      );
    }
    if (openGraph case final og?) {
      if (og.title != null) meta.addMeta('og:title', og.title!);
      if (og.description != null) {
        meta.addMeta('og:description', og.description!);
      }
      if (og.url != null) meta.addMeta('og:url', og.url!);
      if (og.siteName != null) meta.addMeta('og:site_name', og.siteName!);
      if (og.type != null) meta.addMeta('og:type', og.type!);
      for (final image in og.images) {
        meta.addMeta('og:image', image.url);
        if (image.alt != null) meta.addMeta('og:image:alt', image.alt!);
      }
    }
    if (twitter case final twitter?) {
      if (twitter.card != null) meta.addMeta('twitter:card', twitter.card!);
      if (twitter.title != null) meta.addMeta('twitter:title', twitter.title!);
      if (twitter.description != null) {
        meta.addMeta('twitter:description', twitter.description!);
      }
      for (final image in twitter.images) {
        meta.addMeta('twitter:image', image.url);
        if (image.alt != null) meta.addMeta('twitter:image:alt', image.alt!);
      }
    }
    if (robots case final robots?) {
      final values = <String>[
        if (robots.index != null) robots.index! ? 'index' : 'noindex',
        if (robots.follow != null) robots.follow! ? 'follow' : 'nofollow',
      ];
      if (values.isNotEmpty) meta.addMeta('robots', values.join(', '));
    }
    for (final entry in other.entries) {
      meta.addMeta(entry.key, entry.value);
    }
  }
}

class IconLink {
  final String url;
  final String rel;
  final String? type;
  final String? sizes;

  const IconLink(this.url, {this.rel = 'icon', this.type, this.sizes});
}

class OpenGraphImage {
  final String url;
  final String? alt;

  const OpenGraphImage(this.url, {this.alt});
}

class OpenGraphMetadata {
  final String? title;
  final String? description;
  final String? url;
  final String? siteName;
  final String? type;
  final List<OpenGraphImage> images;

  const OpenGraphMetadata({
    this.title,
    this.description,
    this.url,
    this.siteName,
    this.type = 'website',
    this.images = const [],
  });
}

class TwitterMetadata {
  final String? card;
  final String? title;
  final String? description;
  final List<OpenGraphImage> images;

  const TwitterMetadata({
    this.card = 'summary_large_image',
    this.title,
    this.description,
    this.images = const [],
  });
}

class RobotsMetadata {
  final bool? index;
  final bool? follow;

  const RobotsMetadata({this.index, this.follow});
}

/// One entry of a `sitemap.dart` route.
class SitemapEntry {
  final String loc;
  final DateTime? lastModified;
  final String? changeFrequency;
  final double? priority;

  const SitemapEntry(
    this.loc, {
    this.lastModified,
    this.changeFrequency,
    this.priority,
  });
}

/// Next.js-style `sitemap.dart` metadata route module.
class SitemapModule {
  final FutureOr<List<SitemapEntry>> Function() build;
  const SitemapModule(this.build);
}

class RobotsRule {
  final String userAgent;
  final List<String> allow;
  final List<String> disallow;

  const RobotsRule({
    required this.userAgent,
    this.allow = const [],
    this.disallow = const [],
  });
}

class RobotsConfig {
  final List<RobotsRule> rules;
  final String? sitemap;
  final String? host;

  const RobotsConfig({this.rules = const [], this.sitemap, this.host});
}

/// Next.js-style `robots.dart` metadata route module.
class RobotsModule {
  final FutureOr<RobotsConfig> Function() build;
  const RobotsModule(this.build);
}

/// Next.js-style `manifest.dart` metadata route module.
class WebManifestModule {
  final FutureOr<Map<String, Object?>> Function() build;
  const WebManifestModule(this.build);
}

/// A resolved metadata route served by the framework.
class MetadataRouteDef {
  final String path;
  final String contentType;
  final FutureOr<String> Function() build;

  const MetadataRouteDef({
    required this.path,
    required this.contentType,
    required this.build,
  });
}

String renderSitemap(List<SitemapEntry> entries) {
  final out = StringBuffer()
    ..writeln('<?xml version="1.0" encoding="UTF-8"?>')
    ..writeln('<urlset xmlns="http://www.sitemaps.org/schemas/sitemap/0.9">');
  for (final entry in entries) {
    out
      ..writeln('  <url>')
      ..writeln('    <loc>${_escapeXml(entry.loc)}</loc>');
    if (entry.lastModified != null) {
      out.writeln(
        '    <lastmod>${entry.lastModified!.toUtc().toIso8601String()}</lastmod>',
      );
    }
    if (entry.changeFrequency != null) {
      out.writeln(
        '    <changefreq>${_escapeXml(entry.changeFrequency!)}</changefreq>',
      );
    }
    if (entry.priority != null) {
      out.writeln('    <priority>${entry.priority}</priority>');
    }
    out.writeln('  </url>');
  }
  out.writeln('</urlset>');
  return out.toString();
}

String renderRobots(RobotsConfig config) {
  final out = StringBuffer();
  for (final rule in config.rules) {
    out
      ..writeln('User-Agent: ${rule.userAgent}')
      ..writeln('Allow: ${rule.allow.isEmpty ? '/' : rule.allow.join(', ')}');
    if (rule.disallow.isNotEmpty) {
      out.writeln('Disallow: ${rule.disallow.join(', ')}');
    }
  }
  if (config.sitemap != null) out.writeln('Sitemap: ${config.sitemap}');
  if (config.host != null) out.writeln('Host: ${config.host}');
  return out.toString();
}

String renderWebManifest(Map<String, Object?> manifest) => jsonEncode(manifest);

String _escapeXml(String value) => value
    .replaceAll('&', '&amp;')
    .replaceAll('<', '&lt;')
    .replaceAll('>', '&gt;')
    .replaceAll('"', '&quot;')
    .replaceAll("'", '&apos;');
