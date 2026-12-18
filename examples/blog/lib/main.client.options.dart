// dart format off
// ignore_for_file: type=lint

// GENERATED FILE, DO NOT MODIFY
// Generated with jaspr_builder

import 'package:jaspr/client.dart';

import 'package:blog_example/components/counter.dart' deferred as _counter;
import 'package:blog_example/components/router_probe.dart'
    deferred as _router_probe;

/// Default [ClientOptions] for use with your Jaspr project.
///
/// Use this to initialize Jaspr **before** calling [runApp].
///
/// Example:
/// ```dart
/// import 'main.client.options.dart';
///
/// void main() {
///   Jaspr.initializeApp(
///     options: defaultClientOptions,
///   );
///
///   runApp(...);
/// }
/// ```
ClientOptions get defaultClientOptions => ClientOptions(clients: _$clients);

// A top-level function, so hot reload picks up added or removed clients.
Map<String, ClientLoader> _$clients() => {
  'counter': ClientLoader(
    (p) => _counter.Counter(initial: p.get<int>('initial')),
    loader: _counter.loadLibrary,
    libraryId: kDebugMode
        ? 'package:blog_example/components/counter.dart'
        : null,
  ),
  'router_probe': ClientLoader(
    (p) => _router_probe.RouterProbe(),
    loader: _router_probe.loadLibrary,
    libraryId: kDebugMode
        ? 'package:blog_example/components/router_probe.dart'
        : null,
  ),
};
