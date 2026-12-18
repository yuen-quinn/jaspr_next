import 'dart:async';

import 'package:jaspr_next/server.dart' show cached, revalidateTag;
import 'package:uuid/uuid.dart';

import '../annotations/annotations.dart';
import '../dialect/postgres_dialect.dart';
import '../driver/postgres_driver.dart';
import '../metadata/column_ref.dart';
import '../metadata/db_table.dart';
import '../metadata/relation.dart';
import '../metadata/table_metadata.dart';
import '../query/expression.dart';
import '../query/query.dart';
import '../query/query_spec.dart';
import '../types/sql_type.dart';
import 'config.dart';
import 'errors.dart';
import 'orm.dart';

/// Request-scoped database session.
final class OrmSession {
  OrmSession.internal(
    this.orm, {
    this._executor,
    this.readOnly = false,
    this._inTransaction = false,
  });

  final Orm orm;
  final SqlExecutor? _executor;
  final bool readOnly;
  final bool _inTransaction;
  final Set<TableMetadata> _writtenTables = {};
  static final Uuid _uuid = Uuid();
  static int _nextSavepointId = 0;

  bool get inTransaction => _inTransaction;

  /// Runs [action] inside a transaction with a [tx] session bound to the
  /// current Zone.
  ///
  /// Nested calls run inside a `SAVEPOINT`. With [retry] enabled, the whole
  /// callback is retried on serialization failures and deadlocks.
  Future<T> transaction<T>(
    Future<T> Function(OrmSession tx) action, {
    Isolation isolation = Isolation.readCommitted,
    bool readOnly = false,
    bool retry = false,
    int maxAttempts = 3,
  }) async {
    if (_inTransaction) {
      return _savepointTransaction(action, readOnly: readOnly);
    }
    final effectiveReadOnly = this.readOnly || readOnly;
    final attempts = retry ? (maxAttempts < 1 ? 1 : maxAttempts) : 1;
    Object? lastError;
    StackTrace? lastStack;
    for (var attempt = 0; attempt < attempts; attempt++) {
      try {
        final result = await orm.driver
            .transaction<({T value, Set<TableMetadata> writes})>(
              (executor) async {
                final tx = OrmSession.internal(
                  orm,
                  executor: executor,
                  readOnly: effectiveReadOnly,
                  inTransaction: true,
                );
                final value = await tx.run(() => action(tx));
                return (value: value, writes: {...tx._writtenTables});
              },
              isolation: isolation,
              readOnly: effectiveReadOnly,
            );
        _invalidateTables(result.writes);
        return result.value;
      } on OrmSerializationFailure catch (error, stack) {
        lastError = error;
        lastStack = stack;
      } on OrmDeadlock catch (error, stack) {
        lastError = error;
        lastStack = stack;
      }
      if (attempt + 1 < attempts) {
        await Future<void>.delayed(Duration(milliseconds: 50 * (1 << attempt)));
      }
    }
    Error.throwWithStackTrace(lastError!, lastStack!);
  }

  Future<T> _savepointTransaction<T>(
    Future<T> Function(OrmSession tx) action, {
    required bool readOnly,
  }) async {
    final name = 'nj_sp_${_nextSavepointId++}';
    await executor.execute('SAVEPOINT $name');
    final tx = OrmSession.internal(
      orm,
      executor: executor,
      readOnly: this.readOnly || readOnly,
      inTransaction: true,
    );
    try {
      final value = await tx.run(() => action(tx));
      await executor.execute('RELEASE SAVEPOINT $name');
      _writtenTables.addAll(tx._writtenTables);
      return value;
    } catch (_) {
      try {
        await executor.execute('ROLLBACK TO SAVEPOINT $name');
        await executor.execute('RELEASE SAVEPOINT $name');
      } catch (_) {}
      rethrow;
    }
  }

  /// Caches the result of [compute] using jaspr_next's cache store.
  ///
  /// Not allowed inside a transaction because uncommitted results must not be
  /// cached.
  Future<T> cachedFor<T>(
    String key,
    Future<T> Function() compute, {
    Set<String> tags = const {},
    Duration? ttl,
  }) {
    if (_inTransaction) {
      throw StateError('cachedFor(...) cannot be used inside a transaction.');
    }
    return cached(key, compute, tags: tags, ttl: ttl);
  }

