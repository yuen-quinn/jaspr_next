/// How the locale is represented in URLs.
enum LocalePrefix {
  /// Every locale is prefixed: `/en/about`, `/zh/about`.
  always,

  /// The default locale is unprefixed, other locales are prefixed:
  /// `/about`, `/zh/about`.
  asNeeded,

  /// Locales never appear in URLs; the locale is resolved from cookies and
  /// request headers.
  never,
}

/// Internationalization configuration for a jaspr_next application.
///
/// Pass an [I18nConfig] through `JasprNextConfig.i18n`. When omitted, all
/// requests behave exactly as before (no locale routing, no translation
/// lookups).
class I18nConfig {
  /// Supported BCP-47 locale tags, e.g. `['en', 'zh']`.
  final List<String> locales;

  /// The fallback locale and, for [LocalePrefix.asNeeded], the unprefixed one.
  final String defaultLocale;

  /// URL prefix strategy.
  final LocalePrefix localePrefix;

  /// Whether to detect the locale from the cookie and `Accept-Language` header.
  final bool localeDetection;

  /// Cookie used to remember the chosen locale.
  final String cookieName;

  /// Message catalogs keyed by locale. Keys may be flat dotted strings
  /// (`nav.home`) or nested maps; values are interpolated into strings.
  final Map<String, Map<String, Object?>> messages;

  /// Locales rendered with `dir="rtl"`.
  final Set<String> rtlLocales;

  const I18nConfig({
    required this.locales,
    required this.defaultLocale,
    this.localePrefix = LocalePrefix.asNeeded,
    this.localeDetection = true,
    this.cookieName = 'NJ_LOCALE',
    this.messages = const {},
    this.rtlLocales = const {'ar', 'he', 'fa', 'ur'},
  });

  /// Validates the configuration and throws [ArgumentError] when invalid.
  void validate() {
    if (locales.isEmpty) {
      throw ArgumentError.value(locales, 'locales', 'must not be empty');
    }
    if (locales.any((locale) => locale.trim().isEmpty)) {
      throw ArgumentError.value(
        locales,
        'locales',
        'must not contain empty locales',
      );
    }
    if (locales.toSet().length != locales.length) {
      throw ArgumentError.value(
        locales,
        'locales',
        'must not contain duplicates',
      );
    }
    if (!locales.contains(defaultLocale)) {
      throw ArgumentError.value(
        defaultLocale,
        'defaultLocale',
        'must be one of ${locales.join(', ')}',
      );
    }
  }
}

/// Translation lookup for one locale with fallback to the default locale.
class Translations {
  final String locale;
  final String defaultLocale;
  final Map<String, String> messages;
  final Map<String, String> fallback;
  final bool debug;
  final Set<String>? _warned;

  const Translations({
    required this.locale,
    required this.defaultLocale,
    this.messages = const {},
    this.fallback = const {},
    this.debug = false,
    this._warned,
  });

  /// Looks up [key] and interpolates `{name}` placeholders from [params].
  ///
  /// Falls back to [defaultLocale], then returns [key] itself.
  String t(String key, [Map<String, Object?> params = const {}]) {
    var value = messages[key];
    value ??= fallback[key];
    if (value == null) {
      if (debug && (_warned?.add('$locale:$key') ?? true)) {
        // ignore: avoid_print
        print('[jaspr_next] Missing translation "$key" for locale "$locale"');
      }
      return key;
    }
    if (params.isEmpty || !value.contains('{')) return value;
    return value.replaceAllMapped(RegExp(r'\{([A-Za-z0-9_.-]+)\}'), (match) {
      final name = match.group(1)!;
      if (!params.containsKey(name)) return match.group(0)!;
      return '${params[name]}';
    });
  }

  /// Alias so `ctx.translations('nav.home')` works.
  String call(String key, [Map<String, Object?> params = const {}]) =>
      t(key, params);
}

final Set<String> _registeredLocales = {};

