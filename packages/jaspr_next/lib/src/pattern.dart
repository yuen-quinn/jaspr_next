/// Unified path pattern matching for routes (`[slug]`, `[...rest]`) and
/// config rules (`:slug`, `:path*`).
library;

import 'dart:math' as math;

typedef _Seg = ({int rank, String value, bool minOne, bool optional});

class PathPattern {
  static final RegExp _placeholder = RegExp(r':([A-Za-z_][A-Za-z0-9_]*)\*?');

  final String source;
  final List<_Seg> _segments;

  PathPattern(this.source) : _segments = _parse(source);

  static List<_Seg> _parse(String pattern) {
    final raw = pattern.split('/').where((s) => s.isNotEmpty).toList();
    return [
      for (var i = 0; i < raw.length; i++) _parseSegment(raw, i, pattern),
    ];
  }

  static _Seg _parseSegment(List<String> raw, int i, String pattern) {
    final segment = raw[i];
    final optionalCatchAll = segment.startsWith('[[') && segment.endsWith(']]');
    final isBracket =
        !optionalCatchAll && segment.startsWith('[') && segment.endsWith(']');
    if (!optionalCatchAll && !isBracket && !segment.startsWith(':')) {
      return (rank: 3, value: segment, minOne: false, optional: false);
    }
    if (optionalCatchAll) {
      final inner = segment.substring(2, segment.length - 2);
      if (!inner.startsWith('...')) {
        throw FormatException(
          'Invalid optional segment "$segment" in "$pattern"',
        );
      }
      if (i != raw.length - 1) {
        throw FormatException('Catch-all segment must be last in "$pattern"');
      }
      return (
        rank: 0,
        value: inner.substring(3),
        minOne: false,
        optional: true,
      );
    }
    final inner = isBracket
        ? segment.substring(1, segment.length - 1)
        : segment.substring(1);
    if (!inner.startsWith('...') && !inner.endsWith('*')) {
      return (rank: 2, value: inner, minOne: false, optional: false);
    }
    if (i != raw.length - 1) {
      throw FormatException('Catch-all segment must be last in "$pattern"');
    }
    return isBracket
        ? (rank: 1, value: inner.substring(3), minOne: true, optional: false)
        : (
            rank: 1,
            value: inner.substring(0, inner.length - 1),
            minOne: false,
            optional: false,
          );
  }

  static List<String> splitPath(String path) =>
      path.split('/').where((s) => s.isNotEmpty).toList();

  static String joinPath(List<String> segments) =>
      segments.isEmpty ? '/' : '/${segments.join('/')}';

  /// Whether [pathSegments] matches without capturing parameters.
  bool matches(List<String> pathSegments) => _run(pathSegments, null) != null;

  /// Returns extracted params, or null when [pathSegments] does not match.
  Map<String, String>? match(List<String> pathSegments) =>
      _run(pathSegments, <String, String>{});

  Map<String, String>? _run(
    List<String> pathSegments,
    Map<String, String>? params,
  ) {
    var index = 0;
    for (final segment in _segments) {
      if (segment.rank <= 1) {
        if (segment.optional && index == pathSegments.length) {
          index = pathSegments.length;
          continue;
        }
        if (segment.minOne && pathSegments.length - index < 1) return null;
        params?[segment.value] = pathSegments.sublist(index).join('/');
        index = pathSegments.length;
      } else {
        if (index >= pathSegments.length) return null;
        if (segment.rank == 3) {
          if (segment.value != pathSegments[index++]) return null;
        } else {
          if (params != null) params[segment.value] = pathSegments[index];
          index++;
        }
      }
    }
    return index == pathSegments.length ? params ?? const {} : null;
  }

  bool get isStatic => _segments.every((s) => s.rank == 3);

  /// Builds a concrete path from [params] for this route pattern.
  String build(Map<String, String> params) {
    final parts = <String>[];
    for (final segment in _segments) {
      if (segment.rank == 3) {
        parts.add(segment.value);
      } else if (segment.rank == 2) {
        parts.add(_param(params, segment.value, allowEmpty: true));
      } else if (segment.rank == 0) {
        final value = params[segment.value];
        if (value == null || value.isEmpty) continue;
        parts.addAll(value.split('/').where((p) => p.isNotEmpty));
      } else {
        parts.addAll(
          _param(
            params,
            segment.value,
            allowEmpty: !segment.minOne,
          ).split('/').where((p) => p.isNotEmpty),
        );
      }
    }
    return joinPath(parts);
  }

  String _param(
    Map<String, String> params,
    String name, {
    required bool allowEmpty,
  }) {
    final value = params[name];
    if (value == null || (!allowEmpty && value.isEmpty)) {
      throw ArgumentError('Missing parameter "$name" for pattern "$source"');
    }
    return value;
  }

  /// Substitutes `:name` placeholders in [target] using captured [params].
  String substitute(String target, Map<String, String> params) =>
      target.replaceAllMapped(
        _placeholder,
        (match) => params[match.group(1)!] ?? match.group(0)!,
      );

  /// Higher specificity first: static > dynamic > catch-all at the first differing segment.
  static int compareSpecificity(PathPattern a, PathPattern b) {
    final length = math.max(a._segments.length, b._segments.length);
    for (var i = 0; i < length; i++) {
      final rankA = i < a._segments.length ? a._segments[i].rank : 0;
      final rankB = i < b._segments.length ? b._segments[i].rank : 0;
      if (rankA != rankB) return rankB.compareTo(rankA);
    }
    return 0;
  }
}
