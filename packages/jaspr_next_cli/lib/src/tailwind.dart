import 'dart:io';

import 'package:path/path.dart' as p;

const _skip = '[jaspr_next]';

/// Compiles `web/**.tw.css` files with the standalone `tailwindcss` CLI.
Future<bool> runTailwindBuild(String root, {bool verbose = true}) async {
  final webDir = Directory(p.join(root, 'web'));
  if (!webDir.existsSync()) return true;
  final twFiles =
      webDir
          .listSync(recursive: true)
          .whereType<File>()
          .where((f) => f.path.endsWith('.tw.css'))
          .toList()
        ..sort((a, b) => a.path.compareTo(b.path));
  if (twFiles.isEmpty) return true;

  if (!await _hasTailwindCli()) {
    stderr.writeln(
      '$_skip tailwindcss CLI not found; skipping Tailwind build. '
      'Install the standalone Tailwind CLI and make sure `tailwindcss` is on PATH.',
    );
    return true;
  }
  if (verbose) stdout.writeln('$_skip Building Tailwind styles...');
  final configFile = File(p.join(root, 'tailwind.config.js'));
  final hasConfig = configFile.existsSync();
  for (final input in twFiles) {
    final relative = p.relative(input.path, from: webDir.path);
    final target = File(
      p.join(
        webDir.path,
        '${relative.substring(0, relative.length - '.tw.css'.length)}.css',
      ),
    );
    final result = await Process.run(
      'tailwindcss',
      [
        '--input',
        input.path,
        '--output',
        target.path,
        if (hasConfig) ...[
          '--config',
          configFile.path,
        ] else ...[
          '--content',
          p.join(root, '{app,lib,web}', '**', '*.dart'),
        ],
      ],
      workingDirectory: root,
      runInShell: true,
    );
    if (result.exitCode != 0) {
      stderr.writeln(
        '$_skip tailwindcss failed for ${p.relative(input.path, from: root)}:',
      );
      if (result.stdout.toString().trim().isNotEmpty) {
        stderr.writeln(result.stdout);
      }
      if (result.stderr.toString().trim().isNotEmpty) {
        stderr.writeln(result.stderr);
      }
      return false;
    }
  }
  if (verbose) {
    stdout.writeln('$_skip Compiled ${twFiles.length} Tailwind stylesheet(s).');
  }
  return true;
}

Future<bool> _hasTailwindCli() async {
  try {
    return (await Process.run('tailwindcss', [
          '--help',
        ], runInShell: true)).exitCode ==
        0;
  } catch (_) {
    return false;
  }
}
