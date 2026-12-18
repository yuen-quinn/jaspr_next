/// Header and cookie helpers for Next.js-style middleware.
library;

import 'dart:collection';

/// A case-insensitive, mutable HTTP header map.
///
/// Implements [Map] so it can be used anywhere a regular header map is
/// expected (`headers['x-foo']`), while also exposing the Web `Headers` style
/// methods used by Next.js middleware (`get`, `set`, `append`, `has`,
/// `delete`).
class NextHeaders extends MapBase<String, String> {
  final LinkedHashMap<String, String> _values;

  NextHeaders([Map<String, String>? initial])
    : _values = LinkedHashMap<String, String>() {
    if (initial != null) {
      for (final entry in initial.entries) {
        _values[entry.key.toLowerCase()] = entry.value;
      }
    }
  }

  /// Returns a copy with all keys lower-cased.
  factory NextHeaders.from(Map<String, String>? initial) =>
      NextHeaders(initial);

  /// Returns the value for [name], or `null` when the header is absent.
  String? get(String name) => _values[name.toLowerCase()];

  /// Whether [name] is present (case-insensitive).
  bool has(String name) => _values.containsKey(name.toLowerCase());

  /// Replaces (or adds) [name] with [value].
  void set(String name, String value) => _values[name.toLowerCase()] = value;

  /// Appends [value] to [name], joining multiple values with `, `.
  void append(String name, String value) {
    final key = name.toLowerCase();
    final existing = _values[key];
    _values[key] = existing == null || existing.isEmpty
        ? value
        : '$existing, $value';
  }

  /// Removes [name]; returns `true` when a header was removed.
  bool delete(String name) => _values.remove(name.toLowerCase()) != null;

  /// A detached copy of the headers.
  NextHeaders clone() => NextHeaders(_values);

  /// A plain `Map<String, String>` copy.
  Map<String, String> toMap() => Map<String, String>.of(_values);

  @override
  String? operator [](Object? key) =>
      key is String ? _values[key.toLowerCase()] : null;

  @override
  void operator []=(String key, String value) =>
      _values[key.toLowerCase()] = value;

  @override
  void clear() => _values.clear();

  @override
  Iterable<String> get keys => _values.keys;

  @override
  Iterable<String> get values => _values.values;

  @override
  Iterable<MapEntry<String, String>> get entries => _values.entries;

  @override
  int get length => _values.length;

  @override
  bool get isEmpty => _values.isEmpty;

  @override
  bool get isNotEmpty => _values.isNotEmpty;

  @override
  bool containsKey(Object? key) =>
      key is String && _values.containsKey(key.toLowerCase());

  @override
  bool containsValue(Object? value) => _values.containsValue(value);

  @override
  String? remove(Object? key) =>
      key is String ? _values.remove(key.toLowerCase()) : null;
}

/// A request cookie name/value pair.
class RequestCookie {
  final String name;
  final String value;

  const RequestCookie(this.name, this.value);

  @override
  String toString() => '$name=$value';
}

/// A mutable view of the cookies sent with a request.
///
/// Implements `Map<String, String>` for backwards compatibility
/// (`ctx.cookies['session']`) and also provides Next.js-style methods:
/// `get('session')?.value`, `has`, `getAll`, `set` and `delete`.
class RequestCookies extends MapBase<String, String> {
  final LinkedHashMap<String, String> _values;

  /// Called whenever the cookie jar changes. Used to keep the `cookie` header
  /// in sync.
  void Function()? onChanged;

  RequestCookies([Map<String, String>? initial, this.onChanged])
    : _values = LinkedHashMap<String, String>.of(initial ?? const {});

  /// Parses a `cookie` header (`a=1; b=two`).
  factory RequestCookies.fromHeader(String? header) =>
      RequestCookies(parseCookieHeader(header));

  /// Parses a `cookie` header into a name -> value map.
  static Map<String, String> parseCookieHeader(String? header) {
    final result = <String, String>{};
    if (header == null || header.isEmpty) return result;
    for (final part in header.split(';')) {
      final index = part.indexOf('=');
      if (index <= 0) continue;
      result[part.substring(0, index).trim()] = part
          .substring(index + 1)
          .trim();
    }
    return result;
  }

  /// Returns the cookie named [name], or `null`.
  RequestCookie? get(String name) {
    final value = _values[name];
    return value == null ? null : RequestCookie(name, value);
  }

  /// Returns all cookies, or only those named [name] when given.
  List<RequestCookie> getAll([String? name]) => [
    for (final entry in _values.entries)
      if (name == null || entry.key == name)
        RequestCookie(entry.key, entry.value),
  ];

  /// Whether a cookie named [name] is present.
  bool has(String name) => _values.containsKey(name);

  /// Sets [name] to [value] for the downstream request.
  void set(String name, String value) {
    _values[name] = value;
    onChanged?.call();
  }

  /// Removes [name] from the downstream request; returns `true` if removed.
  bool delete(String name) {
    final removed = _values.remove(name) != null;
    if (removed) onChanged?.call();
    return removed;
  }

  /// Replaces the contents with cookies parsed from [header] without firing
  /// [onChanged].
  void replaceFromHeader(String? header) {
    _values
      ..clear()
      ..addAll(parseCookieHeader(header));
  }

  /// Serializes the cookies as a `cookie` request header value.
  String? toHeader() => _values.isEmpty
      ? null
      : [
          for (final entry in _values.entries) '${entry.key}=${entry.value}',
        ].join('; ');

