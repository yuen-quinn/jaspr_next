import 'package:jaspr_next_orm/orm.dart';

part 'document.g.dart';

@Table('documents')
class Document {
  const Document({
    required this.id,
    required this.title,
    required this.embedding,
    this.secondary,
  });

  @Id()
  final int id;

  @Column(length: 100)
  final String title;

  @Column(type: ColumnType.vector, dimensions: 3)
  @VectorIndex(metric: VectorMetric.cosine)
  final Vector embedding;

  @Column.vector(dimensions: 2)
  @VectorIndex(
    name: 'documents_secondary_ivfflat_idx',
    metric: VectorMetric.l2,
    method: VectorIndexMethod.ivfflat,
    lists: 1,
  )
  final Vector? secondary;
}
