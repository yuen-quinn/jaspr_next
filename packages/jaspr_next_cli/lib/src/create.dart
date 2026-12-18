import 'dart:convert';
import 'dart:io';
import 'dart:isolate';

import 'package:path/path.dart' as p;

import 'generator.dart';
import 'model.dart';
import 'scanner.dart';

class CreateResult {
  final Directory directory;
  final String packageName;
  final int pages;
  final int apis;

  const CreateResult({
    required this.directory,
    required this.packageName,
    required this.pages,
    required this.apis,
  });
}

const _templatePackageName = 'blog_example';
const _templateDirName = 'examples/blog';
const _skipDirs = {'.dart_tool', '.jaspr_next', '.nj_orm', 'build', '.git'};
const _binaryExtensions = {
  '.ico',
  '.png',
  '.jpg',
  '.jpeg',
  '.gif',
  '.webp',
  '.woff',
  '.woff2',
  '.ttf',
  '.otf',
  '.eot',
};

/// Creates a new jaspr_next project scaffold in [target] by copying
/// `examples/blog` and rewriting its package name and dependencies.
Future<CreateResult> createProject({
  required String target,
  String? frameworkPath,
  bool force = false,
}) async {
  final directory = Directory(p.normalize(p.absolute(target)));
  if (directory.existsSync() && !force && directory.listSync().isNotEmpty) {
    throw CodegenException(
      'Directory ${directory.path} is not empty. Use --force to write scaffold files anyway.',
    );
  }
  final packageName = _packageNameFrom(p.basename(directory.path));
  String? frameworkRoot;
  if (frameworkPath != null && frameworkPath.trim().isNotEmpty) {
    frameworkRoot = p.normalize(p.absolute(frameworkPath));
    for (final pkg in const [
      'jaspr_next',
      'jaspr_next_cli',
      'jaspr_next_test',
      'jaspr_next_env',
      'jaspr_next_orm',
      'jaspr_next_orm_codegen',
    ]) {
      if (!Directory(p.join(frameworkRoot, 'packages', pkg)).existsSync()) {
        throw CodegenException(
          'Invalid --framework-path "$frameworkPath": missing packages/$pkg.',
        );
      }
    }
  }
  String dependency(String package) {
    if (frameworkRoot == null) {
      return '  $package:\n'
          '    git:\n'
          '      url: $_defaultFrameworkGitUrl\n'
          '      ref: $_defaultFrameworkGitRef\n'
          '      path: packages/$package';
    }
    final path = p.posix.joinAll(
      p.split(p.join(frameworkRoot, 'packages', package)),
    );
    return '  $package:\n    path: $path';
  }

  // The scaffold keeps local path dependencies for development, but those paths
  // point outside the Docker build context. For image builds, override them
  // with the framework's git repository (same code, fetched inside the image).
  String? dockerOverrides;
  if (frameworkRoot != null) {
    final gitUrl = _gitOutput(frameworkRoot, ['remote', 'get-url', 'origin']);
    final branch = _gitOutput(frameworkRoot, [
      'rev-parse',
      '--abbrev-ref',
      'HEAD',
    ]);
    final gitRef = branch == null || branch == 'HEAD'
        ? _gitOutput(frameworkRoot, ['rev-parse', 'HEAD'])
        : branch;
    dockerOverrides = _dockerOverrides(
      _normalizeGitUrl(gitUrl ?? _defaultFrameworkGitUrl),
      gitRef ?? _defaultFrameworkGitRef,
    );
  }

  final templateDir = await _resolveTemplateDir(frameworkRoot);
  directory.createSync(recursive: true);
  _copyTemplate(
    templateDir,
    directory,
    packageName: packageName,
    dependency: dependency,
    dockerOverrides: dockerOverrides,
  );
  final scan = scanProject(directory.path);
  generateProject(scan);
  return CreateResult(
    directory: directory,
    packageName: packageName,
    pages: scan.pages.length,
    apis: scan.apis.length,
  );
}

Future<Directory> _resolveTemplateDir(String? frameworkRoot) async {
  if (frameworkRoot != null) {
    final dir = Directory(p.join(frameworkRoot, _templateDirName));
    if (!dir.existsSync()) {
      throw CodegenException('Template directory not found: ${dir.path}.');
    }
    return dir;
  }
  final starts = <Directory>[Directory.current];
  final packageUri = await Isolate.resolvePackageUri(
    Uri.parse('package:jaspr_next_cli/cli.dart'),
  );
  if (packageUri != null && packageUri.scheme == 'file') {
    starts.add(File.fromUri(packageUri).parent);
  }
  for (final start in starts) {
    var dir = p.normalize(p.absolute(start.path));
    for (var i = 0; i < 8; i++) {
      final candidate = Directory(p.join(dir, _templateDirName));
      if (candidate.existsSync() &&
          File(p.join(candidate.path, 'pubspec.yaml')).existsSync()) {
        return candidate;
      }
      final parent = p.dirname(dir);
      if (parent == dir) break;
      dir = parent;
    }
  }
  throw CodegenException(
    'Template directory $_templateDirName was not found. '
    'Run `jaspr_next create` from a jaspr_next checkout or pass --framework-path.',
  );
}

