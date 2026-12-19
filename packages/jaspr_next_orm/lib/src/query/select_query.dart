import '../metadata/relation.dart';
import '../runtime/errors.dart';
import '../runtime/session.dart';
import 'expression.dart';
import 'query_spec.dart';

/// Shared state and terminal operations for single-table and joined queries.
abstract class SelectQuery<R> implements QuerySpec<R> {
  List<Expr<dynamic>>? projectionExpressions;
  R Function(List<Object?> values)? projectionMapper;
  Expr<bool>? whereExpr;
  final List<Order> orders = [];
  final List<Expr<dynamic>> groupByExpressions = [];
  Expr<bool>? havingExpr;
  int? limitCount;
  int? offsetCount;
  bool distinct = false;
  LockMode? lockMode;
  bool skipLocked = false;
  bool noWait = false;
  bool includeDeleted = false;
  bool onlyDeleted = false;
  bool allowAllMutation = false;
  bool hardDeleteMode = false;
  int? expectedVersion;
  final List<RelationSelection<dynamic>> includes = [];

  Future<List<R>> _fetchWithIncludes(OrmSession session) async {
    final rows = await session.fetch<R>(this);
    if (includes.isEmpty || rows.isEmpty) return rows;
    if (projectionExpressions != null) {
      throw StateError(
        'include() cannot be combined with select() projections.',
      );
    }
    final attached = await session.attachIncludes(rows, includes);
    return [for (final row in attached) row as R];
  }

  Future<List<R>> toList({OrmSession? session}) =>
      _fetchWithIncludes(session ?? OrmSession.current);

  Future<R?> firstOrNull({OrmSession? session}) async {
    final previousLimit = limitCount;
    limitCount = 1;
    try {
      final rows = await _fetchWithIncludes(session ?? OrmSession.current);
      return rows.firstOrNull;
    } finally {
      limitCount = previousLimit;
    }
  }

  Future<int> count({OrmSession? session}) =>
      (session ?? OrmSession.current).countQuery(this);

  /// Offset pagination (1-based [page]).
  ///
  /// Runs a `COUNT(*)` for the current filters, then fetches one page using
  /// [pageSize] as `LIMIT` and `(page - 1) * pageSize` as `OFFSET`. Any
  /// `limit(...)` / `offset(...)` on this query is ignored for the page fetch
  /// and restored afterwards. Combine with `orderBy(...)` for stable pages.
  Future<OffsetPage<R>> paginate({
    int page = 1,
    int pageSize = 20,
    OrmSession? session,
  }) async {
    if (page < 1) {
      throw ArgumentError.value(page, 'page', 'Must be at least 1.');
    }
    if (pageSize < 1) {
      throw ArgumentError.value(pageSize, 'pageSize', 'Must be at least 1.');
    }
    final resolved = session ?? OrmSession.current;
    final total = await resolved.countQuery(this);
    final offset = (page - 1) * pageSize;
    if (total == 0 || offset >= total) {
      return OffsetPage<R>(
        items: const [],
        page: page,
        pageSize: pageSize,
        total: total,
      );
    }
    final previousLimit = limitCount;
    final previousOffset = offsetCount;
    limitCount = pageSize;
    offsetCount = offset;
    try {
      final items = await _fetchWithIncludes(resolved);
      return OffsetPage<R>(
        items: items,
        page: page,
        pageSize: pageSize,
        total: total,
      );
    } finally {
      limitCount = previousLimit;
      offsetCount = previousOffset;
    }
  }

  String toSql({OrmSession? session}) =>
      (session ?? OrmSession.current).previewSql(this);

  /// SQL plus bind parameters (hidden columns redacted as `***`).
  ({String sql, List<Object?> parameters}) toSqlWithParams({
    OrmSession? session,
  }) => (session ?? OrmSession.current).preview(this);

  /// Runs `EXPLAIN` for this query and returns the plan as text.
  Future<String> explain({bool analyze = false, OrmSession? session}) =>
      (session ?? OrmSession.current).explainQuery(this, analyze: analyze);

