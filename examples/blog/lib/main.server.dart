/// Server entrypoint used by `jaspr_builder` to discover `@client`
/// components reachable from the application routes.
///
/// The actual HTTP server lives in `bin/server.dart`; this file only exposes
/// the route sources so generated `main.server.options.dart` registers all
/// client components and injects the compiled client script.
library;

import '.jaspr_next/server_sources.g.dart' as sources;

Object mainServerSources() => sources.collectServerSources();
