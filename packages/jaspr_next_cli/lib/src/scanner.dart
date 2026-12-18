import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:analyzer/dart/analysis/utilities.dart';
import 'package:analyzer/dart/ast/ast.dart';
import 'package:path/path.dart' as p;

import 'model.dart';

const _pageUsage = 'final page = PageModule(...);';
const _layoutUsage = 'final layout = LayoutModule(...);';
const _errorUsage = 'final error = ErrorModule(...);';
const _notFoundUsage = 'final notFound = NotFoundModule(...);';
const _loadingUsage = 'final loading = LoadingModule(() => ...);';
const _templateUsage = 'final template = TemplateModule((ctx, child) => ...);';
const _globalErrorUsage =
    'final globalError = GlobalErrorModule((ctx) => ...);';
const _defaultUsage = 'final defaultPage = DefaultModule((ctx) => ...);';
const _sitemapUsage = 'final sitemap = SitemapModule(() => [...]);';
const _robotsUsage = 'final robots = RobotsModule(() => RobotsConfig(...));';
const _manifestUsage = 'final manifest = WebManifestModule(() => {...});';
const _pagesUsage = 'final page = PagesPage(build: (ctx, props) => ...);';
const _pagesAppUsage = 'final app = PagesApp((ctx, page) => ...);';
const _pagesNotFoundUsage = 'final notFoundPage = PagesPage(build: ...);';
const _pagesErrorUsage = 'final errorPage = PagesPage(build: ...);';
const _pagesDocumentUsage = 'final document = PagesDocument(...);';

