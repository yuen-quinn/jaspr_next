// GENERATED CODE - DO NOT MODIFY BY HAND
import 'dart:convert';
import 'package:jaspr_next_orm/jaspr_next_orm.dart';

final class Migration1797506492292 extends Migration {
  const Migration1797506492292() : super(1797506492292, name: 'schema');

  @override
  Future<void> up(MigrationContext ctx) async {
    await ctx.createTable(
      TableSchema.fromJson(
        jsonDecode(
              '{"name":"posts","schema":"public","columns":[{"name":"id","sql_type":"bigint","nullable":false,"primary_key":true,"unique":false,"auto_increment":false},{"name":"slug","sql_type":"varchar(200)","nullable":false,"primary_key":false,"unique":true,"auto_increment":false},{"name":"title","sql_type":"varchar(200)","nullable":false,"primary_key":false,"unique":false,"auto_increment":false},{"name":"summary","sql_type":"varchar(500)","nullable":false,"primary_key":false,"unique":false,"auto_increment":false},{"name":"body","sql_type":"text","nullable":false,"primary_key":false,"unique":false,"auto_increment":false},{"name":"created_at","sql_type":"timestamptz","nullable":false,"primary_key":false,"unique":false,"auto_increment":false}],"primary_key":["id"]}',
            )
            as Map<String, Object?>,
      ),
    );
    await ctx.createTable(
      TableSchema.fromJson(
        jsonDecode(
              '{"name":"todos","schema":"public","columns":[{"name":"id","sql_type":"bigint","nullable":false,"primary_key":true,"unique":false,"auto_increment":false},{"name":"title","sql_type":"varchar(300)","nullable":false,"primary_key":false,"unique":false,"auto_increment":false},{"name":"done","sql_type":"boolean","nullable":false,"primary_key":false,"unique":false,"auto_increment":false},{"name":"created_at","sql_type":"timestamptz","nullable":false,"primary_key":false,"unique":false,"auto_increment":false}],"primary_key":["id"]}',
            )
            as Map<String, Object?>,
      ),
    );
  }

  @override
  Future<void> down(MigrationContext ctx) async {
    await ctx.dropTable('todos', schema: 'public');
    await ctx.dropTable('posts', schema: 'public');
  }
}
