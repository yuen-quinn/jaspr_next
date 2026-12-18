/// Next.js-style `.env` file loading and environment variable access.
///
/// Loads `.env` files with the same precedence as Next.js:
///
/// 1. `.env.<mode>.local`
/// 2. `.env.local` (except in `test` mode)
/// 3. `.env.<mode>`
/// 4. `.env`
///
/// Existing process environment variables always win over values from files,
/// and earlier files win over later ones.
library;

export 'src/dotenv.dart' show expandEnvVariables, parseDotenv;
export 'src/env.dart'
    show Env, EnvException, EnvNotFoundException, env, envOrNull;
export 'src/loader.dart' show loadEnvConfig, loadEnvFile;
