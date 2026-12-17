/// Parser and variable expansion for `.env` files.
library;

const _maxExpansionDepth = 10;

/// Parses the contents of a `.env` file into a key/value map.
///
/// Supports comments, blank lines, an optional `export ` prefix, single-quoted
/// (literal), double-quoted (escaped, multiline) and unquoted values. Variable
/// references such as `$KEY`, `${KEY}`, `${KEY:-default}` and `${KEY-default}`
/// are expanded against [environment] and keys defined earlier in the same
/// content unless [expand] is false.
///
/// [environment] takes precedence over keys defined in [contents] during
/// expansion, matching the loader's precedence rules. It is not included in
/// the returned map.
Map<String, String> parseDotenv(
  String contents, {
  Map<String, String>? environment,
  bool expand = true,
}) {
  final source = contents
      .replaceFirst('\ufeff', '')
      .replaceAll('\r\n', '\n')
      .replaceAll('\r', '\n');
  final result = <String, String>{};
  String? lookup(String name) => environment?[name] ?? result[name];

  var i = 0;
  while (i < source.length) {
    // Skip whitespace, blank lines and full-line comments.
    while (i < source.length) {
      final char = source.codeUnitAt(i);
      if (char == 0x0A || char == 0x20 || char == 0x09) {
        i++;
        continue;
      }
      if (char == 0x23) {
        while (i < source.length && source[i] != '\n') {
          i++;
        }
        continue;
      }
      break;
    }
    if (i >= source.length) break;

    // Optional `export ` prefix.
    if (source.startsWith('export', i)) {
      final after = i + 6;
      if (after < source.length && _isHorizontalSpace(source[after])) {
        i = after;
        while (i < source.length && _isHorizontalSpace(source[i])) {
          i++;
        }
      }
    }

    final keyStart = i;
    while (i < source.length && _isKeyChar(source[i])) {
      i++;
    }
    final key = source.substring(keyStart, i);
    while (i < source.length && _isHorizontalSpace(source[i])) {
      i++;
    }
    if (key.isEmpty || i >= source.length || source[i] != '=') {
      while (i < source.length && source[i] != '\n') {
        i++;
      }
      continue;
    }
    i++; // '='
    while (i < source.length && _isHorizontalSpace(source[i])) {
      i++;
    }

    final String value;
    if (i < source.length && (source[i] == '"' || source[i] == "'")) {
      final quote = source[i++];
      final buffer = StringBuffer();
      while (i < source.length) {
        final char = source[i];
        if (char == quote) {
          i++;
          break;
        }
        if (quote == '"' && char == r'\' && i + 1 < source.length) {
          final next = source[i + 1];
          switch (next) {
            case 'n':
              buffer.write('\n');
            case 'r':
              buffer.write('\r');
            case 't':
              buffer.write('\t');
            case '"':
              buffer.write('"');
            case "'":
              buffer.write("'");
            case r'\':
              buffer.write(r'\');
            case r'$':
              buffer.write(expand ? r'\$' : r'$');
            default:
              buffer.write(next);
          }
          i += 2;
          continue;
        }
        buffer.write(char);
        i++;
      }
      // Skip trailing whitespace and an optional comment until end of line.
      while (i < source.length && _isHorizontalSpace(source[i])) {
        i++;
      }
      if (i < source.length && source[i] == '#') {
        while (i < source.length && source[i] != '\n') {
          i++;
        }
      } else {
        while (i < source.length && source[i] != '\n') {
          i++;
        }
      }
      final raw = buffer.toString();
      value = expand && quote == '"' ? _expand(raw, lookup, 0) : raw;
    } else {
      final lineEnd = source.indexOf('\n', i);
      final end = lineEnd == -1 ? source.length : lineEnd;
      var raw = source.substring(i, end);
      i = end;
      final hash = _inlineCommentStart(raw);
      if (hash >= 0) raw = raw.substring(0, hash);
      raw = raw.trim();
      value = expand ? _expand(raw, lookup, 0) : raw;
    }
    result[key] = value;
  }
  return result;
}

/// Expands `$NAME`, `${NAME}`, `${NAME:-default}` and `${NAME-default}`
/// references in [input] using [environment].
String expandEnvVariables(
  String input, {
  Map<String, String>? environment,
}) {
  final values = environment ?? const <String, String>{};
  return _expand(input, (name) => values[name], 0);
}

/// Expands variables in [input] using [lookup] to resolve names.
///
/// Internal helper used by the multi-file loader to expand values against the
/// merged set of all `.env` files.
String expandDotenvWithLookup(
  String input,
  String? Function(String name) lookup,
) => _expand(input, lookup, 0);

String _expand(
  String input,
  String? Function(String name) lookup,
  int depth,
) {
  if (depth > _maxExpansionDepth) return input;
  final out = StringBuffer();
  var i = 0;
  while (i < input.length) {
    final char = input[i];
    if (char == r'\' && i + 1 < input.length && input[i + 1] == r'$') {
      out.write(r'$');
      i += 2;
      continue;
    }
    if (char != r'$') {
      out.write(char);
      i++;
      continue;
    }
    if (i + 1 < input.length && input[i + 1] == '{') {
      final end = _findClosingBrace(input, i + 2);
      if (end == -1) {
        out.write(char);
        i++;
        continue;
      }
      final expr = input.substring(i + 2, end);
      out.write(_resolveBraced(expr, lookup, depth));
      i = end + 1;
      continue;
    }
    final match = _namePattern.matchAsPrefix(input, i + 1);
    if (match == null) {
      out.write(char);
      i++;
      continue;
    }
    final name = match.group(0)!;
    final value = lookup(name);
    out.write(value == null ? '' : _expand(value, lookup, depth + 1));
    i = match.end;
  }
  return out.toString();
}

String _resolveBraced(
  String expr,
  String? Function(String name) lookup,
  int depth,
) {
  var nameEnd = 0;
  while (nameEnd < expr.length && _isNameChar(expr[nameEnd])) {
    nameEnd++;
  }
  final name = expr.substring(0, nameEnd);
  if (name.isEmpty || !_isNameStart(expr[0])) {
    return '\${$expr}';
  }
  final rest = expr.substring(nameEnd);
  if (rest.isEmpty) {
    final value = lookup(name);
    return value == null ? '' : _expand(value, lookup, depth + 1);
  }
  final String operator;
  final String argument;
  if (rest.startsWith(':-')) {
    operator = ':-';
    argument = rest.substring(2);
  } else if (rest.startsWith('-')) {
    operator = '-';
    argument = rest.substring(1);
  } else if (rest.startsWith(':+')) {
    operator = ':+';
    argument = rest.substring(2);
  } else if (rest.startsWith('+')) {
    operator = '+';
    argument = rest.substring(1);
  } else {
    return '\${$expr}';
  }
  final value = lookup(name);
  switch (operator) {
    case ':-':
      return value == null || value.isEmpty
          ? _expand(argument, lookup, depth + 1)
          : _expand(value, lookup, depth + 1);
    case '-':
      return value == null
          ? _expand(argument, lookup, depth + 1)
          : _expand(value, lookup, depth + 1);
    case ':+':
      return value != null && value.isNotEmpty
          ? _expand(argument, lookup, depth + 1)
          : '';
    case '+':
      return value != null ? _expand(argument, lookup, depth + 1) : '';
  }
  return '';
}

int _findClosingBrace(String input, int start) {
  var depth = 1;
  for (var i = start; i < input.length; i++) {
    final char = input[i];
    if (char == r'$' && i + 1 < input.length && input[i + 1] == '{') {
      depth++;
      i++;
    } else if (char == '}') {
      depth--;
      if (depth == 0) return i;
    }
  }
  return -1;
}

int _inlineCommentStart(String raw) {
  for (var i = 0; i < raw.length; i++) {
    if (raw[i] == '#' && (i == 0 || _isHorizontalSpace(raw[i - 1]))) {
      return i;
    }
  }
  return -1;
}

bool _isHorizontalSpace(String char) => char == ' ' || char == '\t';

bool _isKeyChar(String char) {
  final code = char.codeUnitAt(0);
  return (code >= 0x30 && code <= 0x39) ||
      (code >= 0x41 && code <= 0x5A) ||
      (code >= 0x61 && code <= 0x7A) ||
      char == '_' ||
      char == '.' ||
      char == '-';
}

bool _isNameStart(String char) {
  final code = char.codeUnitAt(0);
  return (code >= 0x41 && code <= 0x5A) ||
      (code >= 0x61 && code <= 0x7A) ||
      char == '_';
}

bool _isNameChar(String char) {
  final code = char.codeUnitAt(0);
  return (code >= 0x30 && code <= 0x39) ||
      (code >= 0x41 && code <= 0x5A) ||
      (code >= 0x61 && code <= 0x7A) ||
      char == '_';
}

final _namePattern = RegExp(r'[A-Za-z_][A-Za-z0-9_]*');