  /// Sets transaction-local pgvector search parameters.
  ///
  /// Uses `SET LOCAL`, so the settings only apply to the current transaction
  /// and never leak back into the connection pool.
  Future<void> setVectorSearchOptions({
    int? efSearch,
    int? ivfflatProbes,
  }) async {
    if (!_inTransaction) {
      throw StateError(
        'setVectorSearchOptions(...) must be called inside a transaction.',
      );
    }
    if (efSearch != null) {
      if (efSearch < 1) {
        throw ArgumentError.value(efSearch, 'efSearch', 'must be >= 1');
      }
      await executor.execute('SET LOCAL hnsw.ef_search = $efSearch');
    }
    if (ivfflatProbes != null) {
      if (ivfflatProbes < 1) {
        throw ArgumentError.value(
          ivfflatProbes,
          'ivfflatProbes',
          'must be >= 1',
        );
      }
      await executor.execute('SET LOCAL ivfflat.probes = $ivfflatProbes');
    }
  }

  void _recordWrite(TableMetadata table) {
    if (_inTransaction) {
      _writtenTables.add(table);
    } else {
      _invalidateTables({table});
    }
  }

  void _invalidateTables(Iterable<TableMetadata> tables) {
    final tags = <String>{};
    for (final table in tables) {
      tags.addAll(orm.config.cacheTagsFor(table));
    }
    for (final tag in tags) {
      revalidateTag(tag);
    }
  }

  SqlExecutor get executor => _executor ?? orm.driver;

