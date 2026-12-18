import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:args/args.dart' show ArgParser, ArgResults;
import 'package:args/command_runner.dart';
import 'package:jaspr_next_env/jaspr_next_env.dart';
import 'package:path/path.dart' as p;

import 'client_build.dart';
import 'create.dart';
import 'generator.dart';
import 'model.dart';
import 'scanner.dart';
import 'tailwind.dart';

const _missingServer =
    '[jaspr_next] Missing bin/server.dart. It should call '
    'runJasprNext(config: config, manifest: buildManifest()) or orm.serveWithOrm(...).';

Map<String, String> _projectEnv(
  String root, {
  required bool dev,
  bool log = false,
}) {
  return loadEnvConfig(
    root,
    dev: dev,
    install: false,
    log: log ? (message) => stdout.writeln('[jaspr_next] $message') : null,
  ).values;
}

Future<void> runCli(List<String> args) async {
  final runner =
      CommandRunner<int>(
          'jaspr_next',
          'jaspr_next: Next.js-style backend framework for Jaspr.',
        )
        ..addCommand(_codegenCommand())
        ..addCommand(_routesCommand())
        ..addCommand(_devCommand())
        ..addCommand(_buildCommand())
        ..addCommand(_startCommand())
        ..addCommand(_tailwindCommand())
        ..addCommand(_dbCommand())
        ..addCommand(_createCommand());
  try {
    final code = await runner.run(args);
    if (code != null) exitCode = code;
  } on UsageException catch (error) {
    stderr.writeln(error);
    exitCode = 64;
  } on CodegenException catch (error) {
    stderr.writeln('[jaspr_next] ${error.message}');
    exitCode = 1;
  }
}

final class _FnCommand extends Command<int> {
  _FnCommand(
    this.name,
    this.description, {
    bool rootOption = true,
    bool appDirOption = false,
    void Function(ArgParser parser)? configure,
    required Future<int> Function(ArgResults args) run,
  }) : _run = run {
    if (rootOption) {
      argParser.addOption(
        'root',
        help: 'Project root directory.',
        defaultsTo: '.',
      );
    }
    if (appDirOption) {
      argParser.addOption(
        'app-dir',
        help: 'Directory containing routes.',
        defaultsTo: 'lib/app',
      );
    }
    configure?.call(argParser);
  }

  @override
  final String name;
  @override
  final String description;
  final Future<int> Function(ArgResults args) _run;

  @override
  Future<int> run() => _run(argResults!);
}

String _root(ArgResults args) =>
    p.normalize(p.absolute(args['root'] as String));

_FnCommand _dbCommand() => _FnCommand(
  'db',
  'Run lib/db.dart commands: generate, migrate, rollback, status, reset.',
  configure: (parser) => parser
    ..addFlag('force', help: 'Forward --force to db.dart.', negatable: false)
    ..addFlag(
      'dry-run',
      help: 'Forward --dry-run to db.dart.',
      negatable: false,
    )
    ..addFlag(
      'allow-destructive',
      help: 'Forward --allow-destructive to db.dart.',
      negatable: false,
    )
    ..addOption('steps', help: 'Forward --steps=N to db.dart.'),
  run: (args) async {
    final rest = args.rest;
    if (rest.isEmpty) {
      stderr.writeln(
        '[jaspr_next] Usage: jaspr_next db <generate|migrate|rollback|status|reset> [--force]',
      );
      return 64;
    }
    final root = _root(args);
    final dbFile = p.join(root, 'lib', 'db.dart');
    if (!File(dbFile).existsSync()) {
      stderr.writeln('[jaspr_next] Missing lib/db.dart.');
      return 1;
    }
    final result = await Process.run(
      Platform.resolvedExecutable,
      [
        'run',
        p.relative(dbFile, from: root),
        ...rest,
        if (args['force'] as bool) '--force',
        if (args['dry-run'] as bool) '--dry-run',
        if (args['allow-destructive'] as bool) '--allow-destructive',
        if (args['steps'] != null) '--steps=${args['steps']}',
      ],
      workingDirectory: root,
      environment: _projectEnv(root, dev: true, log: true),
      includeParentEnvironment: false,
    );
    stdout.write(result.stdout);
    stderr.write(result.stderr);
    return result.exitCode;
  },
);