/// Strips a leading locale prefix registered by any [I18nRuntime].
///
/// Used by path-based invalidation helpers (`revalidatePath`) that run outside
/// a request context and therefore have no direct access to config.
String normalizeI18nPath(String path) {
  if (path.isEmpty || _registeredLocales.isEmpty) return path;
  final query = path.indexOf('?');
  final pathPart = query < 0 ? path : path.substring(0, query);
  final suffix = query < 0 ? '' : path.substring(query);
  final segments = pathPart.split('/').where((s) => s.isNotEmpty).toList();
  if (segments.isEmpty) return path;
  if (!_registeredLocales.contains(segments.first.toLowerCase())) return path;
  return '${_joinPath(segments.sublist(1))}$suffix';
}

/// Runtime state derived from an [I18nConfig]: flattened catalogs, locale
/// matching and URL helpers.
class I18nRuntime {
  I18nRuntime(this.config) : _messages = _flattenCatalogs(config.messages) {
    config.validate();
    _registeredLocales.addAll(config.locales.map((l) => l.toLowerCase()));
  }

  final I18nConfig config;
  final Map<String, Map<String, String>> _messages;
  final Set<String> _warned = {};

  Map<String, String> get _fallback =>
      _messages[config.defaultLocale] ?? const <String, String>{};

  static Map<String, Map<String, String>> _flattenCatalogs(
    Map<String, Map<String, Object?>> catalogs,
  ) => {
    for (final entry in catalogs.entries) entry.key: _flattenMap(entry.value),
  };

  static Map<String, String> _flattenMap(Map<String, Object?> map) {
    final result = <String, String>{};
    void visit(Map<String, Object?> source, String prefix) {
      for (final entry in source.entries) {
        final key = prefix.isEmpty ? entry.key : '$prefix.${entry.key}';
        final value = entry.value;
        if (value is Map) {
          visit({for (final e in value.entries) '${e.key}': e.value}, key);
        } else if (value != null) {
          result[key] = '$value';
        }
      }
    }

    visit(map, '');
    return result;
  }

  /// Returns the configured locale matching [segment] (case-insensitive), or
  /// `null` when [segment] is not a locale.
  String? matchLocale(String? segment) {
    if (segment == null || segment.isEmpty) return null;
    final lower = segment.toLowerCase();
    for (final locale in config.locales) {
      if (locale.toLowerCase() == lower) return locale;
    }
    return null;
  }

  /// Matches a language tag such as `zh-CN` against configured locales.
  String? _matchLanguageTag(String tag) {
    final lower = tag.trim().toLowerCase();
    if (lower.isEmpty) return null;
    final exact = matchLocale(lower);
    if (exact != null) return exact;
    final primary = lower.split('-').first;
    for (final locale in config.locales) {
      final configured = locale.toLowerCase();
      if (configured == primary || configured.split('-').first == primary) {
        return locale;
      }
    }
    return null;
  }

  /// Parses an `Accept-Language` header and returns the best configured locale.
  String? localeFromAcceptLanguage(String? header) {
    if (header == null || header.trim().isEmpty) return null;
    final weighted = <({String tag, double q, int index})>[];
    final parts = header.split(',');
    for (var i = 0; i < parts.length; i++) {
      final part = parts[i].trim();
      if (part.isEmpty) continue;
      final segments = part.split(';');
      final tag = segments.first.trim();
      var q = 1.0;
      for (final parameter in segments.skip(1)) {
        final trimmed = parameter.trim();
        if (trimmed.startsWith('q=')) {
          q = double.tryParse(trimmed.substring(2)) ?? 0;
        }
      }
      if (q > 0) weighted.add((tag: tag, q: q, index: i));
    }
    weighted.sort((a, b) {
      final cmp = b.q.compareTo(a.q);
      return cmp != 0 ? cmp : a.index.compareTo(b.index);
    });
    for (final item in weighted) {
      final matched = _matchLanguageTag(item.tag);
      if (matched != null) return matched;
    }
    return null;
  }

  /// Resolves the locale from an explicit cookie and `Accept-Language` header.
  String detectLocale({String? cookieLocale, String? acceptLanguage}) {
    if (config.localeDetection) {
      final fromCookie = matchLocale(cookieLocale?.trim());
      if (fromCookie != null) return fromCookie;
      final fromHeader = localeFromAcceptLanguage(acceptLanguage);
      if (fromHeader != null) return fromHeader;
    }
    return config.defaultLocale;
  }