  static OrmSession get current {
    final value = Zone.current[#njOrmSession];
    if (value is OrmSession) return value;
    throw const OrmNotInitializedError();
  }

  /// Runs [body] with this session installed in the current Zone.
  Future<T> run<T>(FutureOr<T> Function() body) =>
      runZoned(() async => await body(), zoneValues: {#njOrmSession: this});

  PostgresDialect get dialect =>
      PostgresDialect(tablePrefix: orm.config.tablePrefix);

  void _ensureWritable() {
    if (readOnly) throw const OrmReadOnlyError();
  }

  void _requireWhere(
    bool hasWhere,
    bool allowAll,
    String table,
    String action,
  ) {
    if (!hasWhere && !allowAll) {
      throw StateError(
        'Refusing to $action every row of "$table" without a '
        'where(...) clause. Use allowAllUpdates() to opt in.',
      );
    }
  }

  Future<List<R>> fetch<R>(QuerySpec<R> query) async => [
    for (final row in await fetchRows(query)) query.mapRow(row),
  ];

  Future<List<Map<String, Object?>>> _query(SqlWriter writer) => executor.query(
    writer.toString(),
    writer.parameters,
    writer.parameterTypes,
  );

  Future<int> _execute(SqlWriter writer) => executor.execute(
    writer.toString(),
    writer.parameters,
    writer.parameterTypes,
  );

  Future<List<Map<String, Object?>>> fetchRows(QuerySpec<dynamic> query) {
    final writer = _writer(tableAliases: query.tableAliases);
    query.writeSelectSql(writer, dialect);
    return _query(writer);
  }

  Future<int> countQuery(QuerySpec<dynamic> query) async {
    final writer = _writer(tableAliases: query.tableAliases);
    query.writeCountSql(writer, dialect);
    final value = (await _query(writer)).first['c'];
    return value is int ? value : (value as num).toInt();
  }

  String _assignment(
    SqlWriter writer,
    ColumnRef<dynamic> column,
    Object? value,
  ) =>
      '${dialect.quote(column.name)} = '
      '${writer.addParameter(column.encodeValue(value), type: column.sqlType.driverType)}';

  Future<int> updateQuery<R, C extends DbTable<dynamic, dynamic, Cols>, Cols>(
    Query<R, C, Cols> query,
    PatchDto<dynamic> values,
  ) async {
    _ensureWritable();
    _requireWhere(
      query.whereExpr != null,
      query.allowAllMutation,
      query.table.name,
      'update',
    );
    final raw = Map<String, Object?>.from(values.toRow());
    final writer = _writer(tableAliases: query.tableAliases);
    final sets = <String>[];
    for (final entry in raw.entries) {
      final column = query.table.columnByName(entry.key);
      if (column == null) throw StateError('Unknown column "${entry.key}".');
      if (column.primaryKey) {
        throw StateError('Primary key "${entry.key}" cannot be patched.');
      }
      sets.add(_assignment(writer, column, entry.value));
    }
    final updatedAt = query.table.updatedAtColumn;
    if (updatedAt != null && !raw.containsKey(updatedAt.name)) {
      sets.add(_assignment(writer, updatedAt, _now()));
    }
    final version = query.table.versionColumn;
    if (version != null && !raw.containsKey(version.name)) {
      final quoted = dialect.quote(version.name);
      sets.add('$quoted = $quoted + 1');
    }
    if (sets.isEmpty) {
      if (query.expectedVersion != null) {
        throw const OrmOptimisticLockException(
          'The row was modified by another transaction (version mismatch).',
        );
      }
      return 0;
    }
    writer.write(
      'UPDATE ${dialect.qualifiedTable(query.table.name, query.table.schema)} '
      'AS ${dialect.quote(query.rootAlias)} SET ${sets.join(', ')}',
    );
    query.writeWhereSql(writer, dialect);
    final affected = await _execute(writer);
    if (query.expectedVersion != null && affected == 0) {
      throw const OrmOptimisticLockException(
        'The row was modified by another transaction (version mismatch).',
      );
    }
    if (affected > 0) _recordWrite(query.table);
    return affected;
  }

  Future<int> updateDynamicQuery(
    DynamicQuery query,
    PatchDto<dynamic> values,
  ) async {
    _ensureWritable();
    _requireWhere(
      query.whereExpr != null,
      query.allowAllMutation,
      query.table.name,
      'update',
    );
    final raw = Map<String, Object?>.from(values.toRow());
    final writer = _writer(tableAliases: query.tableAliases);
    final sets = <String>[];
    for (final entry in raw.entries) {
      final column = query.table.columnByName(entry.key);
      if (column == null) throw StateError('Unknown column "${entry.key}".');
      if (column.primaryKey) {
        throw StateError('Primary key "${entry.key}" cannot be patched.');
      }
      sets.add(_assignment(writer, column, entry.value));
    }
    final updatedAt = query.table.updatedAtColumn;
    if (updatedAt != null && !raw.containsKey(updatedAt.name)) {
      sets.add(_assignment(writer, updatedAt, _now()));
    }
    final version = query.table.versionColumn;
    if (version != null && !raw.containsKey(version.name)) {
      final quoted = dialect.quote(version.name);
      sets.add('$quoted = $quoted + 1');
    }
    if (sets.isEmpty) {
      if (query.expectedVersion != null) {
        throw const OrmOptimisticLockException(
          'The row was modified by another transaction (version mismatch).',
        );
      }
      return 0;
    }
    writer.write(
      'UPDATE ${dialect.qualifiedTable(query.table.name, query.table.schema)} '
      'AS ${dialect.quote(query.rootAlias)} SET ${sets.join(', ')}',
    );
    query.writeWhereSql(writer, dialect);
    final affected = await _execute(writer);
    if (query.expectedVersion != null && affected == 0) {
      throw const OrmOptimisticLockException(
        'The row was modified by another transaction (version mismatch).',
      );
    }
    return affected;
  }

  Future<int> deleteQuery<R, C extends DbTable<dynamic, dynamic, Cols>, Cols>(
    Query<R, C, Cols> query,
  ) async {
    _ensureWritable();
    _requireWhere(
      query.whereExpr != null,
      query.allowAllMutation,
      query.table.name,
      'delete',
    );
    final writer = _writer(tableAliases: query.tableAliases);
    final target =
        '${dialect.qualifiedTable(query.table.name, query.table.schema)} '
        'AS ${dialect.quote(query.rootAlias)}';
    final deletedAt = query.table.deletedAtColumn;
    if (deletedAt != null && !query.hardDeleteMode) {
      final updatedAt = query.table.updatedAtColumn;
      final sets = [
        _assignment(writer, deletedAt, _now()),
        if (updatedAt != null) _assignment(writer, updatedAt, _now()),
      ];
      writer.write('UPDATE $target SET ${sets.join(', ')}');
    } else {
      writer.write('DELETE FROM $target');
    }
    query.writeWhereSql(writer, dialect);
    final affected = await _execute(writer);
    if (affected > 0) _recordWrite(query.table);
    return affected;
  }

  ColumnRef<dynamic>? _columnOn(TableMetadata table, String name) =>
      table.columns.where((column) => column.name == name).firstOrNull;

  void _writeJoinKeyPredicate(
    SqlWriter writer,
    PostgresDialect dialect,
    JoinMutableQuery query,
    TableMetadata target,
  ) {
    final keys = target.primaryKey;
    writer.write('(');
    for (var i = 0; i < keys.length; i++) {
      if (i > 0) writer.write(', ');
      writer.write(dialect.quote(keys[i].name));
    }
    writer.write(') IN (');
    query.writeKeySelectSql(writer, dialect, keys);
    writer.write(')');
  }

  Future<int> updateJoinQuery(
    JoinMutableQuery query,
    PatchDto<dynamic> values,
  ) async {
    _ensureWritable();
    final target = query.targetTable;
    _requireWhere(
      query.whereExpr != null,
      query.allowAllMutation,
      target.name,
      'update',
    );
    final raw = Map<String, Object?>.from(values.toRow());
    final writer = _writer(tableAliases: query.tableAliases);
    final sets = <String>[];
    for (final entry in raw.entries) {
      final column = _columnOn(target, entry.key);
      if (column == null) throw StateError('Unknown column "${entry.key}".');
      if (column.primaryKey) {
        throw StateError('Primary key "${entry.key}" cannot be patched.');
      }
      sets.add(_assignment(writer, column, entry.value));
    }
    final updatedAt = target.updatedAtColumn;
    if (updatedAt != null && !raw.containsKey(updatedAt.name)) {
      sets.add(_assignment(writer, updatedAt, _now()));
    }
    final version = target.versionColumn;
    if (version != null && !raw.containsKey(version.name)) {
      final quoted = dialect.quote(version.name);
      sets.add('$quoted = $quoted + 1');
    }
    if (sets.isEmpty) {
      if (query.expectedVersion != null) {
        throw const OrmOptimisticLockException(
          'The row was modified by another transaction (version mismatch).',
        );
      }
      return 0;
    }
    writer.write(
      'UPDATE ${dialect.qualifiedTable(target.name, target.schema)} '
      'SET ${sets.join(', ')} WHERE ',
    );
    _writeJoinKeyPredicate(writer, dialect, query, target);
    if (query.expectedVersion != null && version != null) {
      final placeholder = writer.addParameter(
        version.encodeValue(query.expectedVersion),
        type: version.sqlType.driverType,
      );
      writer.write(' AND ${dialect.quote(version.name)} = $placeholder');
    }
    final affected = await _execute(writer);
    if (query.expectedVersion != null && affected == 0) {
      throw const OrmOptimisticLockException(
        'The row was modified by another transaction (version mismatch).',
      );
    }
    if (affected > 0) _recordWrite(target);
    return affected;
  }

  Future<int> deleteJoinQuery(JoinMutableQuery query) async {
    _ensureWritable();
    final target = query.targetTable;
    _requireWhere(
      query.whereExpr != null,
      query.allowAllMutation,
      target.name,
      'delete',
    );
    final writer = _writer(tableAliases: query.tableAliases);
    final deletedAt = target.deletedAtColumn;
    if (deletedAt != null && !query.hardDeleteMode) {
      final updatedAt = target.updatedAtColumn;
      final sets = [
        _assignment(writer, deletedAt, _now()),
        if (updatedAt != null) _assignment(writer, updatedAt, _now()),
      ];
      writer.write(
        'UPDATE ${dialect.qualifiedTable(target.name, target.schema)} '
        'SET ${sets.join(', ')} WHERE ',
      );
    } else {
      writer.write(
        'DELETE FROM ${dialect.qualifiedTable(target.name, target.schema)} WHERE ',
      );
    }
    _writeJoinKeyPredicate(writer, dialect, query, target);
    final affected = await _execute(writer);
    if (affected > 0) _recordWrite(target);
    return affected;
  }

  // ---------------------------------------------------------------------------
  // Relations: include, lazy loading and cascade save
  // ---------------------------------------------------------------------------

  Future<List<Object?>> attachIncludes(
    List<Object?> entities,
    List<RelationSelection<dynamic>> selections,
  ) async {
    var current = entities;
    for (final selection in selections) {
      current = await _attachSelection(current, selection);
    }
    return current;
  }

  Future<List<Object?>> _attachSelection(
    List<Object?> parents,
    RelationSelection<dynamic> selection,
  ) async {
    if (parents.isEmpty) return parents;
    final ref = selection.relation;
    if (ref.through != null) {
      return _attachManyToMany(parents, selection);
    }
    final sourceKeys = <Object?>{};
    for (final parent in parents) {
      final key = ref.sourceValue(parent);
      if (key != null) sourceKeys.add(key);
    }
    if (sourceKeys.isEmpty) {
      return [
        for (final parent in parents)
          ref.attachValue(parent, ref.isMany ? const <Object?>[] : null),
      ];
    }
    final children = await _queryRelated(
      ref,
      sourceKeys.toList(),
      selection.filter,
    );
    var attachedChildren = children;
    if (selection.children.isNotEmpty && children.isNotEmpty) {
      attachedChildren = await attachIncludes(children, selection.children);
    }
    final grouped = <Object?, List<Object?>>{};
    for (final child in attachedChildren) {
      final key = ref.targetValue(child);
      grouped.putIfAbsent(key, () => []).add(child);
    }
    return [
      for (final parent in parents)
        () {
          final values = grouped[ref.sourceValue(parent)] ?? const <Object?>[];
          final value = ref.isMany
              ? values
              : (values.isEmpty ? null : values.first);
          return ref.attachValue(parent, value);
        }(),
    ];
  }

  Future<List<Object?>> _attachManyToMany(
    List<Object?> parents,
    RelationSelection<dynamic> selection,
  ) async {
    final ref = selection.relation;
    final sourceKeys = <Object?>{};
    for (final parent in parents) {
      final key = ref.sourceValue(parent);
      if (key != null) sourceKeys.add(key);
    }
    if (sourceKeys.isEmpty) {
      return [
        for (final parent in parents)
          ref.attachValue(parent, const <Object?>[]),
      ];
    }
    final (schema, table) = _splitRelationTable(ref.through!);
    final sourceCol = ref.throughSourceColumn!;
    final targetCol = ref.throughTargetColumn!;
    final placeholders = [
      for (var i = 0; i < sourceKeys.length; i++) dialect.placeholder(i + 1),
    ].join(', ');
    final rows = await executor.query(
      'SELECT ${dialect.quote(sourceCol)} AS "src", ${dialect.quote(targetCol)} AS "tgt" '
      'FROM ${dialect.qualifiedTable(table, schema)} '
      'WHERE ${dialect.quote(sourceCol)} IN ($placeholders)',
      sourceKeys.toList(),
    );
    final links = <Object?, List<Object?>>{};
    final targetIds = <Object?>{};
    for (final row in rows) {
      final src = row['src'];
      final tgt = row['tgt'];
      links.putIfAbsent(src, () => []).add(tgt);
      targetIds.add(tgt);
    }
    if (targetIds.isEmpty) {
      return [
        for (final parent in parents)
          ref.attachValue(parent, const <Object?>[]),
      ];
    }
    final targetRows = await _queryRelated(
      ref,
      targetIds.toList(),
      selection.filter,
    );
    var attachedTargets = targetRows;
    if (selection.children.isNotEmpty && targetRows.isNotEmpty) {
      attachedTargets = await attachIncludes(targetRows, selection.children);
    }
    final byKey = <Object?, Object?>{
      for (final target in attachedTargets) ref.targetValue(target): target,
    };
    return [
      for (final parent in parents)
        ref.attachValue(parent, [
          for (final id in links[ref.sourceValue(parent)] ?? const <Object?>[])
            if (byKey.containsKey(id)) byKey[id]!,
        ]),
    ];
  }

  Future<List<Object?>> _queryRelated(
    RelationRef<dynamic, dynamic, dynamic> ref,
    List<Object?> keys,
    Expr<bool>? filter,
  ) async {
    final table = ref.targetTable() as DbTable<dynamic, dynamic, dynamic>;
    final column = table.columnByName(ref.targetColumn);
    if (column == null) {
      throw StateError(
        'Relation "${ref.name}" references missing column '
        '"${table.name}"."${ref.targetColumn}".',
      );
    }
    final query = table.dynamicAll();
    final condition = column.inListDynamic(keys);
    query.whereExpr = filter == null
        ? condition
        : combineAnd(condition, filter);
    return [
      for (final row in await query.toList(session: this)) row as Object?,
    ];
  }

  Future<List<Object?>> loadRelationMany(
    Object? parent,
    RelationRef<dynamic, dynamic, dynamic> ref,
  ) async {
    if (parent == null) return const [];
    final attached = await attachIncludes([parent], [ref.asSelection()]);
    final value = ref.readValue(attached.first);
    return value is List ? value.cast<Object?>() : const [];
  }

  Future<Object?> loadRelationOne(
    Object? parent,
    RelationRef<dynamic, dynamic, dynamic> ref,
  ) async {
    if (parent == null) return null;
    final attached = await attachIncludes([parent], [ref.asSelection()]);
    return ref.readValue(attached.first);
  }

  Future<T> saveEntity<T, C extends DbTable<T, C, Cols>, Cols>(
    C table,
    T entity, {
    required InsertDto<T> Function(T) toInsert,
    required PatchDto<T> Function(T) toPatch,
    required List<Object?> Function(T) primaryKeyValues,
    bool cascade = false,
    OrmSession? session,
  }) async {
    final s = session ?? OrmSession.current;
    if (cascade && !s.inTransaction) {
      return s.transaction(
        (tx) => saveEntity<T, C, Cols>(
          table,
          entity,
          toInsert: toInsert,
          toPatch: toPatch,
          primaryKeyValues: primaryKeyValues,
          cascade: true,
          session: tx,
        ),
      );
    }
    var working = entity;
    final reattach = <(RelationRef<dynamic, dynamic, dynamic>, Object?)>[];
    if (cascade) {
      for (final ref in table.relations) {
        if (ref.kind == RelationKind.manyToOne ||
            (ref.kind == RelationKind.oneToOne && !ref.isInverse)) {
          final related = ref.readValue(working);
          if (related == null) continue;
          final savedChild = await _saveCascadeChild(ref, related, s);
          final key = ref.targetValue(savedChild);
          if (ref.setTargetForeignKey != null && ref.sourceHoldsForeignKey) {
            // handled below for owning relation
          }
          if (ref.setSourceForeignKey != null) {
            working = ref.setSourceForeignKey!(working, key) as T;
          }
          reattach.add((ref, savedChild));
        }
      }
    }

    final pkColumns = table.primaryKey;
    final pkValues = primaryKeyValues(working);
    var maybeNew = pkValues.any((value) => value == null);
    if (pkColumns.length == 1 && pkValues.length == 1) {
      final column = pkColumns.single;
      final value = pkValues.single;
      final strategy =
          column.idStrategy ??
          (column.autoIncrement
              ? IdStrategy.autoIncrement
              : IdStrategy.snowflake);
      if ((strategy == IdStrategy.snowflake ||
              strategy == IdStrategy.autoIncrement) &&
          value is num &&
          value == 0) {
        maybeNew = true;
      }
      if (strategy == IdStrategy.uuid && value is String && value.isEmpty) {
        maybeNew = true;
      }
    }
    DynamicQuery keyQuery() {
      final query = table.dynamicAll();
      Expr<bool>? predicate;
      for (var i = 0; i < pkColumns.length; i++) {
        if (pkValues[i] == null) continue;
        predicate = combineAnd(predicate, pkColumns[i].eq(pkValues[i]));
      }
      query.whereExpr = predicate;
      return query;
    }

    var exists = false;
    if (!maybeNew) {
      exists = await keyQuery().firstOrNull(session: s) != null;
    }
    T saved;
    if (!exists) {
      saved = await s.insert<T, C, Cols>(table, toInsert(working));
    } else {
      final query = keyQuery();
      await s.updateDynamicQuery(query, toPatch(working));
      final fresh = await keyQuery().firstOrNull(session: s);
      saved = (fresh ?? working) as T;
    }

    if (cascade) {
      for (final ref in table.relations) {
        if (!ref.isMany) {
          if (ref.kind == RelationKind.oneToOne && ref.isInverse) {
            final related = ref.readValue(working);
            if (related == null) continue;
            final parentKey = ref.sourceValue(saved);
            final prepared =
                ref.setTargetForeignKey?.call(related, parentKey) ?? related;
            final savedChild = await _saveCascadeChild(ref, prepared, s);
            saved = ref.attachValue(saved, savedChild) as T;
          }
          continue;
        }
        final related = ref.readValue(working);
        if (related is! List || related.isEmpty) continue;
        final savedChildren = <Object?>[];
        if (ref.through != null) {
          for (final child in related) {
            savedChildren.add(await _saveCascadeChild(ref, child, s));
          }
          final sourceKey = ref.sourceValue(saved);
          for (final savedChild in savedChildren) {
            await _linkThrough(ref, sourceKey, ref.targetValue(savedChild), s);
          }
        } else {
          final parentKey = ref.sourceValue(saved);
          for (final child in related) {
            final prepared =
                ref.setTargetForeignKey?.call(child, parentKey) ?? child;
            savedChildren.add(await _saveCascadeChild(ref, prepared, s));
          }
        }
        saved = ref.attachValue(saved, savedChildren) as T;
      }
      for (final (ref, child) in reattach) {
        saved = ref.attachValue(saved, child) as T;
      }
    }
    return saved;
  }

  Future<Object?> _saveCascadeChild(
    RelationRef<dynamic, dynamic, dynamic> ref,
    Object? child,
    OrmSession session,
  ) async {
    final save = ref.targetSave;
    if (save == null) {
      throw StateError('Relation "${ref.name}" does not support cascade save.');
    }
    return save(child, cascade: true, session: session);
  }

  Future<void> _linkThrough(
    RelationRef<dynamic, dynamic, dynamic> ref,
    Object? sourceKey,
    Object? targetKey,
    OrmSession session,
  ) async {
    final (schema, table) = _splitRelationTable(ref.through!);
    await session.executor.execute(
      'INSERT INTO ${dialect.qualifiedTable(table, schema)} '
      '(${dialect.quote(ref.throughSourceColumn!)}, ${dialect.quote(ref.throughTargetColumn!)}) '
      'VALUES (\$1, \$2) ON CONFLICT DO NOTHING',
      [sourceKey, targetKey],
    );
  }

  (String?, String) _splitRelationTable(String name) {
    final index = name.indexOf('.');
    if (index < 0) return (null, name);
    return (name.substring(0, index), name.substring(index + 1));
  }

  Future<T> insert<T, C extends DbTable<T, C, Cols>, Cols>(
    DbTable<T, C, Cols> table,
    InsertDto<T> values,
  ) async {
    _ensureWritable();
    final raw = _prepareRows(table, [values]).single;
    final writer = _writer();
    final columns = <String>[];
    final placeholders = <String>[];
    for (final entry in raw.entries) {
      final column = table.columnByName(entry.key)!;
      columns.add(dialect.quote(column.name));
      placeholders.add(
        writer.addParameter(
          column.encodeValue(entry.value),
          type: column.sqlType.driverType,
        ),
      );
    }
    final target = dialect.qualifiedTable(table.name, table.schema);
    final suffix = ' ${_returningSql(table)}';
    writer.write(
      columns.isEmpty
          ? 'INSERT INTO $target DEFAULT VALUES$suffix'
          : 'INSERT INTO $target (${columns.join(', ')}) VALUES (${placeholders.join(', ')})$suffix',
    );
    final rows = await _query(writer);
    if (rows.isEmpty) {
      throw StateError('Insert into "${table.name}" returned no row.');
    }
    _recordWrite(table);
    return table.fromRow(rows.first);
  }

  bool _hasAutoIncrement(DbTable<dynamic, dynamic, dynamic> table) =>
      table.primaryKey.any((column) => column.autoIncrement);

  Future<List<T>> insertAll<T, C extends DbTable<T, C, Cols>, Cols>(
    DbTable<T, C, Cols> table,
    List<InsertDto<T>> values, {
    int batchSize = 500,
  }) async {
    _ensureWritable();
    if (values.isEmpty) return [];
    final prepared = _prepareRows(table, values);
    final columns = _unionColumns(prepared);
    if (columns.isEmpty) {
      return [for (final value in values) await insert(table, value)];
    }
    final result = await _insertChunks(
      table,
      prepared,
      columns,
      requestedBatch: batchSize,
      returning: _hasAutoIncrement(table),
    );
    _recordWrite(table);
    return result;
  }

  Future<List<T>> upsert<T, C extends DbTable<T, C, Cols>, Cols>(
    DbTable<T, C, Cols> table,
    List<InsertDto<T>> values, {
    required List<ColumnRef<dynamic>> conflictColumns,
    required List<ColumnRef<dynamic>> updateColumns,
  }) async {
    _ensureWritable();
    if (values.isEmpty) return [];
    if (conflictColumns.isEmpty) {
      throw ArgumentError('conflictColumns must not be empty');
    }
    final prepared = _prepareRows(table, values);
    final columns = _unionColumns(prepared);
    for (final column in [...conflictColumns, ...updateColumns]) {
      if (!columns.contains(column.name)) {
        throw StateError(
          'Column "${column.name}" is not part of the upsert insert values.',
        );
      }
    }
    if (columns.isEmpty) {
      throw StateError('Upsert requires at least one insert column.');
    }
    final conflictSql = conflictColumns
        .map((c) => dialect.quote(c.name))
        .join(', ');
    final updateSql = updateColumns.isEmpty
        ? 'DO NOTHING'
        : 'DO UPDATE SET ${updateColumns.map((c) {
            final q = dialect.quote(c.name);
            return '$q = EXCLUDED.$q';
          }).join(', ')}';
    final result = await _insertChunks(
      table,
      prepared,
      columns,
      requestedBatch: 500,
      returning: true,
      onConflictClause: 'ON CONFLICT ($conflictSql) $updateSql',
    );
    _recordWrite(table);
    return result;
  }

