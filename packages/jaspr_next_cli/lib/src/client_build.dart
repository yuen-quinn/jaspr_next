import 'dart:io';

import 'package:path/path.dart' as p;

/// Whether the project declares a Jaspr client entrypoint.
bool hasClientEntry(String root) =>
    File(p.join(root, 'lib', 'main.client.dart')).existsSync();

/// Generates Jaspr client/server options with `jaspr_builder` and compiles
/// `lib/main.client.dart` to JavaScript in [assetDir].
///
/// Returns `0` when the project has no client entrypoint.
Future<int> runClientBuild({
  required String root,
  required Directory assetDir,
  bool release = true,
  bool log = true,
}) async {
  if (!hasClientEntry(root)) return 0;
  final pubspec = File(p.join(root, 'pubspec.yaml'));
  final pubspecText = pubspec.existsSync() ? pubspec.readAsStringSync() : '';
  if (!pubspecText.contains('jaspr_builder')) {
    stderr.writeln(
      '[jaspr_next] lib/main.client.dart requires jaspr_builder and build_runner '
      'in dev_dependencies.',
    );
    return 1;
  }
  if (!File(p.join(root, 'lib', 'main.server.dart')).existsSync()) {
    stderr.writeln(
      '[jaspr_next] Missing lib/main.server.dart; it is required to generate '
      'client component options.',
    );
    return 1;
  }
  if (log) {
    stdout.writeln(
      '[jaspr_next] Generating client options with build_runner...',
    );
  }
  final generate = await Process.start(
    Platform.resolvedExecutable,
    ['run', 'build_runner', 'build'],
    workingDirectory: root,
    mode: ProcessStartMode.inheritStdio,
  );
  final generateCode = await generate.exitCode;
  if (generateCode != 0) {
    stderr.writeln(
      '[jaspr_next] Client code generation failed (exit $generateCode).',
    );
    return generateCode;
  }

  assetDir.createSync(recursive: true);
  for (final entity in assetDir.listSync()) {
    if (entity is File &&
        p.basename(entity.path).startsWith('main.client.dart.js')) {
      entity.deleteSync();
    }
  }

  if (log) stdout.writeln('[jaspr_next] Compiling client bundle...');
  final output = p.join(assetDir.path, 'main.client.dart.js');
  final compile = await Process.start(
    Platform.resolvedExecutable,
    [
      'compile',
      'js',
      if (release) '-O2',
      p.join('lib', 'main.client.dart'),
      '-o',
      output,
    ],
    workingDirectory: root,
    mode: ProcessStartMode.inheritStdio,
  );
  final compileCode = await compile.exitCode;
  if (compileCode != 0) {
    stderr.writeln(
      '[jaspr_next] Client compilation failed (exit $compileCode).',
    );
  }
  return compileCode;
}
