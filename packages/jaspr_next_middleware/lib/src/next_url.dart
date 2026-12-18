/// Next.js-style mutable URL helper used by middleware (`request.nextUrl`).
library;

import 'dart:collection';

/// Mutable query string parameters, modelled after the Web `URLSearchParams`
/// API used by Next.js `NextURL.searchParams`.
class URLSearchParams {
  final LinkedHashMap<String, List<String>> _values = LinkedHashMap();

  URLSearchParams([Object? init]) {
    if (init == null) return;
    if (init is URLSearchParams) {
      for (final entry in init._values.entries) {
        _values[entry.key] = [...entry.value];
      }
    } else if (init is Map) {
      for (final entry in init.entries) {
        final value = entry.value;
        _values['${entry.key}'] = value is Iterable
            ? [for (final item in value) '$item']
            : ['$value'];
      }
    } else if (init is String) {
      _parse(init);
    } else if (init is Iterable) {
      for (final item in init) {
        if (item is Iterable && item.length >= 2) {
          append('${item.first}', '${item.elementAt(1)}');
        }
      }
    }
  }

  factory URLSearchParams.parse(String query) =>
      URLSearchParams(_stripQuestion(query));

  void _parse(String query) {
    _values.clear();
    if (query.isEmpty) return;
    final parsed = Uri(query: query).queryParametersAll;
    for (final entry in parsed.entries) {
      _values[entry.key] = [...entry.value];
    }
  }

  static String _stripQuestion(String query) =>
      query.startsWith('?') ? query.substring(1) : query;

  String? get(String name) {
    final values = _values[name];
    return values == null || values.isEmpty ? null : values.first;
  }

  List<String> getAll(String name) => [...?_values[name]];

  bool has(String name) => _values.containsKey(name);

  void set(String name, String value) {
    _values[name] = [value];
  }

  void append(String name, String value) {
    (_values[name] ??= []).add(value);
  }

  bool delete(String name) => _values.remove(name) != null;

  void sort() {
    final sorted = _values.entries.toList()
      ..sort((a, b) => a.key.compareTo(b.key));
    _values
      ..clear()
      ..addEntries(sorted.map((entry) => MapEntry(entry.key, entry.value)));
  }

  bool get isEmpty => _values.isEmpty;

  bool get isNotEmpty => _values.isNotEmpty;

  int get length =>
      _values.values.fold(0, (sum, values) => sum + values.length);

  Iterable<MapEntry<String, String>> get entries sync* {
    for (final entry in _values.entries) {
      for (final value in entry.value) {
        yield MapEntry(entry.key, value);
      }
    }
  }

  Iterable<String> get keys => _values.keys;

  Iterable<String> get values sync* {
    for (final list in _values.values) {
      yield* list;
    }
  }

  void forEach(void Function(String value, String key) action) {
    for (final entry in entries) {
      action(entry.value, entry.key);
    }
  }

  @override
  String toString() => [
    for (final entry in entries)
      '${Uri.encodeQueryComponent(entry.key)}=${Uri.encodeQueryComponent(entry.value)}',
  ].join('&');
}

/// A mutable URL wrapper with a Next.js `NextURL`-style surface.
///
/// ```dart
/// final url = request.nextUrl.clone()..pathname = '/login';
/// return NextResponse.redirect(url);
/// ```
class NextURL {
  String _scheme;
  String _userInfo;
  String hostname;
  int? _port;
  String _pathname;
  String _hash;
  final URLSearchParams _searchParams;

  NextURL._({
    required String scheme,
    required String userInfo,
    required String host,
    required int? port,
    required String pathname,
    required URLSearchParams searchParams,
    required String hash,
  }) : _scheme = scheme,
       _userInfo = userInfo,
       hostname = host,
       _port = port,
       _pathname = _normalizePathname(pathname),
       _searchParams = searchParams,
       _hash = hash;

  /// Parses [input] (optionally relative to [base]).
  factory NextURL.parse(String input, {String? base}) {
    final uri = base == null
        ? Uri.parse(input)
        : Uri.parse(base).resolve(input);
    return NextURL.fromUri(uri);
  }

  /// Wraps an existing [Uri].
  factory NextURL.fromUri(Uri uri) => NextURL._(
    scheme: uri.scheme,
    userInfo: uri.userInfo,
    host: uri.host,
    port: uri.hasPort ? uri.port : null,
    pathname: uri.path,
    searchParams: URLSearchParams(uri.queryParametersAll),
    hash: uri.fragment,
  );

  static String _normalizePathname(String value) {
    if (value.isEmpty) return '/';
    return value.startsWith('/') ? value : '/$value';
  }

  String get pathname => _pathname;

  set pathname(String value) => _pathname = _normalizePathname(value);

  URLSearchParams get searchParams => _searchParams;

  String get search => _searchParams.isEmpty ? '' : '?$_searchParams';

  set search(String value) =>
      _searchParams._parse(URLSearchParams._stripQuestion(value));

  String get hash => _hash.isEmpty ? '' : '#$_hash';

  set hash(String value) =>
      _hash = value.startsWith('#') ? value.substring(1) : value;

  String get protocol => _scheme.isEmpty ? '' : '$_scheme:';

  set protocol(String value) => _scheme = value.endsWith(':')
      ? value.substring(0, value.length - 1)
      : value;

  String get origin => _scheme.isEmpty && hostname.isEmpty
      ? ''
      : '$_scheme://${_userInfo.isEmpty ? '' : '$_userInfo@'}${hostnameWithPort()}';

  String get host => hostnameWithPort();

  set host(String value) {
    final parsed = Uri.tryParse('http://$value');
    if (parsed == null || parsed.host.isEmpty) return;
    hostname = parsed.host;
    _port = parsed.hasPort ? parsed.port : null;
  }

  String get port => _port?.toString() ?? '';

  set port(String value) {
    if (value.isEmpty) {
      _port = null;
    } else {
      _port = int.tryParse(value);
    }
  }

  String hostnameWithPort() {
    if (_port == null) return hostname;
    final defaultPort =
        (_scheme == 'http' && _port == 80) ||
        (_scheme == 'https' && _port == 443);
    return defaultPort ? hostname : '$hostname:$_port';
  }

  /// Full URL string.
  String get href => toUri().toString();

  Uri toUri() => Uri(
    scheme: _scheme.isEmpty ? null : _scheme,
    userInfo: _userInfo.isEmpty ? null : _userInfo,
    host: hostname.isEmpty ? null : hostname,
    port: _port,
    path: _pathname,
    query: _searchParams.isEmpty ? null : _searchParams.toString(),
    fragment: _hash.isEmpty ? null : _hash,
  );

  /// A detached copy; mutating it does not affect this URL.
  NextURL clone() => NextURL.fromUri(toUri());

  @override
  String toString() => href;
}