  Future<List<T>> _insertChunks<T, C extends DbTable<T, C, Cols>, Cols>(
    DbTable<T, C, Cols> table,
    List<Map<String, Object?>> prepared,
    List<String> columns, {
    required int requestedBatch,
    required bool returning,
    String? onConflictClause,
  }) async {
    final limit = _chunkSize(columns.length, requestedBatch);
    final resolved = [for (final name in columns) table.columnByName(name)!];
    final target = dialect.qualifiedTable(table.name, table.schema);
    final columnsSql = columns.map(dialect.quote).join(', ');
    final suffix = onConflictClause == null ? '' : ' $onConflictClause';
    final result = <T>[];
    for (var start = 0; start < prepared.length; start += limit) {
      final end = start + limit > prepared.length
          ? prepared.length
          : start + limit;
      final writer = _writer();
      final valuesSql = <String>[];
      for (var rowIndex = start; rowIndex < end; rowIndex++) {
        final row = prepared[rowIndex];
        final placeholders = [
          for (final column in resolved)
            writer.addParameter(
              column.encodeValue(row[column.name]),
              type: column.sqlType.driverType,
            ),
        ];
        valuesSql.add('(${placeholders.join(', ')})');
      }
      writer.write(
        'INSERT INTO $target ($columnsSql) VALUES ${valuesSql.join(', ')}$suffix'
        '${returning ? ' ${_returningSql(table)}' : ''}',
      );
      if (!returning) {
        await _execute(writer);
        for (var rowIndex = start; rowIndex < end; rowIndex++) {
          result.add(table.fromRow(prepared[rowIndex]));
        }
      } else {
        final rows = await _query(writer);
        result.addAll([for (final row in rows) table.fromRow(row)]);
      }
    }
    return result;
  }

