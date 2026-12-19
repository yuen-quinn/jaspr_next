import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;

import '../annotations/annotations.dart' show IdStrategy;
import '../dialect/postgres_dialect.dart';
import '../dialect/sql_ddl_dialect.dart';
import '../dialect/sqlite_dialect.dart';
import '../driver/database_driver.dart';
import '../driver/postgres_driver.dart';
import '../driver/sqlite_driver.dart';
import '../metadata/index_spec.dart';
import '../schema/migration.dart';
import '../schema/schema.dart';
import '../types/sql_type.dart';
import '../types/vector.dart';
import 'config.dart';
import 'errors.dart';
import 'session.dart';
import 'snowflake.dart';

/// The ORM handle: owns the connection pool, Snowflake generator and table metadata.
final class Orm {
  Orm(this.config) : snowflake = Snowflake(_resolveSnowflake(config)) {
    _validateTablePrefix(config.tablePrefix);
  }

  final OrmConfig config;
  final Snowflake snowflake;

  /// The database driver selected by [OrmConfig.database].
  late final DatabaseDriver driver = _createDriver(config.database);

  /// The SQL dialect selected by [OrmConfig.database].
  late final SqlDdlDialect dialect = _createDialect(
    config.database,
    config.tablePrefix,
  );

  static DatabaseDriver _createDriver(DatabaseConfig database) =>
      switch (database) {
        final PostgresDatabase db => PostgresDriver(db),
        final SqliteDatabase db => SqliteDriver(db),
      };

  static SqlDdlDialect _createDialect(
    DatabaseConfig database,
    String tablePrefix,
  ) => switch (database) {
    PostgresDatabase() => PostgresDialect(tablePrefix: tablePrefix),
    SqliteDatabase() => SqliteDialect(tablePrefix: tablePrefix),
  };

  static void _validateTablePrefix(String prefix) {
    if (prefix.contains('"') || prefix.contains('.') || prefix.contains(' ')) {
      throw ArgumentError.value(
        prefix,
        'tablePrefix',
        'must not contain quotes, dots or whitespace',
      );
    }
  }

  static SnowflakeConfig _resolveSnowflake(OrmConfig config) {
    final raw = Platform.environment['NJ_ORM_NODE_ID']?.trim();
    if (raw != null && raw.isNotEmpty) {
      final nodeId = int.tryParse(raw);
      if (nodeId == null) {
        throw StateError('NJ_ORM_NODE_ID must be an integer, got "$raw".');
      }
      return SnowflakeConfig(
        nodeId: nodeId,
        epoch: config.snowflake.epoch,
        clockBackoff: config.snowflake.clockBackoff,
      );
    }
    if (config.snowflake.nodeId == 0 && config.debug) {
      stderr.writeln(
        '[jaspr_next_orm] WARNING: Snowflake nodeId is 0. '
        'Set NJ_ORM_NODE_ID to a unique value in multi-instance deployments.',
      );
    }
    return config.snowflake;
  }

  static const String _migrationTable = '_nj_orm_migrations';
  static final RegExp _migrationFile = RegExp(r'^migration_(\d+)\.dart$');

  /// Whether at least one configured table uses Snowflake primary keys.
  bool get _usesSnowflakeIds {
    for (final table in config.tables) {
      for (final column in table.primaryKey) {
        final strategy =
            column.idStrategy ??
            (column.autoIncrement
                ? IdStrategy.autoIncrement
                : IdStrategy.snowflake);
        if (strategy == IdStrategy.snowflake) return true;
      }
    }
    return false;
  }

  Future<void> open() async {
    if (!config.debug &&
        _usesSnowflakeIds &&
        snowflake.config.nodeId == 0 &&
        (Platform.environment['NJ_ORM_NODE_ID']?.trim().isEmpty ?? true)) {
      throw StateError(
        'Snowflake nodeId must be configured in production. '
        'Set NJ_ORM_NODE_ID or pass SnowflakeConfig(nodeId: ...).',
      );
    }
    for (final table in config.tables) {
      dialect.validateTable(table);
    }
    await driver.open();
  }

  Future<void> close() => driver.close();

  /// A session not bound to a Zone, for CLI tools and tests.
  OrmSession get session => OrmSession.internal(this);

