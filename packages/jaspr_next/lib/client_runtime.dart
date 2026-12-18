/// Browser runtime for jaspr_next: starts Jaspr hydration with the client router.
library;

export 'package:jaspr/client.dart' hide AppContext;

export 'client.dart' hide runApp;
export 'src/client/router.dart' show JasprNextClientApp, runJasprNextClient;
