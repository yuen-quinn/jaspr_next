import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:path/path.dart' as p;

/// One prerendered page recorded in `_manifest.json`.
class PrerenderEntry {
  final String path;
  final String file;
  final String pattern;
  final Duration? revalidate;
  final Set<String> tags;
  final String? locale;
  final bool partial;
  DateTime generatedAt;

  PrerenderEntry({
    required this.path,
    required this.file,
    required this.pattern,
    required this.generatedAt,
    this.revalidate,
    this.tags = const {},
    this.locale,
    this.partial = false,
  });

  bool isStale(DateTime now) {
    final interval = revalidate;
    return interval != null && !now.isBefore(generatedAt.add(interval));
  }

  Map<String, Object?> toJson() => {
    'path': path,
    'file': file,
    'pattern': pattern,
    'revalidateMs': revalidate?.inMilliseconds,
    'tags': tags.toList()..sort(),
    'generatedAt': generatedAt.toUtc().toIso8601String(),
    if (locale != null) 'locale': locale,
    if (partial) 'partial': true,
  };

  factory PrerenderEntry.fromJson(Map<String, dynamic> json) {
    final revalidateMs = json['revalidateMs'];
    final rawTags = json['tags'];
    return PrerenderEntry(
      path: json['path'] as String,
      file: json['file'] as String,
      pattern: json['pattern'] as String,
      revalidate: revalidateMs == null
          ? null
          : Duration(milliseconds: (revalidateMs as num).toInt()),
      tags: rawTags is List ? {for (final tag in rawTags) '$tag'} : const {},
      generatedAt: DateTime.parse(json['generatedAt'] as String).toUtc(),
      locale: json['locale'] as String?,
      partial: json['partial'] == true,
    );
  }
}

var _manifestTempSeq = 0;

/// Writes `_manifest.json` atomically (temporary file + rename).
Future<void> writePrerenderManifest(
  Directory dir,
  Iterable<PrerenderEntry> entries,
) async {
  await dir.create(recursive: true);
  final payload = jsonEncode({
    'entries': [for (final entry in entries) entry.toJson()],
  });
  final target = p.join(dir.path, '_manifest.json');
  final temporary = File('$target.tmp.${_manifestTempSeq++}');
  await temporary.writeAsString(payload, flush: true);
  await temporary.rename(target);
}

final Map<String, DateTime> _invalidatedPaths = {};
final Map<String, DateTime> _invalidatedTags = {};

/// Marks prerendered pages at [path] and below as stale (on-demand ISR).
void markPrerenderPathInvalidated(String path) =>
    _invalidatedPaths[_normalizePrerenderPath(path)] = DateTime.now().toUtc();

/// Marks prerendered pages carrying [tag] as stale (on-demand ISR).
void markPrerenderTagInvalidated(String tag) =>
    _invalidatedTags[tag] = DateTime.now().toUtc();

/// Whether [path] (or one of [tags]) was invalidated after [generatedAt].
bool isPrerenderInvalidated(
  String path,
  DateTime generatedAt, {
  Set<String> tags = const {},
}) {
  if (_invalidatedPaths.isEmpty && _invalidatedTags.isEmpty) return false;
  final normalized = _normalizePrerenderPath(path);
  for (final entry in _invalidatedPaths.entries) {
    if (entry.value.isAfter(generatedAt) &&
        (entry.key == '/' ||
            normalized == entry.key ||
            normalized.startsWith('${entry.key}/'))) {
      return true;
    }
  }
  return tags.any(
    (tag) => _invalidatedTags[tag]?.isAfter(generatedAt) ?? false,
  );
}

/// Clears on-demand prerender invalidations (mainly for tests).
void clearPrerenderInvalidations() {
  _invalidatedPaths.clear();
  _invalidatedTags.clear();
}

String _normalizePrerenderPath(String path) {
  if (path.isEmpty) return '/';
  final normalized = path.startsWith('/') ? path : '/$path';
  var end = normalized.length;
  while (end > 1 && normalized[end - 1] == '/') {
    end--;
  }
  return normalized.substring(0, end);
}

/// File-system backed store of prerendered pages, loaded from `_manifest.json`.
class PrerenderStore {
  PrerenderStore._(this.dir, this._entries);

  final Directory dir;
  final Map<String, PrerenderEntry> _entries;
  final Map<String, Uint8List> _cache = {};

  static PrerenderStore? open(String dirPath) {
    final dir = Directory(dirPath);
    final manifestFile = File(p.join(dir.path, '_manifest.json'));
    if (!manifestFile.existsSync()) return null;
    try {
      final decoded = jsonDecode(manifestFile.readAsStringSync());
      if (decoded is! Map || decoded['entries'] is! List) return null;
      final entries = <String, PrerenderEntry>{};
      for (final raw in decoded['entries'] as List) {
        if (raw is! Map) continue;
        final entry = PrerenderEntry.fromJson(raw.cast<String, dynamic>());
        entries[entry.path] = entry;
      }
      return PrerenderStore._(dir, entries);
    } catch (_) {
      return null;
    }
  }

  PrerenderEntry? lookup(String path) => _entries[path];

  Future<Uint8List> readBody(PrerenderEntry entry) async {
    final cached = _cache[entry.path];
    if (cached != null) return cached;
    final bytes = await File(p.join(dir.path, entry.file)).readAsBytes();
    return _cache[entry.path] = bytes;
  }

  Future<void> update(PrerenderEntry entry, Uint8List bytes) async {
    final file = File(p.join(dir.path, entry.file));
    await file.parent.create(recursive: true);
    final temporary = File('${file.path}.tmp');
    await temporary.writeAsBytes(bytes, flush: true);
    await temporary.rename(file.path);
    _cache[entry.path] = bytes;
    entry.generatedAt = DateTime.now().toUtc();
    await writePrerenderManifest(dir, _entries.values);
  }
}