  /// Runs [action] with a root session installed in the current Zone.
  Future<T> run<T>(Future<T> Function(OrmSession session) action) {
    final session = OrmSession.internal(this);
    return session.run(() => action(session));
  }

  /// Runs [action] in a transaction.
  Future<T> transaction<T>(
    Future<T> Function(OrmSession tx) action, {
    Isolation isolation = Isolation.readCommitted,
    bool readOnly = false,
    bool retry = false,
    int maxAttempts = 3,
  }) => session.transaction(
    action,
    isolation: isolation,
    readOnly: readOnly,
    retry: retry,
    maxAttempts: maxAttempts,
  );

  /// Creates missing schemas, tables and columns. Development only.
  Future<void> sync() async {
    if (!config.debug) {
      throw StateError(
        'orm.sync() is only allowed when OrmConfig.debug is true; use migrations in production.',
      );
    }
    var vectorExtensionEnsured = false;
    final seen = <String>{};
    for (final table in config.tables) {
      final qualified = dialect.supportsSchemas
          ? '${table.schema ?? 'public'}.${dialect.physicalTableName(table.name)}'
          : dialect.physicalTableName(table.name);
      if (!seen.add(qualified)) {
        throw StateError('Duplicate table metadata for "$qualified".');
      }
      if (dialect.supportsSchemas &&
          table.schema != null &&
          table.schema!.isNotEmpty) {
        await driver.execute(
          'CREATE SCHEMA IF NOT EXISTS ${dialect.quote(table.schema!)}',
        );
      }
      final schema = TableSchema.fromMetadata(table);
      if (dialect.supportsNativeEnums) {
        for (final enumType in schema.enumTypes) {
          await ensureEnumType(
            driver,
            enumType,
            dialect,
            addMissingValues: true,
          );
        }
      }
      if (schema.requiresVectorExtension) {
        if (!dialect.supportsVector) {
          throw OrmUnsupportedFeature(
            '${dialect.name} does not support pgvector columns or indexes.',
          );
        }
        if (!vectorExtensionEnsured) {
          await ensureVectorExtensionOn(driver);
          vectorExtensionEnsured = true;
        }
      }
      await driver.execute(dialect.createTableSql(schema));
      final existing = await dialect.existingColumns(
        driver,
        table.name,
        schema: table.schema,
      );
      for (final column in table.columns) {
        if (existing.contains(column.name)) continue;
        await driver.execute(
          dialect.addColumnSql(
            table.name,
            ColumnSchema.fromMetadata(column),
            schema: table.schema,
          ),
        );
      }
      if (dialect.supportsVector) {
        await _syncIndexes(schema);
      }
    }
  }

  Future<void> _syncIndexes(TableSchema schema) async {
    for (final index in schema.indexes) {
      final column = schema.columns
          .where((column) => column.name == index.column)
          .firstOrNull;
      if (column == null) {
        throw StateError(
          'Index "${index.name}" references missing column '
          '"${schema.name}"."${index.column}".',
        );
      }
      final dimensions = column.vectorDimensions;
      if (dimensions == null) {
        throw StateError(
          'Index "${index.name}" references non-vector column '
          '"${schema.name}"."${index.column}".',
        );
      }
      final existing = await driver.query(
        'SELECT am.amname::text AS method, opc.opcname::text AS opclass, '
        'i.reloptions AS options '
        'FROM pg_class i '
        'JOIN pg_index ix ON ix.indexrelid = i.oid '
        'JOIN pg_class t ON t.oid = ix.indrelid '
        'JOIN pg_namespace nt ON nt.oid = t.relnamespace '
        'JOIN pg_am am ON am.oid = i.relam '
        'JOIN pg_opclass opc ON opc.oid = ix.indclass[0] '
        'WHERE nt.nspname = \$1 AND t.relname = \$2 AND i.relname = \$3',
        [
          schema.schema,
          dialect.physicalTableName(schema.name),
          dialect.physicalIndexName(index.name),
        ],
      );
      final expectedOptions = switch (index.method) {
        VectorIndexMethod.hnsw => [
          'ef_construction=${index.efConstruction}',
          'm=${index.m}',
        ],
        VectorIndexMethod.ivfflat => ['lists=${index.lists}'],
      };
      var matches = false;
      if (existing.isNotEmpty) {
        final row = existing.first;
        final actualOptions = _normalizeIndexOptions(row['options']);
        matches =
            row['method'] == index.method.name &&
            row['opclass'] == index.metric.indexOpclass &&
            _sameStrings(actualOptions, expectedOptions);
      }
      if (matches) continue;
      if (existing.isNotEmpty) {
        await driver.execute(
          'DROP INDEX IF EXISTS ${dialect.qualifiedIndex(index.name, schema.schema)}',
        );
      }
      await driver.execute(
        dialect.createVectorIndexSql(
          table: schema.name,
          schema: schema.schema,
          index: index,
          dimension: dimensions,
        ),
      );
    }
  }