/// Scans the configured route directory (default `lib/app`) and action files,
/// returning the route model.
ScanResult scanProject(String root, {String appDir = 'lib/app'}) {
  final resolvedRoot = p.normalize(p.absolute(root));
  final appDirectory = Directory(p.join(resolvedRoot, appDir));
  final hasAppDir = appDirectory.existsSync();
  final hasPagesDir =
      Directory(p.join(resolvedRoot, 'pages')).existsSync() ||
      Directory(p.join(resolvedRoot, 'lib', 'pages')).existsSync();
  if (!hasAppDir && !hasPagesDir) {
    throw CodegenException('App directory not found: ${appDirectory.path}');
  }
  final parser = _FileParser(resolvedRoot);
  final dirs = <_DirInfo>[];
  final slotInfos = <_SlotInfo>[];
  final urlSegmentsByDir = <String, List<String>>{};
  if (hasAppDir) {
    _collectDirs(
      appDirectory,
      const [],
      const [],
      dirs,
      slotInfos,
      urlSegmentsByDir,
    );
  }
  bool exists(String file) => File(file).existsSync();
  String found(String file, String name, String usage) {
    parser.requireVariable(file, name, usage);
    return file;
  }

  for (final slot in slotInfos) {
    for (final page in slot.pages) {
      found(page.pageFile, 'page', _pageUsage);
    }
    if (slot.defaultFile case final file?) {
      found(file, 'defaultPage', _defaultUsage);
    }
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
    final path = dir.urlSegments.isEmpty
        ? '/'
        : '/${dir.urlSegments.join('/')}';
    if (hasPage) {
      found(pageFile, 'page', _pageUsage);
      final layouts = [
        for (final chainDir in dir.chain)
          if (exists(p.join(chainDir, 'layout.dart')))
            found(p.join(chainDir, 'layout.dart'), 'layout', _layoutUsage),
      ];
      final templates = [
        for (final chainDir in dir.chain)
          if (exists(p.join(chainDir, 'template.dart')))
            found(
              p.join(chainDir, 'template.dart'),
              'template',
              _templateUsage,
            ),
      ];
      final errors = <String>[], notFounds = <String>[];
      final loadingFiles = <String>[];
      for (final chainDir in dir.chain) {
        final loadingPath = p.join(chainDir, 'loading.dart');
        if (exists(loadingPath)) {
          loadingFiles.add(found(loadingPath, 'loading', _loadingUsage));
        }
      }
      for (final chainDir in dir.chain.reversed) {
        final errorFile = p.join(chainDir, 'error.dart');
        if (exists(errorFile)) {
          errors.add(found(errorFile, 'error', _errorUsage));
        }
        final nfFile = p.join(chainDir, 'not_found.dart');
        if (exists(nfFile)) {
          notFounds.add(found(nfFile, 'notFound', _notFoundUsage));
        }
      }
      final loadingFile = loadingFiles.isEmpty ? null : loadingFiles.last;
      final slots = _resolveSlots(dir, urlSegmentsByDir, slotInfos);
      pages.add(
        ScannedPage(
          path: path,
          pageFile: pageFile,
          layoutFiles: layouts,
          templateFiles: templates,
          loadingFiles: loadingFiles,
          errorFiles: errors,
          notFoundFiles: notFounds,
          loadingFile: loadingFile,
          slots: slots,
          intercepting: dir.intercepting,
          interceptSource: dir.interceptSource,
        ),
      );
    }
    if (hasApi) {
      found(apiFile, 'route', 'final route = ApiRouteModule(...);');
      apis.add(ScannedApi(path: path, file: apiFile));
    }
  }

  final String? appRoot = dirs.isEmpty ? null : dirs.first.chain.first;
  final rootLayout = appRoot == null ? null : p.join(appRoot, 'layout.dart');
  final rootTemplate = appRoot == null
      ? null
      : p.join(appRoot, 'template.dart');
  String? rootSpecial(String file, String name, String usage) {
    if (appRoot == null) return null;
    final path = p.join(appRoot, file);
    return exists(path) ? found(path, name, usage) : null;
  }

  // Next.js keeps middleware at the project root (or `src/` root when using
  // `src/app`), alongside the app directory rather than inside it. Fall back to
  // the app directory itself for legacy single-root layouts (appDir = 'lib').
  final middlewareCandidates = appRoot == null
      ? const <String>[]
      : [
          p.join(p.dirname(appRoot), 'middleware.dart'),
          p.join(appRoot, 'middleware.dart'),
        ];
  final middlewarePath = middlewareCandidates.firstWhere(
    exists,
    orElse: () => '',
  );
  final middleware = middlewarePath.isEmpty
      ? null
      : found(
          middlewarePath,
          'middleware',
          'final middleware = MiddlewareModule(...);',
        );

  final metadataRoutes = <ScannedMetadataRoute>[];
  void metadataRoute(String file, String kind, String variable, String usage) {
    if (appRoot == null) return;
    final path = p.join(appRoot, file);
    if (!exists(path)) return;
    found(path, variable, usage);
    metadataRoutes.add(
      ScannedMetadataRoute(kind: kind, file: path, variable: variable),
    );
  }

  metadataRoute('sitemap.dart', 'sitemap', 'sitemap', _sitemapUsage);
  metadataRoute('robots.dart', 'robots', 'robots', _robotsUsage);
  metadataRoute('manifest.dart', 'manifest', 'manifest', _manifestUsage);

  final pagesRouter = _scanPagesRouter(resolvedRoot, parser, found);

  return ScanResult(
    root: resolvedRoot,
    appDir: appDirectory.path,
    pages: pages,
    apis: apis,
    actions: _scanActions(parser, resolvedRoot, appDirectory),
    i18n: _scanI18n(resolvedRoot),
    rootLayouts: [
      if (rootLayout != null && exists(rootLayout))
        found(rootLayout, 'layout', _layoutUsage),
    ],
    rootTemplates: [
      if (rootTemplate != null && exists(rootTemplate))
        found(rootTemplate, 'template', _templateUsage),
    ],
    globalError: rootSpecial('error.dart', 'error', _errorUsage),
    globalErrorBoundary: rootSpecial(
      'global_error.dart',
      'globalError',
      _globalErrorUsage,
    ),
    globalNotFound: rootSpecial('not_found.dart', 'notFound', _notFoundUsage),
    middleware: middleware,
    metadataRoutes: metadataRoutes,
    pagesRoutes: pagesRouter.routes,
    pagesApis: pagesRouter.apis,
    pagesApp: pagesRouter.app,
    pagesNotFound: pagesRouter.notFound,
    pagesError: pagesRouter.error,
    pagesDocument: pagesRouter.document,
  );
}

