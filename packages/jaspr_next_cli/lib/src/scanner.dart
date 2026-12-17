import 'dart:convert';
import 'dart:io';

import 'package:analyzer/dart/analysis/utilities.dart';
import 'package:analyzer/dart/ast/ast.dart';
import 'package:path/path.dart' as p;

import 'model.dart';

const _pageUsage = 'final page = PageModule(...);';
const _layoutUsage = 'final layout = LayoutModule(...);';
const _errorUsage = 'final error = ErrorModule(...);';
const _notFoundUsage = 'final notFound = NotFoundModule(...);';
const _loadingUsage = 'final loading = LoadingModule(() => ...);';

/// Scans the configured route directory (default `lib/app`) and action files,
/// returning the route model.
ScanResult scanProject(String root, {String appDir = 'lib/app'}) {
  final resolvedRoot = p.normalize(p.absolute(root));
  final appDirectory = Directory(p.join(resolvedRoot, appDir));
  if (!appDirectory.existsSync()) {
    throw CodegenException('App directory not found: ${appDirectory.path}');
  }
  final parser = _FileParser(resolvedRoot);
  final dirs = <_DirInfo>[];
  _collectDirs(appDirectory, const [], const [], dirs);
  bool exists(String file) => File(file).existsSync();
  String found(String file, String name, String usage) {
    parser.requireVariable(file, name, usage);
    return file;
  }

  final pages = <ScannedPage>[];
  final apis = <ScannedApi>[];
  for (final dir in dirs) {
    final pageFile = p.join(dir.path, 'page.dart');
    final apiFile = p.join(dir.path, 'route.dart');
    final hasPage = exists(pageFile), hasApi = exists(apiFile);
    if (hasPage && hasApi) {
      throw CodegenException(
        'Directory ${parser.rel(dir.path)} contains both page.dart and route.dart. '
        'A route segment can only be a page or an API route.',
      );
    }
    final path = dir.urlSegments.isEmpty ? '/' : '/${dir.urlSegments.join('/')}';
    if (hasPage) {
      found(pageFile, 'page', _pageUsage);
      final layouts = [
        for (final chainDir in dir.chain)
          if (exists(p.join(chainDir, 'layout.dart')))
            found(p.join(chainDir, 'layout.dart'), 'layout', _layoutUsage),
      ];
      final errors = <String>[], notFounds = <String>[];
      String? loadingFile;
      for (final chainDir in dir.chain.reversed) {
        final errorFile = p.join(chainDir, 'error.dart');
        if (exists(errorFile)) errors.add(found(errorFile, 'error', _errorUsage));
        final nfFile = p.join(chainDir, 'not_found.dart');
        if (exists(nfFile)) notFounds.add(found(nfFile, 'notFound', _notFoundUsage));
        final loadingPath = p.join(chainDir, 'loading.dart');
        if (loadingFile == null && exists(loadingPath)) {
          loadingFile = found(loadingPath, 'loading', _loadingUsage);
        }
      }
      pages.add(
        ScannedPage(
          path: path,
          pageFile: pageFile,
          layoutFiles: layouts,
          errorFiles: errors,
          notFoundFiles: notFounds,
          loadingFile: loadingFile,
        ),
      );
    }
    if (hasApi) {
      found(apiFile, 'route', 'final route = ApiRouteModule(...);');
      apis.add(ScannedApi(path: path, file: apiFile));
    }
  }

  final appRoot = dirs.first.chain.first;
  final rootLayout = p.join(appRoot, 'layout.dart');
  String? rootSpecial(String file, String name, String usage) {
    final path = p.join(appRoot, file);
    return exists(path) ? found(path, name, usage) : null;
  }

  // Next.js keeps middleware at the project root (or `src/` root when using
  // `src/app`), alongside the app directory rather than inside it. Fall back to
  // the app directory itself for legacy single-root layouts (appDir = 'lib').
  final middlewareCandidates = [
    p.join(p.dirname(appRoot), 'middleware.dart'),
    p.join(appRoot, 'middleware.dart'),
  ];
  final middlewarePath = middlewareCandidates.firstWhere(exists, orElse: () => '');
  final middleware = middlewarePath.isEmpty
      ? null
      : found(
          middlewarePath,
          'middleware',
          'final middleware = MiddlewareModule(...);',
        );

  return ScanResult(
    root: resolvedRoot,
    appDir: appDirectory.path,
    pages: pages,
    apis: apis,
    actions: _scanActions(parser, resolvedRoot, appDirectory),
    i18n: _scanI18n(resolvedRoot),
    rootLayouts: [if (exists(rootLayout)) found(rootLayout, 'layout', _layoutUsage)],
    globalError: rootSpecial('error.dart', 'error', _errorUsage),
    globalNotFound: rootSpecial('not_found.dart', 'notFound', _notFoundUsage),
    middleware: middleware,
  );
}

