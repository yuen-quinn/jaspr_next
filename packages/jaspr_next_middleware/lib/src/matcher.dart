/// Matcher configuration and compilation for Next.js-style middleware.
library;

import 'dart:async';

import 'package:shelf/shelf.dart';

import 'request.dart';

typedef MiddlewareHandler = FutureOr<Response?> Function(NextRequest request);

/// A condition used by [MiddlewareMatcher.has] / [MiddlewareMatcher.missing].
///
/// Supported [type] values: `header`, `cookie`, `query` and `host`.
class MiddlewareCondition {
  final String type;
  final String key;
  final String? value;

  const MiddlewareCondition({required this.type, this.key = '', this.value});

  /// Requires (or forbids, under `missing`) a request header named [key].
  /// When [value] is given it is compiled as a regular expression.
  const MiddlewareCondition.header(this.key, {this.value}) : type = 'header';

  /// Requires (or forbids) a request cookie named [key].
  const MiddlewareCondition.cookie(this.key, {this.value}) : type = 'cookie';

  /// Requires (or forbids) a query parameter named [key].
  const MiddlewareCondition.query(this.key, {this.value}) : type = 'query';

  /// Requires (or forbids) a host matching [value].
  const MiddlewareCondition.host(this.value) : type = 'host', key = '';
}

/// A path matcher, optionally guarded by [has] / [missing] conditions.
///
/// [source] uses Next.js path-to-regexp syntax: `/about/:path*`,
/// `/api/:path+`, `/:path((?!health).*)`, `/((?!api|_nj).*)`, ...
class MiddlewareMatcher {
  final String source;
  final List<MiddlewareCondition> has;
  final List<MiddlewareCondition> missing;

  const MiddlewareMatcher(
    this.source, {
    this.has = const [],
    this.missing = const [],
  });
}

/// Matcher configuration for [MiddlewareModule].
///
/// Equivalent to `export const config = { matcher: ... }` in Next.js.
/// [matcher] may be a single string, a list of strings / [MiddlewareMatcher],
/// or `null` (match every request).
class MiddlewareConfig {
  final Object? matcher;

  const MiddlewareConfig({this.matcher});
}

/// A root `app/middleware.dart` module.
///
/// ```dart
/// final middleware = MiddlewareModule(
///   (request) async {
///     if (!request.cookies.has('session')) {
///       return NextResponse.redirect(request.nextUrl.clone()..pathname = '/login');
///     }
///     return NextResponse.next();
///   },
///   matcher: ['/dashboard/:path*', '/api/:path*'],
/// );
/// ```
class MiddlewareModule {
  final MiddlewareHandler handler;

  /// Shorthand for `config: MiddlewareConfig(matcher: ...)`. Accepts a string,
  /// a list of strings / [MiddlewareMatcher], or `null` to match all paths.
  final Object? matcher;

  /// Next.js-style config object.
  final MiddlewareConfig? config;

  const MiddlewareModule(this.handler, {this.matcher, this.config});
}

/// Compiles the matcher of a [MiddlewareModule] and tests requests against it.
class MiddlewareMatcherSet {
  final List<_CompiledMiddlewareMatcher> _matchers;
  final bool _matchAll;

  MiddlewareMatcherSet._(this._matchers, this._matchAll);

  /// An empty matcher set that matches every request.
  factory MiddlewareMatcherSet.all() => MiddlewareMatcherSet._(const [], true);

  /// Compiles the matcher configured on [module].
  factory MiddlewareMatcherSet.fromModule(MiddlewareModule module) {
    if (module.config != null && module.matcher != null) {
      throw ArgumentError(
        'MiddlewareModule accepts either "matcher" or "config", not both.',
      );
    }
    return MiddlewareMatcherSet.compile(
      module.config?.matcher ?? module.matcher,
    );
  }

