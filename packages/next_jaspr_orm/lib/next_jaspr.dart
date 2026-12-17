/// next_jaspr integration: request-scoped sessions for `ctx.db`.
library;

import 'dart:io';

import 'package:next_jaspr/server.dart'
    show
        Handler,
        HttpException,
        NextJasprConfig,
        RequestContext,
        RouteManifest,
        createNextJasprHandler,
        prerenderApp;
import 'package:shelf/shelf_io.dart' as shelf_io;

import 'src/runtime/errors.dart';
import 'src/runtime/orm.dart';
import 'src/runtime/session.dart';

export 'package:next_jaspr/server.dart'
    show cached, clearCache, configureCacheStore, resetCacheStore, revalidatePath, revalidateTag;

export 'src/runtime/config.dart';
export 'src/runtime/errors.dart';
export 'src/runtime/orm.dart';
export 'src/runtime/session.dart';

/// Request-scoped database access.
extension OrmRequestContext on RequestContext {
  OrmSession get db => OrmSession.current;
}

/// Maps ORM exceptions to safe HTTP responses (status + message).
HttpException? mapOrmErrorToHttp(Object error) {
  if (error is! OrmException) return null;
  return switch (error) {
    OrmUniqueViolation() => const HttpException(
      409,
      'A record with the same unique value already exists.',
    ),
    OrmForeignKeyViolation() => const HttpException(
      409,
      'The operation conflicts with a related record.',
    ),
    OrmOptimisticLockException() => const HttpException(
      409,
      'The record was modified by another request; retry the operation.',
    ),
    OrmNotNullViolation() => const HttpException(400, 'A required field is missing.'),
    OrmCheckViolation() => const HttpException(400, 'A field failed validation.'),
    OrmSerializationFailure() || OrmDeadlock() => const HttpException(
      503,
      'The transaction conflicted with another request; retry the operation.',
    ),
    OrmConnectionError() || OrmTimeout() => const HttpException(
      503,
      'The database is temporarily unavailable.',
    ),
    OrmReadOnlyError() => const HttpException(503, 'The database is read-only.'),
    OrmNotInitializedError() => const HttpException(
      500,
      'The database session is not available.',
    ),
  };
}

/// next_jaspr lifecycle helpers.
extension OrmNextJaspr on Orm {
  /// Returns a copy of [config] wired with ORM services and error mapping.
  NextJasprConfig configure(NextJasprConfig config) => NextJasprConfig(
    appDir: config.appDir,
    port: config.port,
    trailingSlash: config.trailingSlash,
    webDir: config.webDir,
    prerenderDir: config.prerenderDir,
    debug: config.debug,
    enableClientRuntime: config.enableClientRuntime,
    redirects: config.redirects,
    rewrites: config.rewrites,
    headers: config.headers,
    services: (ctx) => {...services(ctx), ...?config.services?.call(ctx)},
    riverpodOverrides: config.riverpodOverrides,
    errorMapper: (error) => config.errorMapper?.call(error) ?? mapOrmErrorToHttp(error),
  );

  /// Wraps a shelf handler so every request runs inside an [OrmSession] Zone.
  Handler wrap(Handler inner) {
    return (request) {
      final readOnly =
          Platform.environment['NEXT_JASPR_PRERENDER_OUT']?.isNotEmpty ?? false;
      final session = OrmSession.internal(this, readOnly: readOnly);
      return session.run(() => inner(request));
    };
  }

  /// Services for `NextJasprConfig.services`:
  ///
  /// ```dart
  /// services: (ctx) => orm.services(ctx),
  /// ```
  Map<Type, Object?> services(RequestContext ctx) => {
    Orm: this,
    OrmSession: ctx.db,
  };

  /// Starts the next_jaspr server with this ORM attached and closes both on
  /// SIGINT/SIGTERM.
  ///
  /// When `NEXT_JASPR_PRERENDER_OUT` is set (as during `njaspr build`), renders
  /// the configured prerender pages inside an ORM session, closes the pool and
  /// returns `null` instead of starting a server.
  Future<HttpServer?> serveWithOrm({
    required NextJasprConfig config,
    required RouteManifest manifest,
    int? port,
    String? webDir,
  }) async {
    await open();
    final configured = configure(config);
    final prerenderOut = Platform.environment['NEXT_JASPR_PRERENDER_OUT'];
    if (prerenderOut != null && prerenderOut.isNotEmpty) {
      try {
        await prerenderApp(
          config: configured,
          manifest: manifest,
          outputDir: prerenderOut,
          wrap: wrap,
        );
        return null;
      } finally {
        await close();
      }
    }
    final handler = wrap(
      createNextJasprHandler(
        config: configured,
        manifest: manifest,
        webDir: webDir,
      ),
    );
    final server = await shelf_io.serve(
      handler,
      InternetAddress.anyIPv4,
      port ?? config.port,
    );

    Future<void> shutdown() async {
      await server.close(force: true);
      await close();
    }

    ProcessSignal.sigint.watch().listen((_) async {
      await shutdown();
      exit(0);
    });
    ProcessSignal.sigterm.watch().listen((_) async {
      await shutdown();
      exit(0);
    });
    return server;
  }
}
