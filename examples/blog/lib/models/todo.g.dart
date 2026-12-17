// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'todo.dart';

// **************************************************************************
// OrmGenerator
// **************************************************************************

// ignore_for_file: non_constant_identifier_names
final class $TodosColumns {
  $TodosColumns({this.alias}) {
    id = ColumnRef<int>(
      name: 'id',
      sqlType: SqlType.bigint,
      tableName: 'todos',
      schema: 'public',
      alias: alias,
      primaryKey: true,
      idStrategy: IdStrategy.snowflake,
    );
    title = ColumnRef<String>(
      name: 'title',
      sqlType: SqlType.varchar(300),
      tableName: 'todos',
      schema: 'public',
      alias: alias,
    );
    done = ColumnRef<bool>(
      name: 'done',
      sqlType: SqlType.boolean,
      tableName: 'todos',
      schema: 'public',
      alias: alias,
    );
    createdAt = ColumnRef<DateTime>(
      name: 'created_at',
      sqlType: SqlType.timestamptz,
      tableName: 'todos',
      schema: 'public',
      alias: alias,
      createdAt: true,
    );
  }

  final String? alias;

  late final ColumnRef<int> id;

  late final ColumnRef<String> title;

  late final ColumnRef<bool> done;

  late final ColumnRef<DateTime> createdAt;

  List<ColumnRef<dynamic>> get all => [id, title, done, createdAt];
}

final class $TodosTable extends DbTable<Todo, $TodosTable, $TodosColumns> {
  $TodosTable({String? alias}) : this._($TodosColumns(alias: alias));

  $TodosTable._(this.cols)
    : super(
        name: 'todos',
        schema: 'public',
        alias: cols.alias,
        columns: cols.all,
      );

  @override
  final $TodosColumns cols;

  @override
  $TodosTable get self => this;

  @override
  $TodosTable as(String alias) => $TodosTable(alias: alias);

  Future<Todo?> findByPk(int id) => where((row) => row.id.eq(id)).firstOrNull();

  Future<Todo> save(Todo entity, {bool cascade = false, OrmSession? session}) =>
      (session ?? OrmSession.current)
          .saveEntity<Todo, $TodosTable, $TodosColumns>(
            this,
            entity,
            toInsert: $TodoInsertOf,
            toPatch: $TodoPatchOf,
            primaryKeyValues: $TodoPkValues,
            cascade: cascade,
            session: session,
          );

  @override
  Todo fromRow(Map<String, Object?> row) => Todo(
    id: cols.id.decode(row['id']),
    title: cols.title.decode(row['title']),
    done: cols.done.decode(row['done']),
    createdAt: cols.createdAt.decode(row['created_at']),
  );
}

final Todos = $TodosTable();

TodoInsert $TodoInsertOf(Todo e) => TodoInsert(title: e.title, done: e.done);
TodoPatch $TodoPatchOf(Todo e) =>
    TodoPatch(title: Optional.set(e.title), done: Optional.set(e.done));
List<Object?> $TodoPkValues(Todo e) => <Object?>[e.id];

final class TodoInsert implements InsertDto<Todo> {
  const TodoInsert({required this.title, required this.done});

  final String title;
  final bool done;

  @override
  Map<String, Object?> toRow() => {'title': title, 'done': done};
}

final class TodoPatch implements PatchDto<Todo> {
  const TodoPatch({this.title, this.done});

  final Optional<String>? title;
  final Optional<bool>? done;

  @override
  Map<String, Object?> toRow() {
    final row = <String, Object?>{};
    if (title != null) {
      row['title'] = title!.isNull ? null : title!.value;
    }
    if (done != null) {
      row['done'] = done!.isNull ? null : done!.value;
    }
    return row;
  }
}

extension TodoOrmJson on Todo {
  Map<String, Object?> toJson() {
    return <String, Object?>{
      'id': id.toString(),
      'title': title,
      'done': done,
      'created_at': createdAt.toUtc().toIso8601String(),
    };
  }
}