ScannedI18n? _scanI18n(String root) {
  final dir = Directory(p.join(root, 'i18n'));
  if (!dir.existsSync()) return null;
  final files =
      dir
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
    messages[locale] = _flattenMessages(
      decoded,
      'i18n/${p.basename(file.path)}',
    );
  }
  final allKeys = <String>{
    for (final catalog in messages.values) ...catalog.keys,
  };
  final warnings = <String>[];
  for (final entry in messages.entries) {
    final missing = allKeys.difference(entry.value.keys.toSet()).toList()
      ..sort();
    if (missing.isNotEmpty) {
      warnings.add(
        'i18n/${entry.key}.json is missing ${missing.length} key(s): ${missing.join(', ')}',
      );
    }
  }
  return ScannedI18n(dir: dir.path, messages: messages, warnings: warnings);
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
        throw CodegenException(
          'Unsupported translation value for "$full" in $file.',
        );
      }
    }
  }

  visit(source, '');
  return result;
}

class _DirInfo {
  final String path;
  final List<String> chain, urlSegments;
  final bool intercepting;
  final String? interceptSource;
  _DirInfo(
    this.path,
    this.chain,
    this.urlSegments,
    this.intercepting,
    this.interceptSource,
  );
}

class _SlotPage {
  final String path;
  final String pageFile;
  const _SlotPage(this.path, this.pageFile);
}

class _SlotInfo {
  final String name;
  final String ownerDir;
  final List<String> ownerUrlSegments;
  final List<_SlotPage> pages;
  final String? defaultFile;
  const _SlotInfo({
    required this.name,
    required this.ownerDir,
    required this.ownerUrlSegments,
    required this.pages,
    this.defaultFile,
  });
}

String? _interceptPrefix(String name) {
  for (final prefix in const ['(..)(..)', '(...)', '(..)', '(.)']) {
    if (name.startsWith(prefix)) return prefix;
  }
  return null;
}

void _collectDirs(
  Directory dir,
  List<String> chain,
  List<String> urlSegments,
  List<_DirInfo> out,
  List<_SlotInfo> slots,
  Map<String, List<String>> urlSegmentsByDir, {
  bool intercepting = false,
  String? interceptSource,
}) {
  final currentChain = [...chain, dir.path];
  out.add(
    _DirInfo(
      dir.path,
      currentChain,
      urlSegments,
      intercepting,
      interceptSource,
    ),
  );
  urlSegmentsByDir[dir.path] = urlSegments;
  final children = dir.listSync().whereType<Directory>().toList()
    ..sort((a, b) => p.basename(a.path).compareTo(p.basename(b.path)));
  for (final child in children) {
    final name = p.basename(child.path);
    if (name.startsWith('_') || name.startsWith('.')) continue;
    if (name.startsWith('@')) {
      slots.add(_scanSlot(child, name.substring(1), dir.path, urlSegments));
      continue;
    }
    final prefix = _interceptPrefix(name);
    if (prefix != null) {
      final rest = name.substring(prefix.length);
      final base = switch (prefix) {
        '(.)' => urlSegments,
        '(..)' => urlSegments.sublist(0, math.max(0, urlSegments.length - 1)),
        '(..)(..)' => urlSegments.sublist(
          0,
          math.max(0, urlSegments.length - 2),
        ),
        _ => const <String>[],
      };
      _collectDirs(
        child,
        currentChain,
        [...base, if (rest.isNotEmpty) rest],
        out,
        slots,
        urlSegmentsByDir,
        intercepting: true,
        interceptSource: urlSegments.isEmpty
            ? '/'
            : '/${urlSegments.join('/')}',
      );
      continue;
    }
    final routeGroup = name.startsWith('(') && name.endsWith(')');
    _collectDirs(
      child,
      currentChain,
      routeGroup ? urlSegments : [...urlSegments, name],
      out,
      slots,
      urlSegmentsByDir,
      intercepting: intercepting,
      interceptSource: interceptSource,
    );
  }
}