  @override
  String? operator [](Object? key) => key is String ? _values[key] : null;

  @override
  void operator []=(String key, String value) => set(key, value);

  @override
  void clear() {
    if (_values.isEmpty) return;
    _values.clear();
    onChanged?.call();
  }

  @override
  Iterable<String> get keys => _values.keys;

  @override
  Iterable<String> get values => _values.values;

  @override
  Iterable<MapEntry<String, String>> get entries => _values.entries;

  @override
  int get length => _values.length;

  @override
  bool get isEmpty => _values.isEmpty;

  @override
  bool get isNotEmpty => _values.isNotEmpty;

  @override
  bool containsKey(Object? key) => key is String && _values.containsKey(key);

  @override
  bool containsValue(Object? value) => _values.containsValue(value);

  @override
  String? remove(Object? key) {
    if (key is! String) return null;
    final value = _values.remove(key);
    if (value != null) onChanged?.call();
    return value;
  }
}

/// A response cookie with the serialization attributes supported by
/// `Set-Cookie`.
class ResponseCookie {
  final String name;
  final String value;
  final String path;
  final String? domain;
  final int? maxAge;
  final DateTime? expires;
  final bool httpOnly;
  final bool secure;
  final String? sameSite;
  final String? priority;
  final bool partitioned;

  const ResponseCookie(
    this.name,
    this.value, {
    this.path = '/',
    this.domain,
    this.maxAge,
    this.expires,
    this.httpOnly = false,
    this.secure = false,
    this.sameSite,
    this.priority,
    this.partitioned = false,
  });

  /// Serializes this cookie as a `Set-Cookie` header value.
  String toHeader() {
    final buffer = StringBuffer('$name=$value');
    if (path.isNotEmpty) buffer.write('; Path=$path');
    if (domain != null && domain!.isNotEmpty) buffer.write('; Domain=$domain');
    if (maxAge != null) buffer.write('; Max-Age=$maxAge');
    if (expires != null) buffer.write('; Expires=${formatHttpDate(expires!)}');
    if (httpOnly) buffer.write('; HttpOnly');
    if (secure) buffer.write('; Secure');
    if (sameSite != null && sameSite!.isNotEmpty) {
      buffer.write('; SameSite=$sameSite');
    }
    if (priority != null && priority!.isNotEmpty) {
      buffer.write('; Priority=$priority');
    }
    if (partitioned) buffer.write('; Partitioned');
    return buffer.toString();
  }

  @override
  String toString() => toHeader();
}

class _CookieEntry {
  final ResponseCookie cookie;
  final bool deleted;
  const _CookieEntry(this.cookie, {this.deleted = false});
}

/// A mutable jar of response cookies producing `Set-Cookie` headers.
class ResponseCookies {
  final LinkedHashMap<String, _CookieEntry> _entries = LinkedHashMap();

  /// Adds or replaces a cookie on the response.
  void set(
    String name,
    String value, {
    String path = '/',
    String? domain,
    int? maxAge,
    DateTime? expires,
    bool httpOnly = false,
    bool secure = false,
    String? sameSite,
    String? priority,
    bool partitioned = false,
  }) {
    _entries[name] = _CookieEntry(
      ResponseCookie(
        name,
        value,
        path: path,
        domain: domain,
        maxAge: maxAge,
        expires: expires,
        httpOnly: httpOnly,
        secure: secure,
        sameSite: sameSite,
        priority: priority,
        partitioned: partitioned,
      ),
    );
  }

  /// Expires and removes the cookie named [name].
  void delete(String name, {String path = '/', String? domain}) {
    _entries[name] = _CookieEntry(
      ResponseCookie(
        name,
        '',
        path: path,
        domain: domain,
        expires: DateTime.fromMillisecondsSinceEpoch(0, isUtc: true),
        maxAge: 0,
      ),
      deleted: true,
    );
  }

  /// Returns the active cookie named [name], or `null`.
  ResponseCookie? get(String name) {
    final entry = _entries[name];
    return entry == null || entry.deleted ? null : entry.cookie;
  }

  /// Whether an active cookie named [name] is present.
  bool has(String name) => get(name) != null;

  /// Returns all active cookies.
  List<ResponseCookie> getAll([String? name]) => [
    for (final entry in _entries.values)
      if (!entry.deleted && (name == null || entry.cookie.name == name))
        entry.cookie,
  ];

  /// Removes an active or pending-deletion cookie without emitting a header.
  void remove(String name) => _entries.remove(name);

  void clear() => _entries.clear();

  bool get isEmpty => _entries.isEmpty;

  int get length => _entries.length;

  /// The `Set-Cookie` header values for every pending cookie mutation.
  List<String> toSetCookieHeaders() => [
    for (final entry in _entries.values) entry.cookie.toHeader(),
  ];
}

/// Formats [date] as an RFC 7231 IMF-fixdate (`Thu, 01 Jan 1970 00:00:00 GMT`).
String formatHttpDate(DateTime date) {
  const weekdays = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
  const months = [
    'Jan',
    'Feb',
    'Mar',
    'Apr',
    'May',
    'Jun',
    'Jul',
    'Aug',
    'Sep',
    'Oct',
    'Nov',
    'Dec',
  ];
  final utc = date.toUtc();
  String two(int value) => value.toString().padLeft(2, '0');
  return '${weekdays[utc.weekday - 1]}, ${two(utc.day)} ${months[utc.month - 1]} '
      '${utc.year} ${two(utc.hour)}:${two(utc.minute)}:${two(utc.second)} GMT';
}