void _copyTemplate(
  Directory templateDir,
  Directory target, {
  required String packageName,
  required String Function(String package) dependency,
  required String? dockerOverrides,
}) {
  for (final entity in templateDir.listSync(
    recursive: true,
    followLinks: false,
  )) {
    if (entity is! File) continue;
    final rel = p.posix.joinAll(
      p.split(p.relative(entity.path, from: templateDir.path)),
    );
    final parts = p.split(rel);
    if (parts.any(_skipDirs.contains)) continue;
    if (rel == 'pubspec.lock' || rel == '.env' || rel.endsWith('.dill')) {
      continue;
    }
    if (parts.last.startsWith('main.client.dart.js')) continue;

    final destination = File(p.joinAll([target.path, ...parts]));
    destination.parent.createSync(recursive: true);
    if (_binaryExtensions.contains(p.extension(rel).toLowerCase())) {
      destination.writeAsBytesSync(entity.readAsBytesSync());
      continue;
    }

    var content = entity.readAsStringSync();
    content = content.replaceAll(_templatePackageName, packageName);
    if (rel == 'pubspec.yaml') {
      content = _rewritePubspec(content, packageName, dependency);
    } else if (rel == 'Dockerfile' && dockerOverrides != null) {
      content = content.replaceFirst(
        'COPY . .\n',
        '# Local --framework-path dependencies point outside the build context;\n'
            '# use the framework checkout fetched from git for the image build instead.\n'
            'COPY $_dockerOverridesFile pubspec_overrides.yaml\n\n'
            'COPY . .\n',
      );
    }
    destination.writeAsStringSync(content);
  }
  if (dockerOverrides != null) {
    File(
      p.join(target.path, _dockerOverridesFile),
    ).writeAsStringSync(dockerOverrides);
  }
}

String _rewritePubspec(
  String content,
  String packageName,
  String Function(String package) dependency,
) {
  var result = content.replaceFirst(
    'description: Example application built with jaspr_next.',
    'description: A jaspr_next application.',
  );
  for (final package in _scaffoldFrameworkPackages) {
    final pattern = RegExp('  ${RegExp.escape(package)}:\n    path: [^\n]+');
    if (!pattern.hasMatch(result)) {
      throw CodegenException(
        'Template pubspec.yaml is missing the path dependency for $package.',
      );
    }
    result = result.replaceFirst(pattern, dependency(package));
  }
  return result;
}

String _packageNameFrom(String directoryName) {
  var name = directoryName
      .toLowerCase()
      .replaceAll(RegExp(r'[^a-z0-9]+'), '_')
      .replaceAll(RegExp(r'^_+|_+$'), '');
  if (name.isEmpty) name = 'my_app';
  if (RegExp(r'^[0-9]').hasMatch(name)) name = 'app_$name';
  return name;
}

const _dockerOverridesFile = 'pubspec_overrides.docker.yaml';
const _defaultFrameworkGitUrl = 'https://github.com/yuen-quinn/jaspr_next.git';
const _defaultFrameworkGitRef = 'main';

const _scaffoldFrameworkPackages = [
  'jaspr_next',
  'jaspr_next_env',
  'jaspr_next_orm',
  'jaspr_next_cli',
  'jaspr_next_test',
  'jaspr_next_orm_codegen',
];

String? _gitOutput(String repo, List<String> args) {
  try {
    final result = Process.runSync('git', [
      '-C',
      repo,
      ...args,
    ], stdoutEncoding: utf8);
    if (result.exitCode != 0) return null;
    final value = (result.stdout as String).trim();
    return value.isEmpty ? null : value;
  } on ProcessException {
    return null;
  }
}

String _normalizeGitUrl(String url) {
  if (url.startsWith('git@')) {
    final rest = url.substring(4);
    final colon = rest.indexOf(':');
    if (colon > 0) {
      return 'https://${rest.substring(0, colon)}/${rest.substring(colon + 1)}';
    }
  }
  return url;
}

String _dockerOverrides(String gitUrl, String gitRef) {
  final b = StringBuffer()..writeln('dependency_overrides:');
  for (final package in _scaffoldFrameworkPackages) {
    b
      ..writeln('  $package:')
      ..writeln('    git:')
      ..writeln('      url: $gitUrl')
      ..writeln('      ref: $gitRef')
      ..writeln('      path: packages/$package');
  }
  return b.toString();
}
