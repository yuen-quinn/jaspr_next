import 'package:jaspr_next_orm/jaspr_next_orm.dart';
import 'package:test/test.dart';

void main() {
  test('Snowflake ids are unique and increasing', () {
    final snowflake = Snowflake(const SnowflakeConfig(nodeId: 7));
    final ids = snowflake.nextBatch(1000);
    expect(ids.toSet().length, ids.length);
    for (var i = 1; i < ids.length; i++) {
      expect(ids[i], greaterThan(ids[i - 1]));
    }
  });

  test('Snowflake embeds the node id', () {
    final snowflake = Snowflake(const SnowflakeConfig(nodeId: 42));
    final id = snowflake.next();
    expect((id >> 12) & 0x3ff, 42);
  });

  test('Snowflake rejects invalid node ids', () {
    expect(
      () => Snowflake(const SnowflakeConfig(nodeId: 1024)),
      throwsArgumentError,
    );
  });
}
