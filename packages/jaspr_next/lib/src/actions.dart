import 'dart:async';

import 'context.dart';
import 'exceptions.dart';

typedef ActionContext = RequestContext;

/// A named server action invoked through `/_nj/action/<name>`.
class ServerAction {
  final String name;
  final FutureOr<Object?> Function(ActionContext ctx, ActionArgs args) run;

  ServerAction(this.name, this.run) {
    if (name.isEmpty || name.contains('/')) {
      throw ArgumentError.value(
        name,
        'name',
        'Action name must be non-empty and must not contain "/".',
      );
    }
  }
}

class ServerActionAnnotation {
  const ServerActionAnnotation();
}

/// Marks a top-level [ServerAction] variable for registration by the codegen.
const serverAction = ServerActionAnnotation();

/// URL for an HTML form or fetch call targeting [action].
String actionUrl(ServerAction action) =>
    '/_nj/action/${Uri.encodeComponent(action.name)}';

/// Typed accessors over decoded action arguments (JSON object or form fields).
class ActionArgs {
  final Map<String, Object?> values;
  final bool fromForm;

  const ActionArgs(this.values, {this.fromForm = false});

  Object? operator [](String name) => values[name];
  bool has(String name) => values[name] != null;

  String? string(String name) {
    final value = values[name];
    if (value == null || value is String) return value as String?;
    throw BadRequest('Field "$name" must be a string');
  }

  String requireString(String name) =>
      string(name) ?? (throw BadRequest('Missing field "$name"'));
  String stringOr(String name, String fallback) => string(name) ?? fallback;

  int? integer(String name) {
    final value = values[name];
    if (value == null) return null;
    if (value is num) return value.toInt();
    if (value is String && int.tryParse(value) != null) return int.parse(value);
    throw BadRequest('Field "$name" must be an integer');
  }

  int requireInt(String name) =>
      integer(name) ?? (throw BadRequest('Missing field "$name"'));
  int intOr(String name, int fallback) => integer(name) ?? fallback;

  double? number(String name) {
    final value = values[name];
    if (value == null) return null;
    if (value is num) return value.toDouble();
    if (value is String && double.tryParse(value) != null) {
      return double.parse(value);
    }
    throw BadRequest('Field "$name" must be a number');
  }

  double requireDouble(String name) =>
      number(name) ?? (throw BadRequest('Missing field "$name"'));

  bool boolean(String name, {bool fallback = false}) {
    final value = values[name];
    if (value == null) return fallback;
    if (value is bool) return value;
    if (value is num) return value != 0;
    if (value is String) {
      const truthy = {'on', 'true', '1', 'yes'};
      return truthy.contains(value.trim().toLowerCase());
    }
    return fallback;
  }

  bool requireBoolean(String name) {
    if (values[name] == null) throw BadRequest('Missing field "$name"');
    return boolean(name);
  }

  T? json<T>(String name) {
    final value = values[name];
    if (value == null) return null;
    if (value is T) return value as T;
    throw BadRequest('Field "$name" has an invalid type');
  }

  T requireJson<T>(String name) {
    if (values[name] == null) throw BadRequest('Missing field "$name"');
    return json<T>(name) as T;
  }

  /// Decodes a model from a field using a custom [fromJson] function.
  T requireModel<T>(String name, T Function(Object? value) fromJson) {
    final value = values[name];
    if (value == null) throw BadRequest('Missing field "$name"');
    try {
      return fromJson(value);
    } catch (_) {
      throw BadRequest('Field "$name" is invalid');
    }
  }
}