_SlotInfo _scanSlot(
  Directory slotDir,
  String name,
  String ownerDir,
  List<String> ownerUrlSegments,
) {
  final pages = <_SlotPage>[];
  final defaultFile = p.join(slotDir.path, 'default.dart');
  void collect(Directory dir, List<String> segments) {
    final pageFile = p.join(dir.path, 'page.dart');
    if (File(pageFile).existsSync()) {
      pages.add(_SlotPage('/${segments.join('/')}', pageFile));
    }
    final children = dir.listSync().whereType<Directory>().toList()
      ..sort((a, b) => p.basename(a.path).compareTo(p.basename(b.path)));
    for (final child in children) {
      final childName = p.basename(child.path);
      if (childName.startsWith('_') ||
          childName.startsWith('.') ||
          childName.startsWith('@')) {
        continue;
      }
      final routeGroup = childName.startsWith('(') && childName.endsWith(')');
      collect(child, routeGroup ? segments : [...segments, childName]);
    }
  }

  collect(slotDir, const []);
  return _SlotInfo(
    name: name,
    ownerDir: ownerDir,
    ownerUrlSegments: ownerUrlSegments,
    pages: pages,
    defaultFile: File(defaultFile).existsSync() ? defaultFile : null,
  );
}

Map<String, ScannedSlot> _resolveSlots(
  _DirInfo dir,
  Map<String, List<String>> urlSegmentsByDir,
  List<_SlotInfo> slotInfos,
) {
  final resolved = <String, ScannedSlot>{};
  for (final chainDir in dir.chain) {
    final ownerSegments = urlSegmentsByDir[chainDir] ?? const <String>[];
    final isPrefix =
        ownerSegments.length <= dir.urlSegments.length &&
        [
          for (var i = 0; i < ownerSegments.length; i++)
            ownerSegments[i] == dir.urlSegments[i],
        ].every((same) => same);
    final relativeSegments = isPrefix
        ? dir.urlSegments.sublist(ownerSegments.length)
        : dir.urlSegments;
    for (final slot in slotInfos.where((s) => s.ownerDir == chainDir)) {
      _SlotPage? matched;
      for (final page in slot.pages) {
        if (_matchesSlotPath(page.path, relativeSegments)) {
          matched = page;
          break;
        }
      }
      if (matched != null) {
        resolved[slot.name] = ScannedSlot(
          name: slot.name,
          pageFile: matched.pageFile,
          defaultFile: slot.defaultFile,
        );
      } else if (slot.defaultFile != null) {
        resolved[slot.name] = ScannedSlot(
          name: slot.name,
          defaultFile: slot.defaultFile,
        );
      }
    }
  }
  return resolved;
}

bool _matchesSlotPath(String pattern, List<String> segments) {
  final parts = pattern.split('/').where((s) => s.isNotEmpty).toList();
  var index = 0;
  for (var i = 0; i < parts.length; i++) {
    final part = parts[i];
    final optionalCatchAll = part.startsWith('[[') && part.endsWith(']]');
    if (optionalCatchAll || (part.startsWith('[') && part.endsWith(']'))) {
      final inner = optionalCatchAll
          ? part.substring(2, part.length - 2)
          : part.substring(1, part.length - 1);
      if (inner.startsWith('...')) {
        if (!optionalCatchAll && segments.length - index < 1) return false;
        return true;
      }
      if (index >= segments.length) return false;
      index++;
    } else {
      if (index >= segments.length || segments[index] != part) return false;
      index++;
    }
  }
  return index == segments.length;
}

bool _hasServerActionAnnotation(List<Annotation> metadata) => metadata.any((a) {
  final source = a.toSource();
  return source == '@serverAction' ||
      source.startsWith('@serverAction(') ||
      source == '@jaspr_next.serverAction';
});

