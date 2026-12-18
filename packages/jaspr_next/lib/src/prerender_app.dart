import 'dart:io';
import 'dart:typed_data';

import 'package:path/path.dart' as p;
import 'package:shelf/shelf.dart';

import 'config.dart';
import 'handler.dart';
import 'i18n.dart';
import 'manifest.dart';
import 'pattern.dart';
import 'prerender.dart';

/// Relative file path used to store [path] inside the prerender output dir.
String prerenderFileForPath(String path) {
  if (path.isEmpty || path == '/') return 'index.html';
  var clean = path.startsWith('/') ? path.substring(1) : path;
  while (clean.endsWith('/')) {
    clean = clean.substring(0, clean.length - 1);
  }
  return '$clean.html';
}

/// Renders every page configured with [PageModule.prerender] into [outputDir]
/// and writes `_manifest.json`.
Future<int> prerenderApp({
  required JasprNextConfig config,
  required RouteManifest manifest,
  required String outputDir,
  Handler Function(Handler)? wrap,
}) async {
  final baseHandler = createJasprNextHandler(
    config: config,
    manifest: manifest,
    enablePrerender: false,
    staticHandler: (request) async => Response.notFound(''),
  );
  final handler = wrap == null ? baseHandler : wrap(baseHandler);
  final outDir = Directory(outputDir);
  final entries = <PrerenderEntry>[];
  var count = 0;

  final i18n = config.i18n == null ? null : I18nRuntime(config.i18n!);
  final locales = i18n == null
      ? const <String?>[null]
      : i18n.config.localePrefix == LocalePrefix.never
      ? <String?>[i18n.config.defaultLocale]
      : [for (final locale in i18n.config.locales) locale];
  for (final def in manifest.pages) {
    final prerender = def.page.prerender;
    if (prerender == null) continue;
    final pattern = PathPattern(def.path);
    final List<Map<String, String>> paramSets = prerender.paths != null
        ? await Future.sync(prerender.paths!)
        : pattern.isStatic
        ? const [{}]
        : throw StateError(
            'Page ${def.path} enables prerender but is dynamic; '
            'provide PrerenderConfig(paths: ...).',
          );
    for (final locale in locales) {
      for (final params in paramSets) {
        final canonicalPath = pattern.build(params);
        final concretePath = i18n == null || locale == null
            ? canonicalPath
            : i18n.localizePath(canonicalPath, locale);
        final partial = prerender.partial && config.streaming;
        final response = await handler(
          Request(
            'GET',
            Uri.parse('http://localhost$concretePath'),
            headers: {if (partial) 'x-jasprnext-ppr-capture': '1'},
          ),
        );
        final builder = BytesBuilder(copy: false);
        await for (final chunk in response.read()) {
          builder.add(chunk);
        }
        final bytes = builder.takeBytes();
        if (response.statusCode < 200 || response.statusCode >= 300) {
          throw StateError(
            'Prerender of $concretePath failed with status ${response.statusCode}.',
          );
        }
        final file = prerenderFileForPath(concretePath);
        final target = File(p.join(outDir.path, file));
        await target.parent.create(recursive: true);
        await target.writeAsBytes(bytes, flush: true);
        entries.add(
          PrerenderEntry(
            path: concretePath,
            file: file,
            pattern: def.path,
            revalidate: prerender.revalidate,
            tags: prerender.tags,
            generatedAt: DateTime.now().toUtc(),
            locale: locale,
            partial: partial,
          ),
        );
        count++;
      }
    }
  }
  // Pages Router static generation (`getStaticPaths` + `getStaticProps`).
  for (final def in manifest.pagesRoutes) {
    final loadPaths = def.page.getStaticPaths;
    if (loadPaths == null) continue;
    final paths = await Future.sync(loadPaths);
    final pattern = PathPattern(def.path);
    for (final params in paths.paths) {
      final concretePath = pattern.build(params);
      final response = await handler(
        Request('GET', Uri.parse('http://localhost$concretePath')),
      );
      final builder = BytesBuilder(copy: false);
      await for (final chunk in response.read()) {
        builder.add(chunk);
      }
      final bytes = builder.takeBytes();
      if (response.statusCode < 200 || response.statusCode >= 300) {
        throw StateError(
          'Pages prerender of $concretePath failed with status ${response.statusCode}.',
        );
      }
      final file = prerenderFileForPath(concretePath);
      final target = File(p.join(outDir.path, file));
      await target.parent.create(recursive: true);
      await target.writeAsBytes(bytes, flush: true);
      entries.add(
        PrerenderEntry(
          path: concretePath,
          file: file,
          pattern: def.path,
          tags: const {'pages'},
          generatedAt: DateTime.now().toUtc(),
        ),
      );
      count++;
    }
  }
  if (entries.isNotEmpty) {
    await outDir.create(recursive: true);
    await writePrerenderManifest(outDir, entries);
  }
  stdout.writeln('[jaspr_next] Prerendered $count page(s) -> $outputDir');
  return count;
}