  /// Compiles a raw matcher value (string, iterable of strings /
  /// [MiddlewareMatcher], or `null`).
  factory MiddlewareMatcherSet.compile(Object? raw) {
    if (raw == null) return MiddlewareMatcherSet._(const [], true);
    final entries = <MiddlewareMatcher>[];
    if (raw is String) {
      entries.add(MiddlewareMatcher(raw));
    } else if (raw is MiddlewareMatcher) {
      entries.add(raw);
    } else if (raw is Iterable) {
      for (final item in raw) {
        if (item is String) {
          entries.add(MiddlewareMatcher(item));
        } else if (item is MiddlewareMatcher) {
          entries.add(item);
        } else {
          throw ArgumentError(
            'Middleware matcher entries must be String or MiddlewareMatcher, '
            'got ${item.runtimeType}.',
          );
        }
      }
    } else {
      throw ArgumentError(
        'Middleware matcher must be a String, MiddlewareMatcher or a list of '
        'them, got ${raw.runtimeType}.',
      );
    }
    return MiddlewareMatcherSet._([
      for (final entry in entries) _CompiledMiddlewareMatcher.compile(entry),
    ], false);
  }

  /// Whether this set matches every request.
  bool get matchesAll => _matchAll;

  /// Number of configured matcher entries.
  int get length => _matchers.length;

  /// Whether [request] passes any matcher entry (path + has/missing).
  bool matches(NextRequest request) {
    if (_matchAll) return true;
    final path = request.nextUrl.pathname;
    for (final matcher in _matchers) {
      if (matcher.matches(path, request)) return true;
    }
    return false;
  }
}

class _CompiledMiddlewareMatcher {
  final RegExp path;
  final List<_CompiledCondition> has;
  final List<_CompiledCondition> missing;

  _CompiledMiddlewareMatcher(this.path, this.has, this.missing);

  factory _CompiledMiddlewareMatcher.compile(MiddlewareMatcher matcher) =>
      _CompiledMiddlewareMatcher(
        compileMiddlewarePathPattern(matcher.source),
        [
          for (final condition in matcher.has)
            _CompiledCondition.compile(condition),
        ],
        [
          for (final condition in matcher.missing)
            _CompiledCondition.compile(condition),
        ],
      );

  bool matches(String pathname, NextRequest request) {
    if (!path.hasMatch(pathname)) return false;
    for (final condition in has) {
      if (!condition.matches(request)) return false;
    }
    for (final condition in missing) {
      if (condition.matches(request)) return false;
    }
    return true;
  }
}

class _CompiledCondition {
  final String type;
  final String key;
  final RegExp? _pattern;

  const _CompiledCondition(this.type, this.key, this._pattern);

  factory _CompiledCondition.compile(MiddlewareCondition condition) {
    const types = {'header', 'cookie', 'query', 'host'};
    if (!types.contains(condition.type)) {
      throw FormatException(
        'Unknown middleware matcher condition type "${condition.type}" '
        '(expected header, cookie, query or host).',
      );
    }
    if (condition.type != 'host' && condition.key.isEmpty) {
      throw FormatException(
        'Middleware matcher "${condition.type}" condition requires a key.',
      );
    }
    final raw = condition.type == 'host'
        ? (condition.value ?? condition.key)
        : condition.value;
    if (raw == null) {
      return _CompiledCondition(condition.type, condition.key, null);
    }
    try {
      return _CompiledCondition(condition.type, condition.key, RegExp(raw));
    } on FormatException catch (error) {
      throw FormatException(
        'Invalid regex "$raw" in middleware matcher condition: ${error.message}',
      );
    }
  }

  bool matches(NextRequest request) {
    switch (type) {
      case 'header':
        final value = request.headers.get(key);
        if (value == null) return false;
        return _pattern?.hasMatch(value) ?? true;
      case 'cookie':
        final value = request.cookies[key];
        if (value == null) return false;
        return _pattern?.hasMatch(value) ?? true;
      case 'query':
        final values = request.queryAll(key);
        if (values.isEmpty) return false;
        if (_pattern == null) return true;
        return values.any(_pattern.hasMatch);
      case 'host':
        final uriHost = request.nextUrl.hostname;
        final host = uriHost.isNotEmpty
            ? uriHost
            : (request.headers.get('host') ?? '');
        if (host.isEmpty) return false;
        return _pattern?.hasMatch(host) ?? true;
      default:
        return false;
    }
  }
}