_FnCommand _codegenCommand() => _FnCommand(
  'codegen',
  'Scan lib/ and generate .jaspr_next/*.g.dart files.',
  appDirOption: true,
  run: (args) async {
    final result = scanProject(_root(args), appDir: args['app-dir'] as String);
    generateProject(result);
    for (final warning in result.i18n?.warnings ?? const <String>[]) {
      stderr.writeln('[jaspr_next] i18n warning: $warning');
    }
    stdout.writeln(
      '[jaspr_next] Generated ${result.pages.length} page route(s), '
      '${result.apis.length} API route(s), ${result.actions.length} action(s)'
      '${result.i18n == null ? '' : ', ${result.i18n!.messages.length} locale(s)'}.',
    );
    return 0;
  },
);

_FnCommand _routesCommand() => _FnCommand(
  'routes',
  'Print the route table without generating files.',
  appDirOption: true,
  run: (args) async {
    final result = scanProject(_root(args), appDir: args['app-dir'] as String);
    stdout.writeln('PAGES');
    for (final page in result.pages) {
      stdout.writeln(
        '  ${page.path.padRight(32)} ${result.rel(page.pageFile)}',
      );
    }
    for (final (title, lines) in [
      (
        'API ROUTES',
        [
          for (final api in result.apis)
            '  ${api.path.padRight(32)} ${result.rel(api.file)}',
        ],
      ),
      (
        'ACTIONS',
        [
          for (final a in result.actions)
            '  ${a.variableName}  ${result.rel(a.file)}',
        ],
      ),
    ]) {
      if (lines.isEmpty) continue;
      stdout.writeln(title);
      for (final line in lines) {
        stdout.writeln(line);
      }
    }
    return 0;
  },
);

_FnCommand _devCommand() {
  Process? child;
  Timer? debounce;
  var restarting = false;
  final subscriptions = <StreamSubscription<Object?>>[];

  Future<void> stopServer() async {
    final current = child;
    child = null;
    if (current == null) return;
    current.kill(ProcessSignal.sigterm);
    await current.exitCode.timeout(
      const Duration(seconds: 3),
      onTimeout: () {
        current.kill(ProcessSignal.sigkill);
        return -1;
      },
    );
  }

  return _FnCommand(
    'dev',
    'Generate code, start the server and reload on changes.',
    appDirOption: true,
    run: (args) async {
      final root = _root(args);
      final appDir = args['app-dir'] as String;
      var loggedEnv = false;
      bool regenerate() {
        try {
          final result = scanProject(root, appDir: appDir);
          generateProject(result);
          stdout.writeln(
            '[jaspr_next] Codegen ok (${result.pages.length} page, ${result.apis.length} api, '
            '${result.actions.length} actions).',
          );
          return true;
        } on CodegenException catch (error) {
          stderr.writeln('[jaspr_next] ${error.message}');
          return false;
        }
      }

      Future<void> startServer() async {
        final entry = p.join(root, 'bin', 'server.dart');
        if (!File(entry).existsSync()) {
          stderr.writeln(_missingServer);
          exitCode = 1;
          return;
        }
        final clientCode = await runClientBuild(
          root: root,
          assetDir: Directory(p.join(root, 'web')),
          release: true,
          log: false,
        );
        if (clientCode != 0) {
          stderr.writeln(
            '[jaspr_next] Client build failed (exit $clientCode).',
          );
          return;
        }
        final dill = p.join(root, '.jaspr_next', 'dev_server.dill');
        final compile = await Process.run(Platform.resolvedExecutable, [
          'compile',
          'kernel',
          entry,
          '-o',
          dill,
        ], workingDirectory: root);
        if (compile.exitCode != 0) {
          stderr
            ..writeln('[jaspr_next] Compilation failed:')
            ..writeln(compile.stdout)
            ..writeln(compile.stderr);
          return;
        }
        child = await Process.start(
          Platform.resolvedExecutable,
          [dill],
          workingDirectory: root,
          environment: {
            ..._projectEnv(root, dev: true, log: !loggedEnv),
            'JASPR_NEXT_DEV': '1',
          },
          includeParentEnvironment: false,
          mode: ProcessStartMode.inheritStdio,
        );
        loggedEnv = true;
        unawaited(
          child!.exitCode.then((code) {
            if (child != null) {
              stderr.writeln('[jaspr_next] Server exited with code $code');
            }
          }),
        );
      }

      void onEvent(FileSystemEvent event) {
        final normalized = p.normalize(p.absolute(event.path));
        if (!normalized.endsWith('.dart') ||
            normalized.endsWith('.options.dart') ||
            ['.jaspr_next', '.dart_tool', 'build'].any(
              (dir) => normalized.contains('${p.separator}$dir${p.separator}'),
            )) {
          return;
        }
        debounce?.cancel();
        debounce = Timer(const Duration(milliseconds: 250), () async {
          if (restarting) return;
          restarting = true;
          try {
            if (regenerate()) {
              if (!await runTailwindBuild(root, verbose: false)) {
                stderr.writeln(
                  '[jaspr_next] Tailwind build failed; keeping previous CSS.',
                );
              }
              await stopServer();
              await startServer();
            }
          } finally {
            restarting = false;
          }
        });
      }

      if (!regenerate()) return 1;
      await runTailwindBuild(root);
      await startServer();
      final watchDirs = {p.join(root, appDir), p.join(root, 'lib')};
      for (final path in watchDirs) {
        final dir = Directory(path);
        if (dir.existsSync()) {
          subscriptions.add(dir.watch(recursive: true).listen(onEvent));
        }
      }
      subscriptions.add(
        Directory(root).watch().listen((event) {
          if (p.basename(event.path) == 'jaspr_next.config.dart') {
            onEvent(event);
          }
        }),
      );
      final completer = Completer<int>();
      subscriptions.add(
        ProcessSignal.sigint.watch().listen((_) async {
          await stopServer();
          if (!completer.isCompleted) completer.complete(0);
        }),
      );
      stdout.writeln('[jaspr_next] Dev server running. Press Ctrl+C to stop.');
      final code = await completer.future;
      await stopServer();
      debounce?.cancel();
      for (final subscription in subscriptions) {
        await subscription.cancel();
      }
      return code;
    },
  );
}

