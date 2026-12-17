import 'dart:io';

import 'package:path/path.dart' as p;

const _skip = '[njaspr]';

/// Compiles `web/**.tw.css` files using the `jaspr_tailwind` builder.
Future<bool> runTailwindBuild(String root, {bool verbose = true}) async {
  final webDir = Directory(p.join(root, 'web'));
  if (!webDir.existsSync()) return true;
  final twFiles =
      webDir.listSync(recursive: true).whereType<File>().where((f) => f.path.endsWith('.tw.css')).toList()
        ..sort((a, b) => a.path.compareTo(b.path));
  if (twFiles.isEmpty) return true;

  final pubspecFile = File(p.join(root, 'pubspec.yaml'));
  final pubspec = pubspecFile.existsSync() ? pubspecFile.readAsStringSync() : '';
  if (!RegExp(r'^\s*jaspr_tailwind\s*:', multiLine: true).hasMatch(pubspec)) {
    stderr.writeln('$_skip Found .tw.css files but jaspr_tailwind is not in pubspec.yaml; skipping Tailwind build.');
    return true;
  }
  if (!await _hasTailwindCli()) {
    stderr.writeln(
      '$_skip tailwindcss CLI not found; skipping Tailwind build. '
      'Install the standalone Tailwind CLI and make sure `tailwindcss` is on PATH.',
    );
    return true;
  }
  if (verbose) stdout.writeln('$_skip Building Tailwind styles with jaspr_tailwind...');
  final result = await Process.run(
    Platform.resolvedExecutable,
    ['run', 'build_runner', 'build'],
    workingDirectory: root,
  );
  if (result.exitCode != 0) {
    stderr.writeln('$_skip jaspr_tailwind build failed:');
    if (result.stdout.toString().trim().isNotEmpty) stderr.writeln(result.stdout);
    if (result.stderr.toString().trim().isNotEmpty) stderr.writeln(result.stderr);
    return false;
  }

  final packageName =
      RegExp(r'^name:\s*([A-Za-z0-9_]+)', multiLine: true).firstMatch(pubspec)?.group(1);
  if (packageName == null) {
    stderr.writeln('$_skip Could not read package name from pubspec.yaml.');
    return false;
  }
  for (final input in twFiles) {
    final relative = p.relative(input.path, from: webDir.path);
    final cssRelative = '${relative.substring(0, relative.length - '.tw.css'.length)}.css';
    final generated = File(
      p.join(root, '.dart_tool', 'build', 'generated', packageName, 'web', cssRelative),
    );
    if (!generated.existsSync()) {
      stderr.writeln('$_skip Tailwind output missing: ${p.relative(generated.path, from: root)}');
      return false;
    }
    final target = File(p.join(webDir.path, cssRelative));
    await target.parent.create(recursive: true);
    await generated.copy(target.path);
  }
  if (verbose) stdout.writeln('$_skip Compiled ${twFiles.length} Tailwind stylesheet(s).');
  return true;
}

Future<bool> _hasTailwindCli() async {
  try {
    return (await Process.run('tailwindcss', ['--help'], runInShell: true)).exitCode == 0;
  } catch (_) {
    return false;
  }
}
