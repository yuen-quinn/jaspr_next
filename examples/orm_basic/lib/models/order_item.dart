import 'package:next_jaspr_orm/orm.dart';

part 'order_item.g.dart';

@Table('order_items')
class OrderItem {
  const OrderItem({
    required this.orderId,
    required this.lineNo,
    required this.sku,
    required this.quantity,
  });

  @Id(strategy: IdStrategy.assigned)
  final int orderId;

  @Id(strategy: IdStrategy.assigned)
  final int lineNo;

  @Column(length: 64)
  final String sku;

  @Column()
  final int quantity;
}
