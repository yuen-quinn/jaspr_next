import 'dart:async';

import 'i18n.dart';
import 'prerender.dart';

/// Pluggable cache backend. Keys are opaque strings; route cache entries use
/// the prefix `page:` and data cache entries use caller supplied keys.
abstract interface class CacheStore {
  Future<T> getOrCompute<T>(
    String key,
    Future<T> Function() compute, {
    Set<String> tags = const {},
    Duration? ttl,
  });

  int invalidateTag(String tag);
  int invalidatePath(String path);
  void clear();
}

typedef _CacheEntry = ({
  Future<Object?> future,
  DateTime? expiresAt,
  Set<String> tags,
});

class MemoryCacheStore implements CacheStore {
  MemoryCacheStore({this.maxEntries = 1000}) {
    if (maxEntries <= 0) {
      throw ArgumentError.value(
        maxEntries,
        'maxEntries',
        'must be greater than 0',
      );
    }
  }

  final int maxEntries;
  final Map<String, _CacheEntry> _entries = {};

  @override
  Future<T> getOrCompute<T>(
    String key,
    Future<T> Function() compute, {
    Set<String> tags = const {},
    Duration? ttl,
  }) {
    final now = DateTime.now();
    final existing = _entries.remove(key);
    if (existing != null &&
        (existing.expiresAt == null || existing.expiresAt!.isAfter(now))) {
      _entries[key] = existing;
      return existing.future.then((value) => value as T);
    }
    final future = compute();
    final entry = (
      future: future,
      expiresAt: ttl == null ? null : now.add(ttl),
      tags: {...tags},
    );
    _entries[key] = entry;
    while (_entries.length > maxEntries) {
      _entries.remove(_entries.keys.first);
    }
    return future.then(
      (value) => value,
      onError: (Object error, StackTrace stack) {
        if (identical(_entries[key], entry)) _entries.remove(key);
        Error.throwWithStackTrace(error, stack);
      },
    );
  }

  int _removeWhere(bool Function(String key, _CacheEntry entry) test) {
    final before = _entries.length;
    _entries.removeWhere(test);
    return before - _entries.length;
  }

  @override
  int invalidateTag(String tag) =>
      _removeWhere((_, entry) => entry.tags.contains(tag));

  @override
  int invalidatePath(String path) {
    final base = 'page:${_normalizePath(path)}';
    return _removeWhere(
      (key, _) =>
          key == base || key.startsWith('$base/') || key.startsWith('$base?'),
    );
  }

  @override
  void clear() => _entries.clear();

  int get size => _entries.length;
}

String _normalizePath(String path) {
  if (path.isEmpty) return '/';
  final normalized = path.startsWith('/') ? path : '/$path';
  var end = normalized.length;
  while (end > 1 && normalized[end - 1] == '/') {
    end--;
  }
  return normalized.substring(0, end);
}

CacheStore _defaultStore = MemoryCacheStore();
CacheStore? _storeOverride;

CacheStore get cacheStore => _storeOverride ?? _defaultStore;

/// Replaces the global cache store (useful in tests or for a shared backend).
void configureCacheStore(CacheStore store) => _storeOverride = store;

/// Resets to a fresh in-memory store.
void resetCacheStore() {
  _storeOverride = null;
  _defaultStore = MemoryCacheStore();
  clearPrerenderInvalidations();
}

/// Caches the result of [compute] under [key] until it expires or a tag is revalidated.
Future<T> cached<T>(
  String key,
  Future<T> Function() compute, {
  Set<String> tags = const {},
  Duration? ttl,
}) => cacheStore.getOrCompute(key, compute, tags: tags, ttl: ttl);

/// Invalidates cache entries (pages, data and prerendered pages) tagged with [tag].
int revalidateTag(String tag) {
  markPrerenderTagInvalidated(tag);
  return cacheStore.invalidateTag(tag);
}

/// Invalidates cached pages and prerendered output at [path] and below.
int revalidatePath(String path) {
  final normalized = normalizeI18nPath(path);
  markPrerenderPathInvalidated(normalized);
  return cacheStore.invalidatePath(normalized);
}

/// Clears the whole cache.
void clearCache() => cacheStore.clear();