  List<String> _normalizeIndexOptions(Object? raw) {
    final values = raw is List
        ? [for (final item in raw) '$item']
        : raw is String
        ? [raw]
        : const <String>[];
    final normalized = [
      for (final value in values)
        value.replaceAll('"', '').replaceAll(' ', '').toLowerCase(),
    ]..sort();
    return normalized;
  }

  bool _sameStrings(List<String> a, List<String> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }

  String get _migrationTableSql =>
      dialect.qualifiedTable(_migrationTable, 'public');

  Future<void> _ensureMigrationTable(SqlExecutor executor) async {
    await executor.execute(dialect.migrationTableDdl(_migrationTableSql));
    final columns = await dialect.existingColumns(
      executor,
      _migrationTable,
      schema: 'public',
    );
    if (!columns.contains('checksum')) {
      await executor.execute(
        dialect.addMigrationChecksumDdl(_migrationTableSql),
      );
    }
  }

  Future<Map<int, String>> _appliedMigrations(SqlExecutor executor) async {
    final rows = await executor.query(
      'SELECT "version", "checksum" FROM $_migrationTableSql ORDER BY "version"',
    );
    return {
      for (final row in rows)
        (row['version'] as num).toInt(): (row['checksum'] as String?) ?? '',
    };
  }

  /// Applies pending migrations in version order, each in its own transaction.
  ///
  /// Uses a cross-process lock so multiple instances cannot migrate at the same
  /// time. Destructive operations require [allowDestructive].
  Future<List<Migration>> migrate({
    bool dryRun = false,
    bool allowDestructive = false,
  }) async {
    final migrations = [...config.migrations]
      ..sort((a, b) => a.version.compareTo(b.version));
    return driver.withMigrationLock((conn) async {
      await _ensureMigrationTable(conn);
      final appliedMap = await _appliedMigrations(conn);
      final applied = appliedMap.keys.toSet();
      final codeVersions = {for (final m in migrations) m.version};
      final missing = applied.where((v) => !codeVersions.contains(v)).toList();
      if (missing.isNotEmpty) {
        throw StateError(
          'Migration history mismatch: database contains versions not present in code: $missing',
        );
      }
      for (final migration in migrations) {
        if (!applied.contains(migration.version)) continue;
        final recorded = appliedMap[migration.version] ?? '';
        if (recorded.isNotEmpty && recorded != migration.checksum) {
          throw StateError(
            'Migration checksum mismatch for version ${migration.version} '
            '(${migration.name}): recorded $recorded, code ${migration.checksum}.',
          );
        }
      }
      final pending = [
        for (final m in migrations)
          if (!applied.contains(m.version)) m,
      ];
      if (dryRun) {
        for (final migration in pending) {
          stdout.writeln(
            '[dry-run] pending migration ${migration.version} ${migration.name}'
                .trim(),
          );
        }
        return pending;
      }
      final executed = <Migration>[];
      for (final migration in pending) {
        stdout.writeln(
          'Applying migration ${migration.version} ${migration.name}'.trim(),
        );
        await conn.transaction((tx) async {
          final ctx = MigrationContext.internalWithOptions(
            tx,
            dialect: dialect,
            allowDestructive: allowDestructive,
          );
          final session = OrmSession.internal(
            this,
            executor: tx,
            inTransaction: true,
          );
          await session.run(() => migration.up(ctx));
          await tx.execute(
            'INSERT INTO $_migrationTableSql ("version", "name", "checksum") '
            'VALUES (${dialect.placeholder(1)}, ${dialect.placeholder(2)}, '
            '${dialect.placeholder(3)})',
            [migration.version, migration.name, migration.checksum],
          );
          executed.add(migration);
        });
      }
      return executed;
    });
  }