/// Compiles a Next.js-style middleware matcher source into a [RegExp].
///
/// Supports literals, `:param`, `:param*`, `:param+`, `:param?`,
/// `:param(regex)`, `*` and raw regular-expression groups such as
/// `/((?!api|_next).*)`.
RegExp compileMiddlewarePathPattern(String source) {
  final buffer = StringBuffer('^');
  var i = 0;
  while (i < source.length) {
    final ch = source[i];
    if (ch == '/') {
      if (i + 1 < source.length && source[i + 1] == ':') {
        final param = _parseParam(source, i + 1);
        if (param != null) {
          if (param.modifier == '*') {
            buffer.write('(?:/.*)?');
            i = param.end;
            continue;
          }
          if (param.modifier == '+') {
            buffer.write(
              param.pattern == '[^/]+' ? '/.+' : '/(?:${param.pattern})+',
            );
            i = param.end;
            continue;
          }
          if (param.modifier == '?') {
            buffer.write('(?:/${param.pattern})?');
            i = param.end;
            continue;
          }
        }
      }
      buffer.write('/');
      i++;
      continue;
    }
    if (ch == ':') {
      final param = _parseParam(source, i);
      if (param != null) {
        switch (param.modifier) {
          case '*':
            buffer.write('(?:.*)');
          case '+':
            buffer.write('(?:.+)');
          case '?':
            buffer.write('(?:${param.pattern})?');
          default:
            buffer.write('(?:${param.pattern})');
        }
        i = param.end;
        continue;
      }
      buffer.write(':');
      i++;
      continue;
    }
    if (ch == '(') {
      final close = _findMatchingParen(source, i);
      if (close != -1) {
        buffer.write(source.substring(i, close + 1));
        i = close + 1;
        continue;
      }
      buffer.write(r'\(');
      i++;
      continue;
    }
    if (ch == '*') {
      buffer.write('.*');
      i++;
      continue;
    }
    if (ch == '\\') {
      if (i + 1 < source.length) {
        buffer.write('\\');
        buffer.write(source[i + 1]);
        i += 2;
      } else {
        buffer.write(r'\\');
        i++;
      }
      continue;
    }
    if (r'.+^$?{}[]|)'.contains(ch)) {
      buffer.write('\\');
      buffer.write(ch);
      i++;
      continue;
    }
    buffer.write(ch);
    i++;
  }
  buffer.write(r'$');
  final pattern = buffer.toString();
  try {
    return RegExp(pattern);
  } on FormatException catch (error) {
    throw FormatException(
      'Invalid middleware matcher "$source" (compiled to "$pattern"): ${error.message}',
    );
  }
}

bool _isParamNameChar(int code) =>
    (code >= 65 && code <= 90) ||
    (code >= 97 && code <= 122) ||
    (code >= 48 && code <= 57) ||
    code == 95;

({String pattern, String? modifier, int end})? _parseParam(
  String source,
  int start,
) {
  if (start >= source.length || source[start] != ':') return null;
  var index = start + 1;
  final nameStart = index;
  while (index < source.length && _isParamNameChar(source.codeUnitAt(index))) {
    index++;
  }
  if (index == nameStart) return null;
  var pattern = '[^/]+';
  if (index < source.length && source[index] == '(') {
    final close = _findMatchingParen(source, index);
    if (close == -1) return null;
    final inner = source.substring(index + 1, close);
    pattern = inner.isEmpty ? '[^/]+' : inner;
    index = close + 1;
  }
  String? modifier;
  if (index < source.length) {
    final ch = source[index];
    if (ch == '*' || ch == '+' || ch == '?') {
      modifier = ch;
      index++;
    }
  }
  return (pattern: pattern, modifier: modifier, end: index);
}

int _findMatchingParen(String source, int openIndex) {
  var depth = 0;
  for (var i = openIndex; i < source.length; i++) {
    final ch = source[i];
    if (ch == '\\') {
      i++;
      continue;
    }
    if (ch == '(') {
      depth++;
    } else if (ch == ')') {
      depth--;
      if (depth == 0) return i;
    }
  }
  return -1;
}
