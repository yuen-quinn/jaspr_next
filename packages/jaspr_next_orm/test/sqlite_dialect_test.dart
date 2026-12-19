import 'package:jaspr_next_orm/jaspr_next_orm.dart';
import 'package:test/test.dart';

void main() {
  const dialect = SqliteDialect(tablePrefix: 'app_');

  test('renders SQLite placeholders, quoting and table prefixes', () {
    expect(dialect.placeholder(1), '?');
    expect(dialect.placeholder(42), '?');
    expect(dialect.quote('users'), '"users"');
    expect(dialect.qualifiedTable('users', 'public'), '"app_users"');
    expect(dialect.qualifiedTable('users', 'main'), '"app_users"');
    expect(
      dialect.qualifiedIndex('users_email_idx', 'public'),
      '"app_users_email_idx"',
    );
    expect(dialect.supportsSchemas, isFalse);
    expect(dialect.supportsVector, isFalse);
    expect(dialect.supportsNativeEnums, isFalse);
    expect(dialect.supportsRowLocks, isFalse);
    expect(dialect.supportsAlterColumn, isFalse);
    expect(dialect.likeEscapeClause, " ESCAPE '\\'");
    expect(dialect.ilikeOperator, 'LIKE');
    expect(dialect.lowerIlikeOperands, isTrue);
  });

  test('maps ORM types onto SQLite storage classes', () {
    const table = TableSchema(
      name: 'users',
      columns: [
        ColumnSchema(
          name: 'id',
          sqlType: 'bigint',
          primaryKey: true,
          autoIncrement: true,
        ),
        ColumnSchema(name: 'email', sqlType: 'varchar(10)', unique: true),
        ColumnSchema(name: 'active', sqlType: 'boolean'),
        ColumnSchema(name: 'score', sqlType: 'double precision'),
        ColumnSchema(name: 'created_at', sqlType: 'timestamptz'),
        ColumnSchema(name: 'payload', sqlType: 'jsonb', nullable: true),
        ColumnSchema(name: 'avatar', sqlType: 'bytea', nullable: true),
        ColumnSchema(name: 'amount', sqlType: 'numeric(20,4)'),
        ColumnSchema(name: 'tags', sqlType: 'text[]'),
        ColumnSchema(name: 'ip', sqlType: 'inet'),
      ],
      primaryKey: ['id'],
    );

    final sql = dialect.createTableSql(table);
    expect(sql, startsWith('CREATE TABLE IF NOT EXISTS "app_users" ('));
    expect(sql, contains('"id" INTEGER PRIMARY KEY AUTOINCREMENT'));
    expect(
      sql,
      contains('"email" TEXT NOT NULL UNIQUE CHECK (length("email") <= 10)'),
    );
    expect(sql, contains('"active" INTEGER NOT NULL'));
    expect(sql, contains('"score" REAL NOT NULL'));
    expect(sql, contains('"created_at" INTEGER NOT NULL'));
    expect(sql, contains('"payload" TEXT'));
    expect(sql, contains('"avatar" BLOB'));
    expect(sql, contains('"amount" NUMERIC NOT NULL'));
    expect(sql, contains('"tags" TEXT NOT NULL'));
    expect(sql, contains('"ip" TEXT NOT NULL'));
  });

  test('renders native enum columns as TEXT with a CHECK constraint', () {
    const table = TableSchema(
      name: 'status_records',
      columns: [
        ColumnSchema(name: 'id', sqlType: 'bigint', primaryKey: true),
        ColumnSchema(
          name: 'status',
          sqlType: 'text',
          enumType: NativeEnumType('task_status', 'public', [
            'pending',
            'active',
          ]),
        ),
        ColumnSchema(
          name: 'previous',
          sqlType: 'text',
          nullable: true,
          enumType: NativeEnumType('task_status', 'public', [
            'pending',
            'active',
          ]),
        ),
      ],
      primaryKey: ['id'],
    );

    final sql = dialect.createTableSql(table);
    expect(
      sql,
      contains(
        '"status" TEXT NOT NULL CHECK ("status" IN (\'pending\', \'active\'))',
      ),
    );
    expect(
      sql,
      contains(
        '"previous" TEXT CHECK ("previous" IN (\'pending\', \'active\'))',
      ),
    );
  });

  test('rejects unsupported ALTER TABLE ADD COLUMN shapes', () {
    expect(
      () => dialect.addColumnSql(
        'users',
        const ColumnSchema(name: 'nickname', sqlType: 'text', unique: true),
      ),
      throwsA(isA<OrmUnsupportedFeature>()),
    );
    expect(
      () => dialect.addColumnSql(
        'users',
        const ColumnSchema(name: 'id2', sqlType: 'bigint', primaryKey: true),
      ),
      throwsA(isA<OrmUnsupportedFeature>()),
    );
  });

  test('rejects AUTOINCREMENT on non-integer keys', () {
    expect(
      () => dialect.columnDdl(
        const ColumnSchema(
          name: 'id',
          sqlType: 'text',
          primaryKey: true,
          autoIncrement: true,
        ),
        inlinePrimaryKey: true,
      ),
      throwsA(isA<OrmUnsupportedFeature>()),
    );
  });

  test('explain uses EXPLAIN QUERY PLAN and rejects ANALYZE', () {
    expect(
      dialect.explainSql('SELECT 1', analyze: false),
      'EXPLAIN QUERY PLAN SELECT 1',
    );
    expect(
      () => dialect.explainSql('SELECT 1', analyze: true),
      throwsA(isA<OrmUnsupportedFeature>()),
    );
    expect(dialect.explainRowText({'detail': 'SCAN users'}), 'SCAN users');
  });

  test('migration table DDL is SQLite-specific', () {
    expect(
      dialect.migrationTableDdl('"app__nj_orm_migrations"'),
      contains('"version" INTEGER PRIMARY KEY'),
    );
    expect(
      dialect.addMigrationChecksumDdl('"app__nj_orm_migrations"'),
      'ALTER TABLE "app__nj_orm_migrations" '
      'ADD COLUMN "checksum" TEXT NOT NULL DEFAULT \'\'',
    );
  });
}