List<ScannedAction> _scanActions(
  _FileParser parser,
  String root,
  Directory appDirectory,
) {
  final files = <String>{};
  void collect(Directory dir) {
    if (!dir.existsSync()) return;
    for (final entry
        in dir.listSync()..sort((a, b) => a.path.compareTo(b.path))) {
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
      if (declaration is FunctionDeclaration &&
          _hasServerActionAnnotation(declaration.metadata)) {
        throw CodegenException(
          '@serverAction in ${parser.rel(file)} must annotate a top-level ServerAction variable '
          '(e.g. `@serverAction final createTodo = ServerAction(...)`), not a function.',
        );
      }
      if (declaration is TopLevelVariableDeclaration &&
          _hasServerActionAnnotation(declaration.metadata)) {
        for (final variable in declaration.variables.variables) {
          actions.add(
            ScannedAction(file: file, variableName: variable.name.lexeme),
          );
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

  String rel(String file) =>
      p.posix.joinAll(p.split(p.relative(file, from: root)));

  CompilationUnit unit(String file) {
    final cached = _units[file];
    if (cached != null) return cached;
    final parsed = parseString(
      content: File(file).readAsStringSync(),
      path: file,
      throwIfDiagnostics: false,
    );
    if (parsed.errors.isNotEmpty) {
      throw CodegenException(
        'Syntax error in ${rel(file)}: ${parsed.errors.first.message}',
      );
    }
    return _units[file] = parsed.unit;
  }

  void requireVariable(String file, String name, String usage) {
    final found = unit(file).declarations
        .whereType<TopLevelVariableDeclaration>()
        .any(
          (declaration) =>
              declaration.variables.variables.any((v) => v.name.lexeme == name),
        );
    if (!found) {
      throw CodegenException(
        '${rel(file)} must declare a top-level variable named "$name", for example: $usage',
      );
    }
  }
}

class _PagesRouterScan {
  final List<ScannedPagesRoute> routes;
  final List<ScannedPagesRoute> apis;
  final String? app;
  final String? notFound;
  final String? error;
  final String? document;

  const _PagesRouterScan({
    this.routes = const [],
    this.apis = const [],
    this.app,
    this.notFound,
    this.error,
    this.document,
  });
}

_PagesRouterScan _scanPagesRouter(
  String root,
  _FileParser parser,
  String Function(String file, String name, String usage) found,
) {
  var dir = Directory(p.join(root, 'pages'));
  if (!dir.existsSync()) dir = Directory(p.join(root, 'lib', 'pages'));
  if (!dir.existsSync()) return const _PagesRouterScan();

  String? app, notFound, error, document;
  final routes = <ScannedPagesRoute>[];
  final apis = <ScannedPagesRoute>[];

  String routePath(String file, String base) {
    var relative = p.relative(file, from: base);
    relative = p.withoutExtension(relative);
    final parts = p.split(relative);
    if (parts.isNotEmpty && parts.last == 'index') parts.removeLast();
    final segments = [
      for (final part in parts)
        if (!part.startsWith('(') || !part.endsWith(')')) part,
    ];
    return segments.isEmpty ? '/' : '/${segments.join('/')}';
  }

  void collect(Directory current, {required bool inApi}) {
    final entries = current.listSync()
      ..sort((a, b) => a.path.compareTo(b.path));
    for (final entity in entries) {
      final name = p.basename(entity.path);
      if (entity is Directory) {
        if (name.startsWith('.') || name.startsWith('_')) continue;
        collect(entity, inApi: inApi || name == 'api');
      } else if (entity is File && name.endsWith('.dart')) {
        if (inApi) {
          found(entity.path, 'route', 'final route = ApiRouteModule(...);');
          apis.add(
            ScannedPagesRoute(
              path: routePath(entity.path, dir.path),
              file: entity.path,
              api: true,
            ),
          );
        } else if (name == '_app.dart') {
          app = found(entity.path, 'app', _pagesAppUsage);
        } else if (name == '404.dart') {
          notFound = found(entity.path, 'notFoundPage', _pagesNotFoundUsage);
        } else if (name == '500.dart' || name == 'error.dart') {
          error = found(entity.path, 'errorPage', _pagesErrorUsage);
        } else if (name == '_document.dart') {
          document = found(entity.path, 'document', _pagesDocumentUsage);
        } else if (!name.startsWith('_')) {
          found(entity.path, 'page', _pagesUsage);
          routes.add(
            ScannedPagesRoute(
              path: routePath(entity.path, dir.path),
              file: entity.path,
            ),
          );
        }
      }
    }
  }

  collect(dir, inApi: false);
  return _PagesRouterScan(
    routes: routes,
    apis: apis,
    app: app,
    notFound: notFound,
    error: error,
    document: document,
  );
}
