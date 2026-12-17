import 'dart:io';

import 'dotenv.dart';
import 'env.dart';

/// Loads `.env` files from [dir] following Next.js precedence.
///
/// Files are read in this order (higher precedence first):
///
/// 1. `.env.<mode>.local`
/// 2. `.env.local` (skipped when [mode] is `test`)
/// 3. `.env.<mode>`
/// 4. `.env`
///
/// Existing [processEnv] entries win over all files, and values from earlier
/// files win over later files. When [mode] is omitted it defaults to
/// [nodeEnv], which in turn defaults to `NODE_ENV`, or `development` /
/// `production` based on [dev].
///
/// When [install] is true the result becomes [Env.current], so top-level
/// [env] calls resolve values from these files.
Env loadEnvConfig(
  String dir, {
  String? mode,
  String? nodeEnv,
  bool? dev,
  bool install = true,
  Map<String, String>? processEnv,
  void Function(String message)? log,
}) {
  final process = processEnv ?? Platform.environment;
  final isDev = dev ?? process['NODE_ENV'] != 'production';
  final resolvedNodeEnv =
      nodeEnv ?? process['NODE_ENV'] ?? (isDev ? 'development' : 'production');
  final resolvedMode = mode ?? resolvedNodeEnv;

  final candidates = <String>[
    '.env.$resolvedMode.local',
    if (resolvedMode != 'test') '.env.local',
    '.env.$resolvedMode',
    '.env',
  ];

  final rawFileValues = <String, String>{};
  final files = <String>[];
  final seen = <String>{};
  for (final name in candidates) {
    if (!seen.add(name)) continue;
    final file = File(_join(dir, name));
    if (!file.existsSync()) continue;
    final parsed = parseDotenv(
      file.readAsStringSync(),
      expand: false,
    );
    for (final entry in parsed.entries) {
      if (process.containsKey(entry.key) ||
          rawFileValues.containsKey(entry.key)) {
        continue;
      }
      rawFileValues[entry.key] = entry.value;
    }
    files.add(name);
    log?.call('Loaded env from $name');
  }

  final fileValues = _expandFileValues(rawFileValues, process);

  final values = <String, String>{
    ...fileValues,
    ...process,
    if (!process.containsKey('NODE_ENV')) 'NODE_ENV': resolvedNodeEnv,
  };
  final result = Env(values, files: files, fileValues: fileValues);
  if (install) Env.current = result;
  return result;
}

/// Loads a single `.env` file at [path].
///
/// [processEnv] entries win over values in the file. When [install] is true
/// the result becomes [Env.current].
Env loadEnvFile(
  String path, {
  bool install = true,
  bool expand = true,
  Map<String, String>? processEnv,
  void Function(String message)? log,
}) {
  final process = processEnv ?? Platform.environment;
  final file = File(path);
  final parsed = parseDotenv(
    file.readAsStringSync(),
    environment: process,
    expand: expand,
  );
  final fileValues = <String, String>{
    for (final entry in parsed.entries)
      if (!process.containsKey(entry.key)) entry.key: entry.value,
  };
  final name = path.split(RegExp(r'[/\\]')).last;
  log?.call('Loaded env from $name');
  final result = Env(
    {...fileValues, ...process},
    files: [name],
    fileValues: fileValues,
  );
  if (install) Env.current = result;
  return result;
}

Map<String, String> _expandFileValues(
  Map<String, String> raw,
  Map<String, String> process,
) {
  final resolved = <String, String>{};
  final resolving = <String>{};

  String resolve(String name) {
    final cached = resolved[name];
    if (cached != null) return cached;
    resolving.add(name);
    final value = expandDotenvWithLookup(raw[name]!, (key) {
      if (process.containsKey(key)) return process[key];
      if (!raw.containsKey(key) || resolving.contains(key)) return null;
      return resolve(key);
    });
    resolving.remove(name);
    resolved[name] = value;
    return value;
  }

  for (final key in raw.keys) {
    resolve(key);
  }
  return resolved;
}

String _join(String dir, String name) {
  if (dir.endsWith('/') || dir.endsWith(r'\')) return '$dir$name';
  return '$dir${Platform.pathSeparator}$name';
}
