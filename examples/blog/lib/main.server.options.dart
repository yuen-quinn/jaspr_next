// dart format off
// ignore_for_file: type=lint

// GENERATED FILE, DO NOT MODIFY
// Generated with jaspr_builder

import 'package:jaspr/server.dart';
import 'package:blog_example/components/counter.dart' as _counter;
import 'package:blog_example/components/router_probe.dart' as _router_probe;

/// Default [ServerOptions] for use with your Jaspr project.
///
/// Use this to initialize Jaspr **before** calling [runApp].
///
/// Example:
/// ```dart
/// import 'main.server.options.dart';
///
/// void main() {
///   Jaspr.initializeApp(
///     options: defaultServerOptions,
///   );
///
///   runApp(...);
/// }
/// ```
ServerOptions get defaultServerOptions => ServerOptions(
  clientId: 'main.client.dart.js',
  clients: {
    _counter.Counter: ClientTarget<_counter.Counter>(
      'counter',
      params: __counterCounter,
    ),
    _router_probe.RouterProbe: ClientTarget<_router_probe.RouterProbe>(
      'router_probe',
    ),
  },
);

Map<String, Object?> __counterCounter(_counter.Counter c) => {
  'initial': c.initial,
};
