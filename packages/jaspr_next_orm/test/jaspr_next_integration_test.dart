import 'package:jaspr_next/server.dart';
import 'package:jaspr_next_orm/jaspr_next.dart';
import 'package:test/test.dart';

void main() {
  test('wrap installs a request-scoped OrmSession', () async {
    final orm = Orm(
      OrmConfig(
        database: const PostgresDatabase('postgresql://localhost/unused'),
        tables: const [],
      ),
    );

    final handler = orm.wrap((request) async {
      final session = OrmSession.current;
      expect(session.orm, same(orm));
      return Response.ok('ok');
    });

    final response = await handler(
      Request('GET', Uri.parse('http://localhost/')),
    );
    expect(response.statusCode, 200);
    expect(await response.readAsString(), 'ok');
  });

  test('mapOrmErrorToHttp maps ORM exceptions to safe statuses', () {
    const cases = <OrmException, int>{
      OrmUniqueViolation('dup'): 409,
      OrmForeignKeyViolation('fk'): 409,
      OrmOptimisticLockException('version'): 409,
      OrmNotNullViolation('null'): 400,
      OrmCheckViolation('check'): 400,
      OrmSerializationFailure('serial'): 503,
      OrmDeadlock('deadlock'): 503,
      OrmConnectionError('conn'): 503,
      OrmTimeout('timeout'): 503,
      OrmUnsupportedFeature('unsupported'): 500,
      OrmReadOnlyError(): 503,
      OrmNotInitializedError(): 500,
    };
    for (final entry in cases.entries) {
      final mapped = mapOrmErrorToHttp(entry.key);
      expect(mapped, isNotNull, reason: entry.key.runtimeType.toString());
      expect(
        mapped!.status,
        entry.value,
        reason: entry.key.runtimeType.toString(),
      );
      expect(mapped.message, isNotEmpty);
    }
    expect(mapOrmErrorToHttp(StateError('nope')), isNull);
  });

  test('configure merges ORM services and chains the error mapper', () async {
    final orm = Orm(
      OrmConfig(
        database: const PostgresDatabase('postgresql://localhost/unused'),
        tables: const [],
      ),
    );
    final base = JasprNextConfig(
      services: (_) => {String: 'app-service'},
      errorMapper: (error) =>
          error is StateError ? const HttpException(418, 'teapot') : null,
    );
    final configured = orm.configure(base);
    final ctx = RequestContext(
      request: Request('GET', Uri.parse('http://localhost/')),
      path: '/',
    );
    late OrmSession active;
    final services = await orm.session.run(() async {
      active = OrmSession.current;
      return configured.services!(ctx);
    });
    expect(services[Orm], same(orm));
    expect(services[OrmSession], same(active));
    expect(services[String], 'app-service');
    expect(configured.errorMapper!(StateError('x'))?.status, 418);
    expect(
      configured.errorMapper!(const OrmUniqueViolation('dup'))?.status,
      409,
    );
  });
}
