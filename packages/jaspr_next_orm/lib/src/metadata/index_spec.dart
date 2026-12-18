import '../types/vector.dart';

/// Serializable description of a pgvector index.
final class IndexSpec {
  const IndexSpec({
    required this.name,
    required this.column,
    this.method = VectorIndexMethod.hnsw,
    this.metric = VectorMetric.l2,
    this.m = 16,
    this.efConstruction = 64,
    this.lists = 100,
  });

  factory IndexSpec.fromJson(Map<String, Object?> json) => IndexSpec(
    name: json['name'] as String,
    column: json['column'] as String,
    method: _methodFromName(json['method'] as String?),
    metric: _metricFromName(json['metric'] as String?),
    m: (json['m'] as num?)?.toInt() ?? 16,
    efConstruction: (json['ef_construction'] as num?)?.toInt() ?? 64,
    lists: (json['lists'] as num?)?.toInt() ?? 100,
  );

  final String name;
  final String column;
  final VectorIndexMethod method;
  final VectorMetric metric;
  final int m;
  final int efConstruction;
  final int lists;

  Map<String, Object?> toJson() => {
    'name': name,
    'column': column,
    'method': method.name,
    'metric': metric.name,
    'm': m,
    'ef_construction': efConstruction,
    'lists': lists,
  };

  @override
  bool operator ==(Object other) =>
      other is IndexSpec &&
      other.name == name &&
      other.column == column &&
      other.method == method &&
      other.metric == metric &&
      other.m == m &&
      other.efConstruction == efConstruction &&
      other.lists == lists;

  @override
  int get hashCode =>
      Object.hash(name, column, method, metric, m, efConstruction, lists);

  @override
  String toString() => 'IndexSpec($name on $column, ${method.name})';
}

VectorIndexMethod _methodFromName(String? name) {
  for (final method in VectorIndexMethod.values) {
    if (method.name == name) return method;
  }
  return VectorIndexMethod.hnsw;
}

VectorMetric _metricFromName(String? name) {
  for (final metric in VectorMetric.values) {
    if (metric.name == name) return metric;
  }
  return VectorMetric.l2;
}
