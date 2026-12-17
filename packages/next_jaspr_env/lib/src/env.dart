import 'dart:io';

import 'loader.dart';

/// Thrown when a required environment variable is missing or invalid.
class EnvException implements Exception {
  EnvException(this.message);

  final String message;

  @override
  String toString() => 'EnvException: $message';
}

/// Thrown when a required environment variable is not defined.
final class EnvNotFoundException extends EnvException {
  EnvNotFoundException(this.key) : super('Environment variable "$key" is not defined.');

  final String key;
}

/// A resolved environment view (process environment plus loaded `.env` files).
final class Env {
  Env(
    Map<String, String> values, {
    List<String> files = const [],
    Map<String, String> fileValues = const {},
  }) : values = Map.unmodifiable(values),
       files = List.unmodifiable(files),
       fileValues = Map.unmodifiable(fileValues);

  /// All resolved values, including the process environment.
  final Map<String, String> values;

  /// `.env` files that were loaded, in load order (highest precedence first).
  final List<String> files;

  /// Values that came from files and were not shadowed by the process
  /// environment or a higher-precedence file.
  final Map<String, String> fileValues;

  /// Values that are safe to expose to the browser (`NEXT_PUBLIC_*`).
  late final Map<String, String> publicValues = Map.unmodifiable({
    for (final entry in values.entries)
      if (entry.key.startsWith('NEXT_PUBLIC_')) entry.key: entry.value,
  });

  static Env? _current;

  /// Whether [current] lazily loads `.env` files from [Directory.current]
  /// on first access. Defaults to true.
  static bool autoLoad = true;

  /// The active environment.
  ///
  /// When no environment has been installed and [autoLoad] is true, the first
  /// access loads `.env` files from the current directory (like the Next.js
  /// dev server) and caches the result.
  static Env get current {
    final cached = _current;
    if (cached != null) return cached;
    final loaded = autoLoad
        ? loadEnvConfig(Directory.current.path, install: false)
        : Env(Platform.environment);
    _current = loaded;
    return loaded;
  }

  static set current(Env value) => _current = value;

  /// Clears the cached active environment; the next [current] access reloads.
  static void reset() {
    _current = null;
  }

  String? operator [](String key) => values[key];

  bool has(String key) => values.containsKey(key);

  /// Returns the value for [key], or [defaultValue] when unset.
  ///
  /// Throws [EnvNotFoundException] when the key is unset and no default was
  /// provided.
  String get(String key, {String? defaultValue}) {
    final value = values[key];
    if (value != null) return value;
    if (defaultValue != null) return defaultValue;
    throw EnvNotFoundException(key);
  }

  /// Alias for [get] without a default; throws when missing.
  String require(String key) => get(key);

  /// Returns a copy with [overrides] applied on top of [values].
  Env withValues(Map<String, String> overrides) => Env(
    {...values, ...overrides},
    files: files,
    fileValues: fileValues,
  );
}

/// Returns the value of [key] from the active environment.
///
/// Throws [EnvNotFoundException] when the variable is missing and no
/// [defaultValue] was provided.
String env(String key, {String? defaultValue}) =>
    Env.current.get(key, defaultValue: defaultValue);

/// Returns the value of [key], or null when it is not defined.
String? envOrNull(String key, {String? defaultValue}) =>
    Env.current[key] ?? defaultValue;