  /// Reverts the most recent [steps] applied migrations, newest first.
  Future<List<Migration>> rollback({
    int steps = 1,
    bool allowDestructive = false,
  }) async {
    if (steps <= 0) return [];
    return driver.withMigrationLock((conn) async {
      await _ensureMigrationTable(conn);
      final applied = await _appliedMigrations(conn);
      if (applied.isEmpty) return [];
      final versions = applied.keys.toList()..sort((a, b) => b.compareTo(a));
      final byVersion = {for (final m in config.migrations) m.version: m};
      final reverted = <Migration>[];
      for (final version in versions.take(steps)) {
        final migration = byVersion[version];
        if (migration == null) {
          throw StateError(
            'Cannot roll back version $version: migration code is missing.',
          );
        }
        stdout.writeln(
          'Rolling back migration $version ${migration.name}'.trim(),
        );
        await conn.transaction((tx) async {
          final ctx = MigrationContext.internalWithOptions(
            tx,
            dialect: dialect,
            allowDestructive: allowDestructive,
          );
          final session = OrmSession.internal(
            this,
            executor: tx,
            inTransaction: true,
          );
          await session.run(() => migration.down(ctx));
          await tx.execute(
            'DELETE FROM $_migrationTableSql '
            'WHERE "version" = ${dialect.placeholder(1)}',
            [version],
          );
        });
        reverted.add(migration);
      }
      return reverted;
    });
  }

  Future<({List<int> applied, List<Migration> pending})>
  migrationStatus() async {
    return driver.withMigrationLock((conn) async {
      await _ensureMigrationTable(conn);
      final applied = (await _appliedMigrations(conn)).keys.toSet();
      final pending =
          config.migrations.where((m) => !applied.contains(m.version)).toList()
            ..sort((a, b) => a.version.compareTo(b.version));
      return (applied: applied.toList()..sort(), pending: pending);
    });
  }

  /// Drops every configured table and the migration history table.
  Future<void> resetDatabase() async {
    Future<void> dropAll() async {
      for (final table in config.tables.reversed) {
        await driver.execute(
          dialect.dropTableSql(table.name, schema: table.schema),
        );
      }
      if (dialect.supportsNativeEnums) {
        final enumTypes = <String, NativeEnumType>{};
        for (final table in config.tables) {
          for (final type in TableSchema.fromMetadata(table).enumTypes) {
            enumTypes['${type.schema}.${type.name}'] = type;
          }
        }
        for (final type in enumTypes.values) {
          await driver.execute(dialect.dropEnumTypeSql(type));
        }
      }
      await driver.execute(
        dialect.dropTableSql(_migrationTable, schema: 'public'),
      );
    }

    final current = driver;
    if (current is SqliteDriver) {
      await current.withForeignKeysDisabled(dropAll);
    } else {
      await dropAll();
    }
  }

