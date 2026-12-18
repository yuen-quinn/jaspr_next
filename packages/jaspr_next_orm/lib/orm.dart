/// Authoring surface for entity files.
///
/// Entity files only need this import (plus their generated part):
///
/// ```dart
/// import 'package:jaspr_next_orm/orm.dart';
/// part 'user.g.dart';
/// ```
library;

export 'package:decimal/decimal.dart' show Decimal;
export 'package:postgres/postgres.dart'
    show Range, IntRange, DateTimeRange, Bounds, Bound;

export 'src/annotations/annotations.dart';
export 'src/metadata/column_ref.dart';
export 'src/metadata/db_table.dart';
export 'src/metadata/index_spec.dart';
export 'src/metadata/relation.dart';
export 'src/query/expression.dart';
export 'src/query/join_query.dart';
export 'src/query/query.dart';
export 'src/query/query_spec.dart';
export 'src/query/select_query.dart';
export 'src/query/subquery.dart';
export 'src/runtime/session.dart' show OrmSession;
export 'src/runtime/snowflake.dart'
    show Snowflake, SnowflakeConfig, ClockBackoff;
export 'src/schema/migration.dart';
export 'src/schema/schema.dart';
export 'src/types/optional.dart';
export 'src/types/sql_type.dart';
export 'src/types/vector.dart';
