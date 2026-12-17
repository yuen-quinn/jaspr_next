# jaspr_next_env

Next.js-style `.env` file loader and environment helpers for `jaspr_next`.
Zero runtime dependencies (only `dart:io`).

## Loading `.env` files

```dart
import 'package:jaspr_next_env/jaspr_next_env.dart';

final loaded = loadEnvConfig(Directory.current.path, dev: true);
print(loaded['DATABASE_URL']);
```

`loadEnvConfig(dir, {mode, nodeEnv, dev, install, processEnv, log})` reads files
in Next.js precedence order (highest first):

1. `.env.<mode>.local`
2. `.env.local` (skipped in `test` mode)
3. `.env.<mode>`
4. `.env`

- Existing process environment variables always win over file values.
- Earlier files win over later ones; keys from lower-priority files don't
  overwrite keys already loaded.
- `mode` defaults to `nodeEnv`, which defaults to `NODE_ENV` or
  `development` / `production` based on `dev`.
- Variable references (`$KEY`, `${KEY}`, `${KEY:-default}`, `${KEY-default}`,
  `${KEY:+alt}`, `${KEY+alt}`) are expanded across all loaded files and the
  process environment.
- `install: true` (default) sets the result as `Env.current`, so `env()` can
  read it. `log` receives one `Loaded env from <file>` message per file.

The CLI (`jaspr_next dev`, `build`, `start`, `db`) loads `.env` files from the
project root and forwards the resolved values to child processes.

## `env()` helper

```dart
import 'package:jaspr_next/server.dart'; // re-exports jaspr_next_env

final orm = Orm(
  OrmConfig(
    database: PostgresDatabase(env('DATABASE_URL')),
  ),
);
```

- `env(key, {defaultValue})` returns the value or throws
  `EnvNotFoundException` when missing and no default is given.
- `envOrNull(key, {defaultValue})` returns `null` when missing.
- On first access, `Env.current` lazily loads `.env` files from
  `Directory.current` (set `Env.autoLoad = false` to disable; `Env.reset()`
  clears the cached environment).
- `env.values` is the merged map; `env.fileValues` contains only values loaded
  from files; `env.publicValues` filters `NEXT_PUBLIC_*` keys for client use.
- `Env.get(key, defaultValue: ...)` / `env.require(key)` are the instance
  equivalents.

## Parsing manually

```dart
final values = parseDotenv('''
# comment
export DATABASE_URL=postgresql://localhost/app
PORT=${PORT:-8080}
''', environment: Platform.environment);

final expanded = expandEnvVariables(r'$HOME/app', environment: Platform.environment);
```

`parseDotenv` supports comments, an optional `export ` prefix, single-quoted
values (literal), double-quoted values (escapes and multiline) and unquoted
values with ` #` inline comments. Pass `expand: false` to keep raw values.

`loadEnvFile(path, {install, expand, processEnv, log})` loads a single explicit
file with the same precedence rules against the process environment.