  List<Map<String, Object?>> _prepareRows(
    DbTable<dynamic, dynamic, dynamic> table,
    List<InsertDto<dynamic>> values,
  ) => [
    for (final value in values)
      () {
        final row = Map<String, Object?>.from(value.toRow());
        _applyInsertDefaults(table, row);
        for (final key in row.keys) {
          if (table.columnByName(key) == null) {
            throw StateError('Unknown column "$key" on table "${table.name}".');
          }
        }
        return row;
      }(),
  ];

  List<String> _unionColumns(List<Map<String, Object?>> rows) {
    final columns = <String>[];
    final seen = <String>{};
    for (final row in rows) {
      for (final key in row.keys) {
        if (seen.add(key)) columns.add(key);
      }
    }
    return columns;
  }

  int _chunkSize(int columnCount, int requested) {
    final byBudget = columnCount == 0 ? requested : 60000 ~/ columnCount;
    final limit = byBudget < requested ? byBudget : requested;
    return limit < 1 ? 1 : limit;
  }

  String previewSql(QuerySpec<dynamic> query) {
    final writer = _writer(tableAliases: query.tableAliases);
    query.writeSelectSql(writer, dialect);
    return writer.toString();
  }

  /// SQL plus bind parameters, with hidden-column parameters redacted.
  ({String sql, List<Object?> parameters}) preview(
    QuerySpec<dynamic> query, {
    bool redactHidden = true,
  }) {
    final writer = _writer(tableAliases: query.tableAliases);
    query.writeSelectSql(writer, dialect);
    final parameters = writer.parameters;
    final hidden = writer.parameterHidden;
    return (
      sql: writer.toString(),
      parameters: [
        for (var i = 0; i < parameters.length; i++)
          if (redactHidden && i < hidden.length && hidden[i])
            '***'
          else
            parameters[i],
      ],
    );
  }

