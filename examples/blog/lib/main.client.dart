/// Client entrypoint compiled to JavaScript by `jaspr_builder` /
/// `build_web_compilers`.
library;

import 'package:jaspr_next/client_runtime.dart';

import 'main.client.options.dart';

void main() {
  Jaspr.initializeApp(options: defaultClientOptions);
  runJasprNextClient();
}