  /// Compares [config.tables] against the saved schema snapshot and writes a new
  /// migration Dart file if anything changed.
  Future<String?> generateMigrations({
    String outDir = 'lib/orm/migrations',
    String snapshotFile = '.nj_orm/schema.json',
  }) async {
    final current = SchemaSnapshot.fromTables(config.tables);
    final snapshot = File(snapshotFile);
    final previous = snapshot.existsSync()
        ? SchemaSnapshot.fromJson(
            Map<String, Object?>.from(
              jsonDecode(await snapshot.readAsString()) as Map,
            ),
          )
        : const SchemaSnapshot(tables: {});
    final up = <String>[], down = <String>[];
    void add(String upLine, String downLine) {
      up.add(upLine);
      down.insert(0, downLine);
    }

    final currentTables = current.tables.entries.toList()
      ..sort((a, b) => a.key.compareTo(b.key));
    final previousTables = previous.tables.entries.toList()
      ..sort((a, b) => a.key.compareTo(b.key));
    for (final entry in currentTables) {
      final table = entry.value;
      final old = previous.tables[entry.key];
      if (old == null) {
        add(_createTableCall(table), _dropTableCall(table));
        continue;
      }
      final oldColumns = {for (final c in old.columns) c.name: c};
      final newColumns = {for (final c in table.columns) c.name: c};
      for (final column in table.columns) {
        final before = oldColumns[column.name];
        if (before == null) {
          add(
            _addColumnCall(table, column),
            _dropColumnCall(table, column.name),
          );
        } else if (before.sqlType != column.sqlType ||
            before.nullable != column.nullable) {
          add(_alterColumnCall(table, column), _alterColumnCall(table, before));
        }
      }
      for (final column in old.columns) {
        if (!newColumns.containsKey(column.name)) {
          add(
            _dropColumnCall(table, column.name),
            _addColumnCall(table, column),
          );
        }
      }
      final oldIndexes = {for (final index in old.indexes) index.name: index};
      final newIndexes = {for (final index in table.indexes) index.name: index};
      for (final index in table.indexes) {
        final before = oldIndexes[index.name];
        if (before == null) {
          add(_createIndexCall(table, index), _dropIndexCall(table, index));
        } else if (before != index) {
          add(_dropIndexCall(table, before), _createIndexCall(table, before));
          add(_createIndexCall(table, index), _dropIndexCall(table, index));
        }
      }
      for (final index in old.indexes) {
        if (!newIndexes.containsKey(index.name)) {
          add(_dropIndexCall(table, index), _createIndexCall(table, index));
        }
      }
    }
    for (final entry in previousTables) {
      if (current.tables.containsKey(entry.key)) continue;
      add(_dropTableCall(entry.value), _createTableCall(entry.value));
    }
    if (up.isNotEmpty &&
        current.tables.values.any((table) => table.requiresVectorExtension)) {
      up.insert(0, 'ctx.ensureVectorExtension()');
    }

    snapshot.parent.createSync(recursive: true);
    await snapshot.writeAsString(
      const JsonEncoder.withIndent('  ').convert(current.toJson()),
    );
    if (up.isEmpty) return null;

    final dir = Directory(outDir)..createSync(recursive: true);
    var version = DateTime.now().toUtc().millisecondsSinceEpoch;
    for (final entity in dir.listSync()) {
      final match = _migrationFile.firstMatch(p.basename(entity.path));
      if (match != null) {
        final existing = int.parse(match.group(1)!);
        if (existing >= version) version = existing + 1;
      }
    }
    final className = 'Migration$version';
    final source = StringBuffer()
      ..writeln('// GENERATED CODE - DO NOT MODIFY BY HAND')
      ..writeln("import 'dart:convert';")
      ..writeln("import 'package:jaspr_next_orm/jaspr_next_orm.dart';")
      ..writeln()
      ..writeln('final class $className extends Migration {')
      ..writeln("  const $className() : super($version, name: 'schema');")
      ..writeln()
      ..writeln('  @override')
      ..writeln('  Future<void> up(MigrationContext ctx) async {')
      ..writeln(up.map((line) => '    await $line;').join('\n'))
      ..writeln('  }')
      ..writeln()
      ..writeln('  @override')
      ..writeln('  Future<void> down(MigrationContext ctx) async {')
      ..writeln(down.map((line) => '    await $line;').join('\n'))
      ..writeln('  }')
      ..writeln('}');
    final file = File(p.join(outDir, 'migration_$version.dart'));
    await file.writeAsString(source.toString());
    await _writeMigrationAggregator(outDir);
    return file.path;
  }

  String _jsonArgument(Map<String, Object?> json) =>
      'jsonDecode(${jsonEncode(jsonEncode(json))}) as Map<String, Object?>';

  String _createTableCall(TableSchema table) =>
      'ctx.createTable(TableSchema.fromJson(${_jsonArgument(table.toJson())}))';

  String _dropTableCall(TableSchema table) {
    final buffer = StringBuffer(
      "ctx.dropTable('${table.name}', schema: '${table.schema}'",
    );
    final enums = table.enumTypes;
    if (enums.isNotEmpty) {
      final list = enums
          .map(
            (type) =>
                'NativeEnumType.fromJson(${_jsonArgument(type.toJson())})',
          )
          .join(', ');
      buffer.write(', enumTypes: [$list]');
    }
    buffer.write(')');
    return buffer.toString();
  }

  String _addColumnCall(TableSchema table, ColumnSchema column) =>
      "ctx.addColumn('${table.name}', ColumnSchema.fromJson(${_jsonArgument(column.toJson())}), "
      "schema: '${table.schema}')";

  String _dropColumnCall(TableSchema table, String column) =>
      "ctx.dropColumn('${table.name}', '$column', schema: '${table.schema}')";