ScannedI18n? _scanI18n(String root) {
  final dir = Directory(p.join(root, 'i18n'));
  if (!dir.existsSync()) return null;
  final files = dir
      .listSync()
      .whereType<File>()
      .where((file) => file.path.endsWith('.json'))
      .toList()
    ..sort((a, b) => p.basename(a.path).compareTo(p.basename(b.path)));
  if (files.isEmpty) return null;
  final messages = <String, Map<String, String>>{};
  for (final file in files) {
    final locale = p.basenameWithoutExtension(file.path);
    final Object? decoded;
    try {
      decoded = jsonDecode(file.readAsStringSync());
    } catch (error) {
      throw CodegenException(
        'Invalid JSON in i18n/${p.basename(file.path)}: $error',
      );
    }
    if (decoded is! Map) {
      throw CodegenException(
        'i18n/${p.basename(file.path)} must contain a JSON object.',
      );
    }
    messages[locale] = _flattenMessages(decoded, 'i18n/${p.basename(file.path)}');
  }
  final allKeys = <String>{
    for (final catalog in messages.values) ...catalog.keys,
  };
  final warnings = <String>[];
  for (final entry in messages.entries) {
    final missing = allKeys.difference(entry.value.keys.toSet()).toList()..sort();
    if (missing.isNotEmpty) {
      warnings.add(
        'i18n/${entry.key}.json is missing ${missing.length} key(s): ${missing.join(', ')}',
      );
    }
  }
  return ScannedI18n(
    dir: dir.path,
    messages: messages,
    warnings: warnings,
  );
}

Map<String, String> _flattenMessages(
  Map<Object?, Object?> source,
  String file,
) {
  final result = <String, String>{};
  void visit(Map<Object?, Object?> map, String prefix) {
    for (final entry in map.entries) {
      final key = '${entry.key}';
      final full = prefix.isEmpty ? key : '$prefix.$key';
      final value = entry.value;
      if (value is Map) {
        visit(value.cast<Object?, Object?>(), full);
      } else if (value is String || value is num || value is bool) {
        result[full] = '$value';
      } else if (value == null) {
        continue;
      } else {
        throw CodegenException('Unsupported translation value for "$full" in $file.');
      }
    }
  }

  visit(source, '');
  return result;
}

class _DirInfo {
  final String path;
  final List<String> chain, urlSegments;
  _DirInfo(this.path, this.chain, this.urlSegments);
}

void _collectDirs(Directory dir, List<String> chain, List<String> urlSegments, List<_DirInfo> out) {
  final currentChain = [...chain, dir.path];
  out.add(_DirInfo(dir.path, currentChain, urlSegments));
  final children = dir.listSync().whereType<Directory>().toList()
    ..sort((a, b) => p.basename(a.path).compareTo(p.basename(b.path)));
  for (final child in children) {
    final name = p.basename(child.path);
    if (name.startsWith('_') || name.startsWith('.')) continue;
    final routeGroup = name.startsWith('(') && name.endsWith(')');
    _collectDirs(child, currentChain, routeGroup ? urlSegments : [...urlSegments, name], out);
  }
}

bool _hasServerActionAnnotation(List<Annotation> metadata) => metadata.any((a) {
  final source = a.toSource();
  return source == '@serverAction' ||
      source.startsWith('@serverAction(') ||
      source == '@jaspr_next.serverAction';
});

List<ScannedAction> _scanActions(_FileParser parser, String root, Directory appDirectory) {
  final files = <String>{};
  void collect(Directory dir) {
    if (!dir.existsSync()) return;
    for (final entry in dir.listSync()..sort((a, b) => a.path.compareTo(b.path))) {
      final name = p.basename(entry.path);
      if (entry is Directory) {
        if (!name.startsWith('.') && !name.startsWith('_')) collect(entry);
      } else if (entry is File && name.endsWith('.dart')) {
        files.add(entry.path);
      }
    }
  }

  final libDirectory = Directory(p.join(root, 'lib'));
  final appPath = p.normalize(appDirectory.path);
  final libPath = p.normalize(libDirectory.path);
  if (p.equals(appPath, libPath) || p.isWithin(libPath, appPath)) {
    collect(libDirectory);
  } else {
    collect(appDirectory);
    collect(Directory(p.join(libPath, 'actions')));
  }
  final actions = <ScannedAction>[];
  for (final file in files) {
    for (final declaration in parser.unit(file).declarations) {
      if (declaration is FunctionDeclaration && _hasServerActionAnnotation(declaration.metadata)) {
        throw CodegenException(
          '@serverAction in ${parser.rel(file)} must annotate a top-level ServerAction variable '
          '(e.g. `@serverAction final createTodo = ServerAction(...)`), not a function.',
        );
      }
      if (declaration is TopLevelVariableDeclaration &&
          _hasServerActionAnnotation(declaration.metadata)) {
        for (final variable in declaration.variables.variables) {
          actions.add(ScannedAction(file: file, variableName: variable.name.lexeme));
        }
      }
    }
  }
  return actions;
}

class _FileParser {
  final String root;
  final Map<String, CompilationUnit> _units = {};
  _FileParser(this.root);

  String rel(String file) => p.posix.joinAll(p.split(p.relative(file, from: root)));

  CompilationUnit unit(String file) {
    final cached = _units[file];
    if (cached != null) return cached;
    final parsed = parseString(
      content: File(file).readAsStringSync(),
      path: file,
      throwIfDiagnostics: false,
    );
    if (parsed.errors.isNotEmpty) {
      throw CodegenException('Syntax error in ${rel(file)}: ${parsed.errors.first.message}');
    }
    return _units[file] = parsed.unit;
  }

  void requireVariable(String file, String name, String usage) {
    final found = unit(file).declarations.whereType<TopLevelVariableDeclaration>().any(
      (declaration) => declaration.variables.variables.any((v) => v.name.lexeme == name),
    );
    if (!found) {
      throw CodegenException(
        '${rel(file)} must declare a top-level variable named "$name", for example: $usage',
      );
    }
  }
}