_FnCommand _buildCommand() => _FnCommand(
  'build',
  'Generate code, compile the server executable and copy assets.',
  appDirOption: true,
  configure: (parser) => parser.addFlag(
    'skip-prerender',
    help:
        'Skip prerendering (useful in Docker/CI builds without database access).',
    negatable: false,
  ),
  run: (args) async {
    final root = _root(args);
    final scan = scanProject(root, appDir: args['app-dir'] as String);
    generateProject(scan);
    if (!await runTailwindBuild(root)) return 1;
    if (!File(p.join(root, 'bin', 'server.dart')).existsSync()) {
      stderr.writeln(_missingServer);
      return 1;
    }
    final buildDir = Directory(p.join(root, 'build', 'jaspr_next'))
      ..createSync(recursive: true);
    final clientCode = await runClientBuild(
      root: root,
      assetDir: Directory(p.join(buildDir.path, 'web')),
      release: true,
      log: true,
    );
    if (clientCode != 0) return clientCode;
    final output = p.join(buildDir.path, 'server');
    stdout.writeln('[jaspr_next] Compiling server...');
    final process = await Process.start(
      Platform.resolvedExecutable,
      ['compile', 'exe', 'bin/server.dart', '-o', output],
      workingDirectory: root,
      mode: ProcessStartMode.inheritStdio,
    );
    final code = await process.exitCode;
    if (code != 0) {
      stderr.writeln('[jaspr_next] Compilation failed (exit $code).');
      return code;
    }
    final webDirectory = Directory(p.join(root, 'web'));
    if (webDirectory.existsSync()) {
      _copyDirectory(webDirectory, Directory(p.join(buildDir.path, 'web')));
    }
    if (args['skip-prerender'] as bool) {
      stdout.writeln('[jaspr_next] Skipping prerender (--skip-prerender).');
    } else {
      stdout.writeln('[jaspr_next] Prerendering...');
      final prerender = await Process.start(
        output,
        const [],
        workingDirectory: root,
        environment: {
          ..._projectEnv(root, dev: false, log: true),
          'JASPR_NEXT_PRERENDER_OUT': p.join(buildDir.path, 'static'),
        },
        includeParentEnvironment: false,
      );
      final outBuffer = StringBuffer(), errBuffer = StringBuffer();
      prerender.stdout.transform(utf8.decoder).listen(outBuffer.write);
      prerender.stderr.transform(utf8.decoder).listen(errBuffer.write);
      int prerenderCode;
      try {
        prerenderCode = await prerender.exitCode.timeout(
          const Duration(seconds: 60),
        );
      } on TimeoutException {
        prerender.kill(ProcessSignal.sigkill);
        stderr.writeln(
          '[jaspr_next] Prerender timed out. Make sure bin/server.dart calls startJasprNext(...) '
          'so it can run in prerender mode.',
        );
        return 1;
      }
      if (outBuffer.isNotEmpty) stdout.write(outBuffer);
      if (errBuffer.isNotEmpty) stderr.write(errBuffer);
      if (prerenderCode != 0) {
        stderr.writeln('[jaspr_next] Prerender failed (exit $prerenderCode).');
        return prerenderCode;
      }
    }
    final clientJs = File(p.join(buildDir.path, 'web', 'main.client.dart.js'));
    final clientSize = clientJs.existsSync()
        ? '${(clientJs.lengthSync() / 1024).toStringAsFixed(1)} KB'
        : 'none';
    stdout
      ..writeln(
        '[jaspr_next] Routes: ${scan.pages.length} page(s), '
        '${scan.apis.length} API route(s)'
        '${scan.pagesRoutes.isEmpty ? '' : ', ${scan.pagesRoutes.length} pages-router page(s)'}.',
      )
      ..writeln('[jaspr_next] Client bundle: $clientSize')
      ..writeln(
        '[jaspr_next] Build complete: ${p.relative(buildDir.path, from: root)}',
      )
      ..writeln('[jaspr_next] Run with `jaspr_next start`.');
    return 0;
  },
);

