// GENERATED CODE - DO NOT MODIFY BY HAND
import 'dart:convert';
import 'package:jaspr_next_orm/jaspr_next_orm.dart';

final class Migration1797477194718 extends Migration {
  const Migration1797477194718() : super(1797477194718, name: 'schema');

  @override
  Future<void> up(MigrationContext ctx) async {
    await ctx.createTable(
      TableSchema.fromJson(
        jsonDecode(
              "{\"name\":\"feature_records\",\"schema\":\"public\",\"columns\":[{\"name\":\"id\",\"sql_type\":\"bigint\",\"nullable\":false,\"primary_key\":true,\"unique\":false,\"auto_increment\":false},{\"name\":\"tags\",\"sql_type\":\"text[]\",\"nullable\":false,\"primary_key\":false,\"unique\":false,\"auto_increment\":false},{\"name\":\"scores\",\"sql_type\":\"bigint[]\",\"nullable\":false,\"primary_key\":false,\"unique\":false,\"auto_increment\":false},{\"name\":\"ip\",\"sql_type\":\"inet\",\"nullable\":false,\"primary_key\":false,\"unique\":false,\"auto_increment\":false},{\"name\":\"span\",\"sql_type\":\"int4range\",\"nullable\":false,\"primary_key\":false,\"unique\":false,\"auto_increment\":false},{\"name\":\"window\",\"sql_type\":\"tstzrange\",\"nullable\":false,\"primary_key\":false,\"unique\":false,\"auto_increment\":false},{\"name\":\"created_at\",\"sql_type\":\"timestamptz\",\"nullable\":false,\"primary_key\":false,\"unique\":false,\"auto_increment\":false}],\"primary_key\":[\"id\"]}",
            )
            as Map<String, Object?>,
      ),
    );
    await ctx.createTable(
      TableSchema.fromJson(
        jsonDecode(
              "{\"name\":\"order_items\",\"schema\":\"public\",\"columns\":[{\"name\":\"order_id\",\"sql_type\":\"bigint\",\"nullable\":false,\"primary_key\":true,\"unique\":false,\"auto_increment\":false},{\"name\":\"line_no\",\"sql_type\":\"bigint\",\"nullable\":false,\"primary_key\":true,\"unique\":false,\"auto_increment\":false},{\"name\":\"sku\",\"sql_type\":\"varchar(64)\",\"nullable\":false,\"primary_key\":false,\"unique\":false,\"auto_increment\":false},{\"name\":\"quantity\",\"sql_type\":\"bigint\",\"nullable\":false,\"primary_key\":false,\"unique\":false,\"auto_increment\":false}],\"primary_key\":[\"order_id\",\"line_no\"]}",
            )
            as Map<String, Object?>,
      ),
    );
    await ctx.createTable(
      TableSchema.fromJson(
        jsonDecode(
              "{\"name\":\"posts\",\"schema\":\"public\",\"columns\":[{\"name\":\"id\",\"sql_type\":\"bigint\",\"nullable\":false,\"primary_key\":true,\"unique\":false,\"auto_increment\":false},{\"name\":\"author_id\",\"sql_type\":\"bigint\",\"nullable\":false,\"primary_key\":false,\"unique\":false,\"auto_increment\":false},{\"name\":\"title\",\"sql_type\":\"varchar(200)\",\"nullable\":false,\"primary_key\":false,\"unique\":false,\"auto_increment\":false},{\"name\":\"published\",\"sql_type\":\"boolean\",\"nullable\":false,\"primary_key\":false,\"unique\":false,\"auto_increment\":false},{\"name\":\"views\",\"sql_type\":\"bigint\",\"nullable\":false,\"primary_key\":false,\"unique\":false,\"auto_increment\":false},{\"name\":\"created_at\",\"sql_type\":\"timestamptz\",\"nullable\":false,\"primary_key\":false,\"unique\":false,\"auto_increment\":false}],\"primary_key\":[\"id\"]}",
            )
            as Map<String, Object?>,
      ),
    );
    await ctx.createTable(
      TableSchema.fromJson(
        jsonDecode(
              "{\"name\":\"role_records\",\"schema\":\"public\",\"columns\":[{\"name\":\"id\",\"sql_type\":\"bigint\",\"nullable\":false,\"primary_key\":true,\"unique\":false,\"auto_increment\":false},{\"name\":\"name\",\"sql_type\":\"varchar(80)\",\"nullable\":false,\"primary_key\":false,\"unique\":false,\"auto_increment\":false},{\"name\":\"role\",\"sql_type\":\"text\",\"nullable\":false,\"primary_key\":false,\"unique\":false,\"auto_increment\":false}],\"primary_key\":[\"id\"]}",
            )
            as Map<String, Object?>,
      ),
    );
    await ctx.createTable(
      TableSchema.fromJson(
        jsonDecode(
              "{\"name\":\"users\",\"schema\":\"public\",\"columns\":[{\"name\":\"id\",\"sql_type\":\"bigint\",\"nullable\":false,\"primary_key\":true,\"unique\":false,\"auto_increment\":false},{\"name\":\"email\",\"sql_type\":\"varchar(320)\",\"nullable\":false,\"primary_key\":false,\"unique\":true,\"auto_increment\":false},{\"name\":\"password_hash\",\"sql_type\":\"varchar(255)\",\"nullable\":false,\"primary_key\":false,\"unique\":false,\"auto_increment\":false},{\"name\":\"display_name\",\"sql_type\":\"varchar(120)\",\"nullable\":false,\"primary_key\":false,\"unique\":false,\"auto_increment\":false},{\"name\":\"balance\",\"sql_type\":\"numeric(12,2)\",\"nullable\":false,\"primary_key\":false,\"unique\":false,\"auto_increment\":false},{\"name\":\"created_at\",\"sql_type\":\"timestamptz\",\"nullable\":false,\"primary_key\":false,\"unique\":false,\"auto_increment\":false},{\"name\":\"updated_at\",\"sql_type\":\"timestamptz\",\"nullable\":true,\"primary_key\":false,\"unique\":false,\"auto_increment\":false},{\"name\":\"deleted_at\",\"sql_type\":\"timestamptz\",\"nullable\":true,\"primary_key\":false,\"unique\":false,\"auto_increment\":false},{\"name\":\"version\",\"sql_type\":\"bigint\",\"nullable\":false,\"primary_key\":false,\"unique\":false,\"auto_increment\":false}],\"primary_key\":[\"id\"]}",
            )
            as Map<String, Object?>,
      ),
    );
  }

  @override
  Future<void> down(MigrationContext ctx) async {
    await ctx.dropTable('users', schema: 'public');
    await ctx.dropTable('role_records', schema: 'public');
    await ctx.dropTable('posts', schema: 'public');
    await ctx.dropTable('order_items', schema: 'public');
    await ctx.dropTable('feature_records', schema: 'public');
  }
}