  /// Splits a path into a locale prefix and canonical path segments.
  ({String? locale, List<String> segments}) splitLocaleSegments(
    List<String> segments,
  ) {
    if (segments.isEmpty) return (locale: null, segments: segments);
    final locale = matchLocale(segments.first);
    if (locale == null) return (locale: null, segments: segments);
    return (locale: locale, segments: segments.sublist(1));
  }

  /// Removes a leading locale prefix from [path], if present.
  String stripLocaleFromPath(String path) {
    final split = _splitPathSuffix(path);
    final segments = split.path.split('/').where((s) => s.isNotEmpty).toList();
    final splitLocale = splitLocaleSegments(segments);
    final canonical = _joinPath(splitLocale.segments);
    return '$canonical${split.suffix}';
  }

  String? localeFromPath(String path) {
    final pathPart = _splitPathSuffix(path).path;
    final segments = pathPart.split('/').where((s) => s.isNotEmpty).toList();
    return splitLocaleSegments(segments).locale;
  }

  String _prefixFor(String locale) => switch (config.localePrefix) {
    LocalePrefix.always => locale,
    LocalePrefix.asNeeded => locale == config.defaultLocale ? '' : locale,
    LocalePrefix.never => '',
  };

  /// Adds (or removes) the locale prefix for [path] according to the config.
  String localizePath(String path, String locale) {
    final split = _splitPathSuffix(path);
    final canonical = stripLocaleFromPath(split.path);
    final prefix = _prefixFor(locale);
    final localized = prefix.isEmpty
        ? canonical
        : (canonical == '/' ? '/$prefix' : '/$prefix$canonical');
    return '$localized${split.suffix}';
  }

  /// Whether [path] requires a redirect to match the configured prefix mode.
  ///
  /// Returns the redirect target, or `null` when no redirect is needed.
  String? canonicalRedirectTarget({
    required bool hadPrefix,
    required String explicitLocale,
    required String detectedLocale,
    required String canonicalPath,
    required String query,
  }) {
    String withQuery(String path) => query.isEmpty ? path : '$path?$query';
    switch (config.localePrefix) {
      case LocalePrefix.always:
        if (hadPrefix) return null;
        return withQuery(localizePath(canonicalPath, detectedLocale));
      case LocalePrefix.asNeeded:
        if (hadPrefix && explicitLocale == config.defaultLocale) {
          return withQuery(localizePath(canonicalPath, config.defaultLocale));
        }
        if (!hadPrefix &&
            config.localeDetection &&
            detectedLocale != config.defaultLocale) {
          return withQuery(localizePath(canonicalPath, detectedLocale));
        }
        return null;
      case LocalePrefix.never:
        if (hadPrefix) return withQuery(canonicalPath);
        return null;
    }
  }

  Translations translationsFor(String locale, {bool debug = false}) =>
      Translations(
        locale: locale,
        defaultLocale: config.defaultLocale,
        messages: _messages[locale] ?? const {},
        fallback: _fallback,
        debug: debug,
        warned: _warned,
      );

  String directionFor(String locale) {
    final lower = locale.toLowerCase();
    final primary = lower.split('-').first;
    final rtl = config.rtlLocales.map((l) => l.toLowerCase()).toSet();
    return rtl.contains(lower) || rtl.contains(primary) ? 'rtl' : 'ltr';
  }
}

({String path, String suffix}) _splitPathSuffix(String path) {
  final query = path.indexOf('?');
  final hash = path.indexOf('#');
  var cut = path.length;
  if (query >= 0 && query < cut) cut = query;
  if (hash >= 0 && hash < cut) cut = hash;
  return (path: path.substring(0, cut), suffix: path.substring(cut));
}

String _joinPath(List<String> segments) =>
    segments.isEmpty ? '/' : '/${segments.join('/')}';

/// Localizes [path] using [config] and [locale] without constructing a runtime.
String localizePath(I18nConfig config, String path, String locale) =>
    I18nRuntime(config).localizePath(path, locale);
