import 'package:path/path.dart' as p;

class CodegenException implements Exception {
  final String message;

  CodegenException(this.message);

  @override
  String toString() => 'CodegenException: $message';
}

class ScannedSlot {
  final String name;
  final String? pageFile;
  final String? defaultFile;

  const ScannedSlot({required this.name, this.pageFile, this.defaultFile});
}

class ScannedPage {
  final String path;
  final String pageFile;

  /// Root to leaf.
  final List<String> layoutFiles;

  /// Root to leaf.
  final List<String> templateFiles;

  /// Root to leaf; the last entry is the nearest ancestor.
  final List<String> loadingFiles;

  /// Leaf to root.
  final List<String> errorFiles;
  final List<String> notFoundFiles;
  final String? loadingFile;

  /// Parallel route slots resolved for this page.
  final Map<String, ScannedSlot> slots;
  final bool intercepting;
  final String? interceptSource;

  const ScannedPage({
    required this.path,
    required this.pageFile,
    required this.layoutFiles,
    this.templateFiles = const [],
    this.loadingFiles = const [],
    required this.errorFiles,
    required this.notFoundFiles,
    this.loadingFile,
    this.slots = const {},
    this.intercepting = false,
    this.interceptSource,
  });
}

class ScannedApi {
  final String path;
  final String file;

  const ScannedApi({required this.path, required this.file});
}

class ScannedPagesRoute {
  final String path;
  final String file;
  final bool api;

  const ScannedPagesRoute({
    required this.path,
    required this.file,
    this.api = false,
  });
}

class ScannedMetadataRoute {
  final String kind;
  final String file;
  final String variable;

  const ScannedMetadataRoute({
    required this.kind,
    required this.file,
    required this.variable,
  });
}

class ScannedI18n {
  final String dir;

  /// Locale -> flattened dotted key -> message string.
  final Map<String, Map<String, String>> messages;

  /// Non-fatal catalog issues (e.g. keys missing in some locales).
  final List<String> warnings;

  const ScannedI18n({
    required this.dir,
    required this.messages,
    this.warnings = const [],
  });
}

class ScannedAction {
  final String file;
  final String variableName;

  const ScannedAction({required this.file, required this.variableName});
}

class ScanResult {
  final String root;
  final String appDir;
  final List<ScannedPage> pages;
  final List<ScannedApi> apis;
  final List<ScannedAction> actions;
  final List<String> rootLayouts;
  final List<String> rootTemplates;
  final String? globalError;
  final String? globalErrorBoundary;
  final String? globalNotFound;
  final String? middleware;
  final ScannedI18n? i18n;
  final List<ScannedMetadataRoute> metadataRoutes;
  final List<ScannedPagesRoute> pagesRoutes;
  final List<ScannedPagesRoute> pagesApis;
  final String? pagesApp;
  final String? pagesNotFound;
  final String? pagesError;
  final String? pagesDocument;

  const ScanResult({
    required this.root,
    required this.appDir,
    this.pages = const [],
    this.apis = const [],
    this.actions = const [],
    this.rootLayouts = const [],
    this.rootTemplates = const [],
    this.globalError,
    this.globalErrorBoundary,
    this.globalNotFound,
    this.middleware,
    this.i18n,
    this.metadataRoutes = const [],
    this.pagesRoutes = const [],
    this.pagesApis = const [],
    this.pagesApp,
    this.pagesNotFound,
    this.pagesError,
    this.pagesDocument,
  });

  String rel(String file) =>
      p.posix.joinAll(p.split(p.relative(file, from: root)));
}