  void writeTail(SqlWriter writer) {
    if (groupByExpressions.isNotEmpty) {
      writer.write(' GROUP BY ');
      _writeExprs(writer, groupByExpressions);
    }
    if (havingExpr != null) {
      writer.write(' HAVING ');
      havingExpr!.writeSql(writer);
    }
    if (orders.isNotEmpty) {
      writer.write(' ORDER BY ');
      var first = true;
      for (final order in orders) {
        if (!first) writer.write(', ');
        first = false;
        order.writeSql(writer);
      }
    }
    if (limitCount != null) writer.write(' LIMIT $limitCount');
    if (offsetCount != null) writer.write(' OFFSET $offsetCount');
    if (lockMode != null) {
      if (!writer.dialect.supportsRowLocks) {
        throw OrmUnsupportedFeature(
          '${writer.dialect.name} does not support SELECT ... '
          'FOR UPDATE/SHARE.',
        );
      }
      writer.write(
        lockMode == LockMode.forUpdate ? ' FOR UPDATE' : ' FOR SHARE',
      );
      if (skipLocked) writer.write(' SKIP LOCKED');
      if (noWait) writer.write(' NOWAIT');
    }
  }

  void copyStateFrom(SelectQuery other) {
    projectionExpressions = other.projectionExpressions;
    projectionMapper = other.projectionMapper as R Function(List<Object?>)?;
    whereExpr = other.whereExpr;
    orders.addAll(other.orders);
    groupByExpressions.addAll(other.groupByExpressions);
    havingExpr = other.havingExpr;
    limitCount = other.limitCount;
    offsetCount = other.offsetCount;
    distinct = other.distinct;
    lockMode = other.lockMode;
    skipLocked = other.skipLocked;
    noWait = other.noWait;
    includeDeleted = other.includeDeleted;
    onlyDeleted = other.onlyDeleted;
    allowAllMutation = other.allowAllMutation;
    hardDeleteMode = other.hardDeleteMode;
    expectedVersion = other.expectedVersion;
    includes.addAll(other.includes);
  }
}

/// One page of results returned by [SelectQuery.paginate].
final class OffsetPage<T> {
  const OffsetPage({
    required this.items,
    required this.page,
    required this.pageSize,
    required this.total,
  });

  /// Rows on this page.
  final List<T> items;

  /// 1-based page number.
  final int page;

  /// Requested page size.
  final int pageSize;

  /// Total matching rows across all pages.
  final int total;

  /// Total number of pages (`0` when [total] is `0`).
  int get totalPages => total == 0 ? 0 : (total + pageSize - 1) ~/ pageSize;

  /// Whether a later page exists.
  bool get hasNext => page < totalPages;

  /// Whether an earlier page exists.
  bool get hasPrevious => page > 1;
}

void _writeExprs(SqlWriter writer, List<Expr<dynamic>> expressions) {
  var first = true;
  for (final expression in expressions) {
    if (!first) writer.write(', ');
    first = false;
    expression.writeSql(writer);
  }
}

/// Chainable modifiers shared by single-table and joined queries.
extension SelectQueryModifiers<S extends SelectQuery> on S {
  S limit(int count) {
    if (count < 0) throw ArgumentError.value(count, 'count');
    limitCount = count;
    return this;
  }

  S offset(int count) {
    if (count < 0) throw ArgumentError.value(count, 'count');
    offsetCount = count;
    return this;
  }

  S distinctRows() {
    distinct = true;
    return this;
  }

  S forUpdate({bool skipLocked = false, bool noWait = false}) =>
      _lock(LockMode.forUpdate, skipLocked, noWait);

  S forShare({bool skipLocked = false, bool noWait = false}) =>
      _lock(LockMode.forShare, skipLocked, noWait);

  S _lock(LockMode mode, bool skip, bool wait) {
    lockMode = mode;
    skipLocked = skip;
    noWait = wait;
    return this;
  }

  S withDeleted() {
    includeDeleted = true;
    onlyDeleted = false;
    return this;
  }

  S onlyDeletedRows() {
    onlyDeleted = true;
    includeDeleted = false;
    return this;
  }

  S allowAllRows() {
    allowAllMutation = true;
    return this;
  }

  S allowAllUpdates() {
    allowAllMutation = true;
    return this;
  }

  S hardDelete() {
    hardDeleteMode = true;
    return this;
  }

  S hardDeleteRows() {
    hardDeleteMode = true;
    return this;
  }
}
