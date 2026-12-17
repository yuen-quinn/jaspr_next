import 'package:path/path.dart' as p;

class CodegenException implements Exception {
  final String message;

  CodegenException(this.message);

  @override
  String toString() => 'CodegenException: $message';
}

class ScannedPage {
  final String path;
  final String pageFile;

  /// Root to leaf.
  final List<String> layoutFiles;

  /// Leaf to root.
  final List<String> errorFiles;
  final List<String> notFoundFiles;
  final String? loadingFile;

  const ScannedPage({
    required this.path,
    required this.pageFile,
    required this.layoutFiles,
    required this.errorFiles,
    required this.notFoundFiles,
    this.loadingFile,
  });
}

class ScannedApi {
  final String path;
  final String file;

  const ScannedApi({required this.path, required this.file});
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
  final String? globalError;
  final String? globalNotFound;
  final String? middleware;
  final ScannedI18n? i18n;

  const ScanResult({
    required this.root,
    required this.appDir,
    this.pages = const [],
    this.apis = const [],
    this.actions = const [],
    this.rootLayouts = const [],
    this.globalError,
    this.globalNotFound,
    this.middleware,
    this.i18n,
  });

  String rel(String file) => p.posix.joinAll(p.split(p.relative(file, from: root)));
}
