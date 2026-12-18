import 'dart:io';

import 'config.dart';
import 'handler.dart';
import 'manifest.dart';
import 'prerender_app.dart';

/// Entry point used by `bin/server.dart`.
Future<void> startJasprNext({
  required JasprNextConfig config,
  required RouteManifest manifest,
  int? port,
  String? webDir,
}) async {
  final prerenderOut = Platform.environment['JASPR_NEXT_PRERENDER_OUT'];
  if (prerenderOut != null && prerenderOut.isNotEmpty) {
    await prerenderApp(
      config: config,
      manifest: manifest,
      outputDir: prerenderOut,
    );
    return;
  }
  await runJasprNext(
    config: config,
    manifest: manifest,
    port: port,
    webDir: webDir,
  );
}