  String _alterColumnCall(TableSchema table, ColumnSchema column) =>
      "ctx.alterColumn('${table.name}', ColumnSchema.fromJson(${_jsonArgument(column.toJson())}), "
      "schema: '${table.schema}')";

  String _createIndexCall(TableSchema table, IndexSpec index) {
    final dimensions = table.columns
        .where((column) => column.name == index.column)
        .firstOrNull
        ?.vectorDimensions;
    return 'ctx.createIndex(IndexSpec.fromJson(${_jsonArgument(index.toJson())}), '
        "table: '${table.name}', schema: '${table.schema}'"
        '${dimensions == null ? '' : ', dimensions: $dimensions'})';
  }

  String _dropIndexCall(TableSchema table, IndexSpec index) =>
      "ctx.dropIndex('${index.name}', schema: '${table.schema}')";

  Future<void> _writeMigrationAggregator(String outDir) async {
    final entries = <({int version, String basename})>[];
    for (final entity in Directory(outDir).listSync()) {
      final name = p.basename(entity.path);
      final match = _migrationFile.firstMatch(name);
      if (match != null) {
        entries.add((version: int.parse(match.group(1)!), basename: name));
      }
    }
    entries.sort((a, b) => a.version.compareTo(b.version));
    final source = StringBuffer()
      ..writeln('// GENERATED CODE - DO NOT MODIFY BY HAND')
      ..writeln("import 'package:jaspr_next_orm/jaspr_next_orm.dart';");
    for (final entry in entries) {
      source.writeln("import 'migrations/${entry.basename}';");
    }
    source
      ..writeln()
      ..writeln('final List<Migration> generatedMigrations = [');
    for (final entry in entries) {
      source.writeln('  const Migration${entry.version}(),');
    }
    source.writeln('];');
    await File(p.join(p.dirname(outDir), 'migrations.g.dart'))
        .writeAsString(source.toString());
  }

  /// Small CLI used by `lib/db.dart` / `jaspr_next db`.
  Future<int> runCli(List<String> args) async {
    if (args.isEmpty || args.first == 'help' || args.first == '--help') {
      stdout.writeln(
        'Usage: db <generate|migrate|rollback|status|reset> [options]\n'
        '  generate   generate a migration from entity metadata\n'
        '  migrate    apply pending migrations [--dry-run] [--allow-destructive]\n'
        '  rollback   revert recent migrations [--steps=N] [--allow-destructive]\n'
        '  status     show applied and pending migrations\n'
        '  reset      drop all tables and history [--force]',
      );
      return 0;
    }
    final command = args.first;
    final flags = args.skip(1).toSet();
    if (command == 'generate') {
      final path = await generateMigrations();
      stdout.writeln(
        path == null
            ? '[orm] schema unchanged; no migration written'
            : '[orm] wrote $path',
      );
      return 0;
    }
    if (command == 'reset' && !flags.contains('--force')) {
      stderr.writeln('[orm] reset requires --force');
      return 64;
    }
    Future<int> opened(Future<void> Function() body) async {
      await open();
      try {
        await body();
        return 0;
      } finally {
        await close();
      }
    }

    switch (command) {
      case 'migrate':
        return opened(() async {
          final applied = await migrate(
            dryRun: flags.contains('--dry-run'),
            allowDestructive: flags.contains('--allow-destructive'),
          );
          if (!flags.contains('--dry-run')) {
            stdout.writeln('[orm] applied ${applied.length} migration(s)');
          }
        });
      case 'rollback':
        return opened(() async {
          var steps = 1;
          for (final flag in flags) {
            if (flag.startsWith('--steps=')) {
              steps = int.tryParse(flag.substring('--steps='.length)) ?? 1;
            }
          }
          final reverted = await rollback(
            steps: steps,
            allowDestructive: flags.contains('--allow-destructive'),
          );
          stdout.writeln('[orm] rolled back ${reverted.length} migration(s)');
        });
      case 'status':
        return opened(() async {
          final status = await migrationStatus();
          stdout.writeln('[orm] applied: ${status.applied}');
          stdout.writeln(
            '[orm] pending: ${status.pending.map((m) => m.version).toList()}',
          );
        });
      case 'reset':
        return opened(() async {
          await resetDatabase();
          stdout.writeln('[orm] dropped all configured tables');
        });
      default:
        stderr.writeln('[orm] unknown command: $command');
        return 64;
    }
  }
}