_FnCommand _startCommand() => _FnCommand(
  'start',
  'Run the compiled production server.',
  run: (args) async {
    final buildDir = p.join(_root(args), 'build', 'jaspr_next');
    final executable = p.join(buildDir, 'server');
    if (!File(executable).existsSync()) {
      stderr.writeln(
        '[jaspr_next] No build found at $executable. Run `jaspr_next build` first.',
      );
      return 1;
    }
    final process = await Process.start(
      executable,
      const [],
      workingDirectory: buildDir,
      environment: _projectEnv(_root(args), dev: false),
      includeParentEnvironment: false,
      mode: ProcessStartMode.inheritStdio,
    );
    ProcessSignal.sigint.watch().listen(
      (_) => process.kill(ProcessSignal.sigterm),
    );
    return process.exitCode;
  },
);

_FnCommand _createCommand() => _FnCommand(
  'create',
  'Create a new jaspr_next app with Riverpod and Tailwind defaults.',
  rootOption: false,
  configure: (parser) => parser
    ..addOption(
      'framework-path',
      help:
          'Path to the jaspr_next repository root (uses local path dependencies).',
    )
    ..addFlag(
      'force',
      negatable: false,
      help: 'Write into a non-empty directory.',
    ),
  run: (args) async {
    if (args.rest.isEmpty) {
      stderr.writeln(
        'Usage: jaspr_next create <directory> [--framework-path <path>] [--force]',
      );
      return 64;
    }
    final target = args.rest.first;
    try {
      final result = await createProject(
        target: target,
        frameworkPath: args['framework-path'] as String?,
        force: args['force'] as bool,
      );
      stdout
        ..writeln(
          '[jaspr_next] Created ${result.packageName} in ${result.directory.path} '
          '(${result.pages} pages, ${result.apis} API routes).',
        )
        ..writeln('[jaspr_next] Next steps:')
        ..writeln('  cd $target')
        ..writeln('  dart pub get')
        ..writeln('  dart run jaspr_next_cli dev');
      return 0;
    } on CodegenException catch (error) {
      stderr.writeln('[jaspr_next] ${error.message}');
      return 1;
    }
  },
);

_FnCommand _tailwindCommand() => _FnCommand(
  'tailwind',
  'Compile web/*.tw.css with the tailwindcss CLI.',
  appDirOption: true,
  run: (args) async => await runTailwindBuild(_root(args)) ? 0 : 1,
);

void _copyDirectory(Directory source, Directory target) {
  target.createSync(recursive: true);
  for (final entry in source.listSync(recursive: true)) {
    final destination = p.join(
      target.path,
      p.relative(entry.path, from: source.path),
    );
    if (entry is Directory) {
      Directory(destination).createSync(recursive: true);
    } else if (entry is File) {
      Directory(p.dirname(destination)).createSync(recursive: true);
      entry.copySync(destination);
    }
  }
}
