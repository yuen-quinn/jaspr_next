// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'order_item.dart';

// **************************************************************************
// OrmGenerator
// **************************************************************************

// ignore_for_file: non_constant_identifier_names
final class $OrderItemsColumns {
  $OrderItemsColumns({this.alias}) {
    orderId = ColumnRef<int>(
      name: 'order_id',
      sqlType: SqlType.bigint,
      tableName: 'order_items',
      schema: 'public',
      alias: alias,
      primaryKey: true,
      idStrategy: IdStrategy.assigned,
    );
    lineNo = ColumnRef<int>(
      name: 'line_no',
      sqlType: SqlType.bigint,
      tableName: 'order_items',
      schema: 'public',
      alias: alias,
      primaryKey: true,
      idStrategy: IdStrategy.assigned,
    );
    sku = ColumnRef<String>(
      name: 'sku',
      sqlType: SqlType.varchar(64),
      tableName: 'order_items',
      schema: 'public',
      alias: alias,
    );
    quantity = ColumnRef<int>(
      name: 'quantity',
      sqlType: SqlType.bigint,
      tableName: 'order_items',
      schema: 'public',
      alias: alias,
    );
  }

  final String? alias;

  late final ColumnRef<int> orderId;

  late final ColumnRef<int> lineNo;

  late final ColumnRef<String> sku;

  late final ColumnRef<int> quantity;

  List<ColumnRef<dynamic>> get all => [orderId, lineNo, sku, quantity];
}

final class $OrderItemsTable
    extends DbTable<OrderItem, $OrderItemsTable, $OrderItemsColumns> {
  $OrderItemsTable({String? alias}) : this._($OrderItemsColumns(alias: alias));

  $OrderItemsTable._(this.cols)
    : super(
        name: 'order_items',
        schema: 'public',
        alias: cols.alias,
        columns: cols.all,
      );

  @override
  final $OrderItemsColumns cols;

  @override
  $OrderItemsTable get self => this;

  @override
  $OrderItemsTable as(String alias) => $OrderItemsTable(alias: alias);

  Future<OrderItem?> findByPk(({int orderId, int lineNo}) key) => where(
    (row) => row.orderId.eq(key.orderId) & row.lineNo.eq(key.lineNo),
  ).firstOrNull();

  Future<OrderItem> save(
    OrderItem entity, {
    bool cascade = false,
    OrmSession? session,
  }) => (session ?? OrmSession.current)
      .saveEntity<OrderItem, $OrderItemsTable, $OrderItemsColumns>(
        this,
        entity,
        toInsert: $OrderItemInsertOf,
        toPatch: $OrderItemPatchOf,
        primaryKeyValues: $OrderItemPkValues,
        cascade: cascade,
        session: session,
      );

  @override
  OrderItem fromRow(Map<String, Object?> row) => OrderItem(
    orderId: cols.orderId.decode(row['order_id']),
    lineNo: cols.lineNo.decode(row['line_no']),
    sku: cols.sku.decode(row['sku']),
    quantity: cols.quantity.decode(row['quantity']),
  );
}

final OrderItems = $OrderItemsTable();

OrderItemInsert $OrderItemInsertOf(OrderItem e) => OrderItemInsert(
  orderId: e.orderId,
  lineNo: e.lineNo,
  sku: e.sku,
  quantity: e.quantity,
);
OrderItemPatch $OrderItemPatchOf(OrderItem e) => OrderItemPatch(
  sku: Optional.set(e.sku),
  quantity: Optional.set(e.quantity),
);
List<Object?> $OrderItemPkValues(OrderItem e) => <Object?>[e.orderId, e.lineNo];

final class OrderItemInsert implements InsertDto<OrderItem> {
  const OrderItemInsert({
    required this.orderId,
    required this.lineNo,
    required this.sku,
    required this.quantity,
  });

  final int orderId;
  final int lineNo;
  final String sku;
  final int quantity;

  @override
  Map<String, Object?> toRow() => {
    'order_id': orderId,
    'line_no': lineNo,
    'sku': sku,
    'quantity': quantity,
  };
}

final class OrderItemPatch implements PatchDto<OrderItem> {
  const OrderItemPatch({this.sku, this.quantity});

  final Optional<String>? sku;
  final Optional<int>? quantity;

  @override
  Map<String, Object?> toRow() {
    final row = <String, Object?>{};
    if (sku != null) {
      row['sku'] = sku!.isNull ? null : sku!.value;
    }
    if (quantity != null) {
      row['quantity'] = quantity!.isNull ? null : quantity!.value;
    }
    return row;
  }
}

extension OrderItemOrmJson on OrderItem {
  Map<String, Object?> toJson() {
    return <String, Object?>{
      'order_id': orderId,
      'line_no': lineNo,
      'sku': sku,
      'quantity': quantity,
    };
  }
}
