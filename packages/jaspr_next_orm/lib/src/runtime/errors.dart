/// ORM exceptions.
sealed class OrmException implements Exception {
  const OrmException(this.message, {this.cause, this.code});
  final String message;
  final Object? cause;
  final String? code;

  @override
  String toString() => '$runtimeType: $message';
}

final class OrmUniqueViolation extends OrmException {
  const OrmUniqueViolation(super.message, {super.cause, super.code});
}

final class OrmForeignKeyViolation extends OrmException {
  const OrmForeignKeyViolation(super.message, {super.cause, super.code});
}

final class OrmNotNullViolation extends OrmException {
  const OrmNotNullViolation(super.message, {super.cause, super.code});
}

final class OrmCheckViolation extends OrmException {
  const OrmCheckViolation(super.message, {super.cause, super.code});
}

final class OrmSerializationFailure extends OrmException {
  const OrmSerializationFailure(super.message, {super.cause, super.code});
}

final class OrmDeadlock extends OrmException {
  const OrmDeadlock(super.message, {super.cause, super.code});
}

final class OrmConnectionError extends OrmException {
  const OrmConnectionError(super.message, {super.cause, super.code});
}

final class OrmTimeout extends OrmException {
  const OrmTimeout(super.message, {super.cause, super.code});
}

final class OrmOptimisticLockException extends OrmException {
  const OrmOptimisticLockException(super.message, {super.cause, super.code});
}

/// Thrown when no request/transaction session is active.
final class OrmNotInitializedError extends OrmException {
  const OrmNotInitializedError()
    : super(
        'No active OrmSession. Wrap the request with orm.wrap(...) or call '
        'orm.run(() async { ... }).',
      );
}

/// Thrown when a write is attempted in read-only mode.
final class OrmReadOnlyError extends OrmException {
  const OrmReadOnlyError()
    : super('This OrmSession is read-only; writes are not allowed.');
}

/// Thrown when a required PostgreSQL extension cannot be enabled.
final class OrmExtensionUnavailable extends OrmException {
  const OrmExtensionUnavailable(super.message, {super.cause, super.code});
}

/// Thrown when the configured database cannot represent a requested feature.
final class OrmUnsupportedFeature extends OrmException {
  const OrmUnsupportedFeature(super.message, {super.cause, super.code});
}