  /// Runs `EXPLAIN` for [query] and returns the plan text.
  Future<String> explainQuery(
    QuerySpec<dynamic> query, {
    bool analyze = false,
  }) async {
    final writer = _writer(tableAliases: query.tableAliases);
    query.writeSelectSql(writer, dialect);
    final prefix = analyze
        ? 'EXPLAIN (ANALYZE, FORMAT TEXT)'
        : 'EXPLAIN (FORMAT TEXT)';
    final rows = await executor.query(
      '$prefix ${writer.toString()}',
      writer.parameters,
      writer.parameterTypes,
    );
    return [for (final row in rows) '${row.values.first ?? ''}'].join('\n');
  }

  SqlWriter _writer({Map<String, String> tableAliases = const {}}) => SqlWriter(
    quote: dialect.quote,
    placeholder: dialect.placeholder,
    rootAlias: 't0',
    tableAliases: tableAliases,
    dialect: dialect,
  );

  void _applyInsertDefaults(
    DbTable<dynamic, dynamic, dynamic> table,
    Map<String, Object?> row,
  ) {
    for (final column in table.columns) {
      if (row.containsKey(column.name) && row[column.name] != null) continue;
      if (column.primaryKey) {
        final strategy =
            column.idStrategy ??
            (column.autoIncrement
                ? IdStrategy.autoIncrement
                : IdStrategy.snowflake);
        switch (strategy) {
          case IdStrategy.snowflake:
            row[column.name] = orm.snowflake.next();
          case IdStrategy.uuid:
            row[column.name] = _uuid.v4();
          case IdStrategy.autoIncrement:
            row.remove(column.name);
          case IdStrategy.assigned:
            if (row[column.name] == null) {
              throw StateError(
                'Primary key "${column.name}" requires an assigned value.',
              );
            }
        }
        continue;
      }
      if (column.createdAt || column.updatedAt) {
        row[column.name] = _now();
      } else if (column.version) {
        row[column.name] = 0;
      } else if (column.defaultValue != null) {
        row[column.name] = column.defaultValue;
      }
    }
  }

  String _returningSql(DbTable<dynamic, dynamic, dynamic> table) {
    final columns = table.columns
        .map((column) {
          final quoted = dialect.quote(column.name);
          return identical(column.sqlType, SqlType.inet)
              ? 'host($quoted) AS $quoted'
              : quoted;
        })
        .join(', ');
    return 'RETURNING $columns';
  }

  DateTime _now() => DateTime.now().toUtc();
}
