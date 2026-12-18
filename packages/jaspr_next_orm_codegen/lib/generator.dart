import 'dart:async';
import 'dart:convert';

import 'package:analyzer/dart/constant/value.dart' show DartObject;
import 'package:analyzer/dart/element/element.dart';
import 'package:analyzer/dart/element/nullability_suffix.dart';
import 'package:analyzer/dart/element/type.dart';
import 'package:build/build.dart';
import 'package:jaspr_next_orm/orm.dart'
    show
        Column,
        ColumnType,
        CreatedAt,
        DeletedAt,
        Enumerated,
        EnumType,
        Hidden,
        Id,
        IdStrategy,
        ManyToMany,
        ManyToOne,
        OneToMany,
        OneToOne,
        RelationKind,
        SnowflakeId,
        Table,
        UpdatedAt,
        VectorIndex,
        VectorIndexMethod,
        VectorMetric,
        Version;
import 'package:source_gen/source_gen.dart';

const _pkg = 'jaspr_next_orm';

typedef _F = ({
  String fieldName,
  String columnName,
  String dartType,
  String baseType,
  bool nullable,
  String sqlTypeExpression,
  bool primaryKey,
  IdStrategy? idStrategy,
  bool hidden,
  bool unique,
  bool createdAt,
  bool updatedAt,
  bool deletedAt,
  bool version,
  String? defaultValue,
  bool isEnum,
  int? dimensions,
  _VectorIndexInfo? vectorIndex,
});

final class _VectorIndexInfo {
  const _VectorIndexInfo({
    this.name,
    required this.metric,
    required this.method,
    required this.m,
    required this.efConstruction,
    required this.lists,
  });

  final String? name;
  final VectorMetric metric;
  final VectorIndexMethod method;
  final int m;
  final int efConstruction;
  final int lists;
}

const _simpleSqlTypes = {
  ColumnType.bigint: 'SqlType.bigint',
  ColumnType.integer: 'SqlType.integer',
  ColumnType.text: 'SqlType.text',
  ColumnType.boolean: 'SqlType.boolean',
  ColumnType.doublePrecision: 'SqlType.doublePrecision',
  ColumnType.timestamptz: 'SqlType.timestamptz',
  ColumnType.date: 'SqlType.date',
  ColumnType.uuid: 'SqlType.uuid',
  ColumnType.bytea: 'SqlType.bytea',
  ColumnType.jsonb: 'SqlType.jsonb',
  ColumnType.textArray: 'SqlType.textArray',
  ColumnType.bigintArray: 'SqlType.bigintArray',
  ColumnType.uuidArray: 'SqlType.uuidArray',
  ColumnType.inet: 'SqlType.inet',
  ColumnType.int4Range: 'SqlType.int4Range',
  ColumnType.timestamptzRange: 'SqlType.timestamptzRange',
  ColumnType.varchar: 'SqlType.varchar',
  ColumnType.numeric: 'SqlType.numeric',
};

const _baseSqlTypes = {
  'int': 'SqlType.bigint',
  'bool': 'SqlType.boolean',
  'double': 'SqlType.doublePrecision',
  'DateTime': 'SqlType.timestamptz',
  'Uint8List': 'SqlType.bytea',
};

/// Generates table metadata, typed columns, insert/patch DTOs and JSON helpers
/// for classes annotated with `@Table`.
final class OrmGenerator extends GeneratorForAnnotation<Table> {
  static TypeChecker _named(Type type) =>
      TypeChecker.typeNamed(type, inPackage: _pkg);
  static final _id = _named(Id);
  static final _snowflake = _named(SnowflakeId);
  static final _column = _named(Column);
  static final _enumerated = _named(Enumerated);
  static final _hidden = _named(Hidden);
  static final _created = _named(CreatedAt);
  static final _updated = _named(UpdatedAt);
  static final _deleted = _named(DeletedAt);
  static final _version = _named(Version);
  static final _table = _named(Table);
  static final _manyToOne = _named(ManyToOne);
  static final _oneToMany = _named(OneToMany);
  static final _oneToOne = _named(OneToOne);
  static final _manyToMany = _named(ManyToMany);
  static final _vectorIndex = _named(VectorIndex);

  @override
  FutureOr<String> generateForAnnotatedElement(
    Element element,
    ConstantReader annotation,
    BuildStep buildStep,
  ) {
    if (element is! ClassElement ||
        element.name == null ||
        element.name!.isEmpty) {
      throw InvalidGenerationSourceError(
        element is ClassElement
            ? '@Table class has no name.'
            : '@Table can only be used on classes.',
        element: element,
      );
    }
    final className = element.name!;
    final schema = annotation.peek('schema')?.stringValue ?? 'public';
    final fields = <_F>[
      for (final field in element.fields)
        if (!field.isStatic) ?_parseField(field, schema: schema),
    ];
    final relations = _parseRelations(element);
    if (fields.isEmpty) {
      throw InvalidGenerationSourceError(
        '@Table $className has no persisted fields.',
        element: element,
      );
    }
    final pks = fields.where((field) => field.primaryKey).toList();
    if (pks.isEmpty) {
      throw InvalidGenerationSourceError(
        '@Table $className needs at least one @Id field.',
        element: element,
      );
    }
    if (pks.length > 1) {
      for (final key in pks) {
        if (key.idStrategy != IdStrategy.assigned) {
          throw InvalidGenerationSourceError(
            'Composite primary key fields must use @Id(strategy: IdStrategy.assigned) ($className.${key.fieldName}).',
            element: element,
          );
        }
      }
    } else if (pks.single.idStrategy == IdStrategy.snowflake &&
        pks.single.baseType != 'int') {
      throw InvalidGenerationSourceError(
        'Snowflake ids require an int field ($className.${pks.single.fieldName}).',
        element: element,
      );
    }
    return _generate(
      className: className,
      tableName: annotation.peek('name')?.stringValue ?? _snakeCase(className),
      schema: schema,
      gateway: annotation.peek('gateway')?.stringValue ?? _pluralize(className),
      fields: fields,
      relations: relations,
      sourceElement: element,
    );
  }

  _F? _parseField(FieldElement field, {required String schema}) {
    final idObject = _id.firstAnnotationOfExact(field);
    final snowflakeObject = _snowflake.firstAnnotationOfExact(field);
    final columnObject = _column.firstAnnotationOfExact(field);
    final enumeratedObject = _enumerated.firstAnnotationOfExact(field);
    final hiddenObject = _hidden.firstAnnotationOfExact(field);
    final createdObject = _created.firstAnnotationOfExact(field);
    final updatedObject = _updated.firstAnnotationOfExact(field);
    final deletedObject = _deleted.firstAnnotationOfExact(field);
    final versionObject = _version.firstAnnotationOfExact(field);
    final vectorIndexObject = _vectorIndex.firstAnnotationOfExact(field);
    if (idObject == null &&
        snowflakeObject == null &&
        columnObject == null &&
        enumeratedObject == null &&
        createdObject == null &&
        updatedObject == null &&
        deletedObject == null &&
        versionObject == null &&
        vectorIndexObject == null) {
      return null;
    }
    final fieldName = field.name;
    if (fieldName == null) return null;
    final columnReader = columnObject == null
        ? null
        : ConstantReader(columnObject);
    final type = field.type;
    final baseType = _baseType(type);
    final rawColumnType = _columnType(columnReader);
    final dimensions = columnReader?.peek('dimensions')?.intValue;
    final ColumnType? columnType;
    if (baseType == 'Vector') {
      if (rawColumnType != null && rawColumnType != ColumnType.vector) {
        throw InvalidGenerationSourceError(
          'Vector field "$fieldName" must use ColumnType.vector.',
          element: field,
        );
      }
      if (rawColumnType != ColumnType.vector) {
        throw InvalidGenerationSourceError(
          'Vector field "$fieldName" must declare @Column(type: ColumnType.vector, dimensions: n).',
          element: field,
        );
      }
      if (dimensions == null || dimensions <= 0) {
        throw InvalidGenerationSourceError(
          'Vector field "$fieldName" requires a positive dimensions value.',
          element: field,
        );
      }
      if (dimensions > 16000) {
        throw InvalidGenerationSourceError(
          'Vector field "$fieldName" exceeds pgvector\'s 16000 dimension limit.',
          element: field,
        );
      }
      columnType = ColumnType.vector;
    } else {
      if (rawColumnType == ColumnType.vector) {
        throw InvalidGenerationSourceError(
          'ColumnType.vector field "$fieldName" must have Dart type Vector.',
          element: field,
        );
      }
      if (dimensions != null) {
        throw InvalidGenerationSourceError(
          'Column dimensions are only supported on Vector fields ("$fieldName").',
          element: field,
        );
      }
      columnType = rawColumnType;
    }
    final vectorIndex = vectorIndexObject == null
        ? null
        : _parseVectorIndex(
            ConstantReader(vectorIndexObject),
            field: field,
            fieldName: fieldName,
            isVector: baseType == 'Vector',
            dimensions: dimensions,
          );
    if (versionObject != null && baseType != 'int') {
      throw InvalidGenerationSourceError(
        '@Version field "${field.name}" must be int.',
        element: field,
      );
    }
    final enumElement = type.element is EnumElement
        ? type.element as EnumElement
        : null;
    EnumType? enumeratedType;
    String? enumTypeName;
    if (enumeratedObject != null) {
      if (enumElement == null) {
        throw InvalidGenerationSourceError(
          '@Enumerated field "${field.name}" must have an enum type.',
          element: field,
        );
      }
      final reader = ConstantReader(enumeratedObject);
      final index = _enumIndex(reader, 'type') ?? EnumType.name.index;
      enumeratedType = index >= 0 && index < EnumType.values.length
          ? EnumType.values[index]
          : EnumType.name;
      final customName = reader.peek('name')?.stringValue;
      enumTypeName = customName == null || customName.isEmpty
          ? _snakeCase(enumElement.name!)
          : customName;
    }
    final primaryKey = idObject != null || snowflakeObject != null;
    final IdStrategy? strategy = !primaryKey
        ? null
        : snowflakeObject != null
        ? IdStrategy.snowflake
        : IdStrategy.values[_enumIndex(ConstantReader(idObject!), 'strategy') ??
              IdStrategy.snowflake.index];
    return (
      fieldName: fieldName,
      columnName:
          columnReader?.peek('name')?.stringValue ?? _snakeCase(fieldName),
      dartType: type.getDisplayString(),
      baseType: baseType,
      nullable: type.nullabilitySuffix == NullabilitySuffix.question,
      sqlTypeExpression: _sqlTypeExpression(
        type: type,
        columnReader: columnReader,
        columnType: columnType,
        baseType: baseType,
        schema: schema,
        enumeratedType: enumeratedType,
        enumTypeName: enumTypeName,
      ),
      primaryKey: primaryKey,
      idStrategy: strategy,
      hidden: hiddenObject != null,
      unique: columnReader?.peek('unique')?.boolValue ?? false,
      createdAt: createdObject != null,
      updatedAt: updatedObject != null,
      deletedAt: deletedObject != null,
      version: versionObject != null,
      defaultValue: _defaultLiteral(columnReader),
      isEnum: type.element is EnumElement,
      dimensions: dimensions,
      vectorIndex: vectorIndex,
    );
  }

  _VectorIndexInfo _parseVectorIndex(
    ConstantReader reader, {
    required FieldElement field,
    required String fieldName,
    required bool isVector,
    required int? dimensions,
  }) {
    if (!isVector) {
      throw InvalidGenerationSourceError(
        '@VectorIndex can only be used on a Vector column ("$fieldName").',
        element: field,
      );
    }
    final rawName = reader.peek('name')?.stringValue;
    final name = rawName == null || rawName.isEmpty ? null : rawName;
    final metricIndex = _enumIndex(reader, 'metric');
    final metric =
        metricIndex != null &&
            metricIndex >= 0 &&
            metricIndex < VectorMetric.values.length
        ? VectorMetric.values[metricIndex]
        : VectorMetric.l2;
    final methodIndex = _enumIndex(reader, 'method');
    final method =
        methodIndex != null &&
            methodIndex >= 0 &&
            methodIndex < VectorIndexMethod.values.length
        ? VectorIndexMethod.values[methodIndex]
        : VectorIndexMethod.hnsw;
    final m = reader.peek('m')?.intValue;
    final efConstruction = reader.peek('efConstruction')?.intValue;
    final lists = reader.peek('lists')?.intValue;
    if (method == VectorIndexMethod.hnsw && lists != null) {
      throw InvalidGenerationSourceError(
        '@VectorIndex on "$fieldName": lists is only valid for IVFFlat.',
        element: field,
      );
    }
    if (method == VectorIndexMethod.ivfflat &&
        (m != null || efConstruction != null)) {
      throw InvalidGenerationSourceError(
        '@VectorIndex on "$fieldName": m/efConstruction are only valid for HNSW.',
        element: field,
      );
    }
    if (dimensions != null && dimensions > 2000) {
      throw InvalidGenerationSourceError(
        '@VectorIndex on "$fieldName": pgvector supports at most 2000 '
        'dimensions for vector HNSW/IVFFlat indexes (got $dimensions).',
        element: field,
      );
    }
    final resolvedM = m ?? 16;
    final resolvedEf = efConstruction ?? 64;
    final resolvedLists = lists ?? 100;
    if (resolvedM <= 0 || resolvedEf <= 0 || resolvedLists <= 0) {
      throw InvalidGenerationSourceError(
        '@VectorIndex on "$fieldName": index options must be positive.',
        element: field,
      );
    }
    return _VectorIndexInfo(
      name: name,
      metric: metric,
      method: method,
      m: resolvedM,
      efConstruction: resolvedEf,
      lists: resolvedLists,
    );
  }

  List<_Rel> _parseRelations(ClassElement element) {
    final result = <_Rel>[];
    for (final field in element.fields) {
      if (field.isStatic) continue;
      final rel = _parseRelationField(field);
      if (rel != null) result.add(rel);
    }
    return result;
  }

  _Rel? _parseRelationField(FieldElement field) {
    final fieldName = field.name;
    if (fieldName == null) return null;
    RelationKind? kind;
    DartObject? annotation;
    var object = _manyToOne.firstAnnotationOfExact(field);
    if (object != null) {
      kind = RelationKind.manyToOne;
      annotation = object;
    } else {
      object = _oneToMany.firstAnnotationOfExact(field);
      if (object != null) {
        kind = RelationKind.oneToMany;
        annotation = object;
      } else {
        object = _oneToOne.firstAnnotationOfExact(field);
        if (object != null) {
          kind = RelationKind.oneToOne;
          annotation = object;
        } else {
          object = _manyToMany.firstAnnotationOfExact(field);
          if (object != null) {
            kind = RelationKind.manyToMany;
            annotation = object;
          }
        }
      }
    }
    if (kind == null || annotation == null) return null;
    final reader = ConstantReader(annotation);
    final type = field.type;
    var isList = false;
    var targetType = type;
    if (type is InterfaceType &&
        type.element.name == 'List' &&
        type.typeArguments.length == 1) {
      isList = true;
      targetType = type.typeArguments.first;
    }
    final targetElement = targetType.element;
    if (targetElement is! ClassElement) {
      throw InvalidGenerationSourceError(
        'Relation field "$fieldName" must target a class.',
        element: field,
      );
    }
    final targetBase = _baseType(targetType);
    if ((kind == RelationKind.oneToMany || kind == RelationKind.manyToMany) &&
        !isList) {
      throw InvalidGenerationSourceError(
        '@${kind.name} field "$fieldName" must be a List<$targetBase>.',
        element: field,
      );
    }
    if ((kind == RelationKind.manyToOne || kind == RelationKind.oneToOne) &&
        isList) {
      throw InvalidGenerationSourceError(
        '@${kind.name} field "$fieldName" cannot be a list; use @OneToMany or @ManyToMany.',
        element: field,
      );
    }
    String? readString(String key) {
      final value = reader.peek(key);
      return value == null || value.isNull ? null : value.stringValue;
    }

    return _Rel(
      fieldName: fieldName,
      kind: kind,
      targetElement: targetElement,
      targetClassName: targetElement.name!,
      targetTypeName: targetBase,
      isList: isList,
      nullable: type.nullabilitySuffix == NullabilitySuffix.question,
      mappedBy: readString('mappedBy'),
      foreignKey: readString('foreignKey'),
      localKey: readString('localKey'),
      through: readString('through'),
      sourceColumn: readString('sourceColumn'),
      targetColumn: readString('targetColumn'),
    );
  }

  _ModelInfo _modelInfo(ClassElement element, Map<String, _ModelInfo> cache) {
    final className = element.name!;
    final existing = cache[className];
    if (existing != null) return existing;
    final annotation = _table.firstAnnotationOf(element);
    if (annotation == null) {
      throw InvalidGenerationSourceError(
        'Related class $className must be annotated with @Table.',
        element: element,
      );
    }
    final reader = ConstantReader(annotation);
    final schema = reader.peek('schema')?.stringValue ?? 'public';
    final columns = <_F>[
      for (final field in element.fields)
        if (!field.isStatic) ?_parseField(field, schema: schema),
    ];
    final info = _ModelInfo(
      element: element,
      className: className,
      tableName: reader.peek('name')?.stringValue ?? _snakeCase(className),
      schema: schema,
      gateway: reader.peek('gateway')?.stringValue ?? _pluralize(className),
      columns: columns,
      relations: _parseRelations(element),
    );
    cache[className] = info;
    return info;
  }

  _F _columnFor(_ModelInfo model, String columnName, String context) {
    final match = model.columns
        .where((field) => field.columnName == columnName)
        .firstOrNull;
    if (match == null) {
      throw InvalidGenerationSourceError(
        '$context: column "$columnName" was not found on ${model.className}.',
        element: model.element,
      );
    }
    return match;
  }

  String _primaryKeyColumn(_ModelInfo model, String context) {
    final keys = model.columns.where((field) => field.primaryKey).toList();
    if (keys.length != 1) {
      throw InvalidGenerationSourceError(
        '$context requires a single-column primary key on ${model.className}.',
        element: model.element,
      );
    }
    return keys.single.columnName;
  }

  String _mappedForeignKey(_ModelInfo target, String mappedBy, String context) {
    final relation = target.relations
        .where((rel) => rel.fieldName == mappedBy)
        .firstOrNull;
    if (relation == null) {
      throw InvalidGenerationSourceError(
        '$context: mappedBy "$mappedBy" was not found on ${target.className}.',
        element: target.element,
      );
    }
    return relation.foreignKey ?? '${_snakeCase(mappedBy)}_id';
  }

  _ResolvedRel _resolveRelation(
    _Rel rel,
    _ModelInfo source,
    Map<String, _ModelInfo> cache,
  ) {
    final target = _modelInfo(rel.targetElement, cache);
    final context = '@${rel.kind.name} ${source.className}.${rel.fieldName}';
    final bool isInverse;
    final bool isMany;
    final String sourceColumn;
    final String targetColumn;
    String? sourceFkField;
    String? targetFkField;
    String? through;
    String? throughSource;
    String? throughTarget;
    switch (rel.kind) {
      case RelationKind.manyToOne:
        final fk = rel.foreignKey ?? '${_snakeCase(rel.fieldName)}_id';
        sourceColumn = fk;
        targetColumn = rel.localKey ?? _primaryKeyColumn(target, context);
        sourceFkField = _columnFor(source, fk, context).fieldName;
        isInverse = false;
        isMany = false;
      case RelationKind.oneToMany:
        final fk =
            rel.foreignKey ??
            (rel.mappedBy != null
                ? _mappedForeignKey(target, rel.mappedBy!, context)
                : '${_snakeCase(source.className)}_id');
        sourceColumn = rel.localKey ?? _primaryKeyColumn(source, context);
        targetColumn = fk;
        targetFkField = _columnFor(target, fk, context).fieldName;
        isInverse = true;
        isMany = true;
      case RelationKind.oneToOne:
        if (rel.mappedBy != null) {
          final fk =
              rel.foreignKey ??
              _mappedForeignKey(target, rel.mappedBy!, context);
          sourceColumn = rel.localKey ?? _primaryKeyColumn(source, context);
          targetColumn = fk;
          targetFkField = _columnFor(target, fk, context).fieldName;
          isInverse = true;
        } else {
          final fk = rel.foreignKey ?? '${_snakeCase(rel.fieldName)}_id';
          sourceColumn = fk;
          targetColumn = rel.localKey ?? _primaryKeyColumn(target, context);
          sourceFkField = _columnFor(source, fk, context).fieldName;
          isInverse = false;
        }
        isMany = false;
      case RelationKind.manyToMany:
        if (rel.through == null || rel.through!.isEmpty) {
          throw InvalidGenerationSourceError(
            '$context requires through: "<join table>".',
            element: source.element,
          );
        }
        sourceColumn = _primaryKeyColumn(source, context);
        targetColumn = _primaryKeyColumn(target, context);
        through = rel.through;
        throughSource =
            rel.sourceColumn ?? '${_snakeCase(source.className)}_id';
        throughTarget =
            rel.targetColumn ?? '${_snakeCase(target.className)}_id';
        isInverse = true;
        isMany = true;
    }
    final sourceKeyField = _columnFor(source, sourceColumn, context).fieldName;
    final targetKeyField = _columnFor(target, targetColumn, context).fieldName;
    return _ResolvedRel(
      rel: rel,
      source: source,
      target: target,
      isInverse: isInverse,
      isMany: isMany,
      sourceColumn: sourceColumn,
      targetColumn: targetColumn,
      sourceKeyField: sourceKeyField,
      targetKeyField: targetKeyField,
      sourceFkField: sourceFkField,
      targetFkField: targetFkField,
      through: through,
      throughSourceColumn: throughSource,
      throughTargetColumn: throughTarget,
    );
  }

  String _construct(
    _ModelInfo model, {
    String? fieldName,
    String? replacement,
  }) {
    final args = <String>[
      for (final field in model.columns)
        '${field.fieldName}: ${field.fieldName == fieldName ? replacement : 'e.${field.fieldName}'}',
      for (final relation in model.relations)
        '${relation.fieldName}: ${relation.fieldName == fieldName ? replacement : 'e.${relation.fieldName}'}',
    ];
    return '${model.className}(${args.join(', ')})';
  }

  String _cap(String name) =>
      name.isEmpty ? name : '${name[0].toUpperCase()}${name.substring(1)}';

  String _generate({
    required String className,
    required String tableName,
    required String schema,
    required String gateway,
    required List<_F> fields,
    required List<_Rel> relations,
    required ClassElement sourceElement,
  }) {
    final cols = '\$${gateway}Columns';
    final table = '\$${gateway}Table';
    final source = _ModelInfo(
      element: sourceElement,
      className: className,
      tableName: tableName,
      schema: schema,
      gateway: gateway,
      columns: fields,
      relations: relations,
    );
    final cache = <String, _ModelInfo>{className: source};
    final resolved = [
      for (final relation in relations)
        _resolveRelation(relation, source, cache),
    ];

    final columnLines = fields
        .map((f) {
          final args = [
            "name: '${f.columnName}'",
            'sqlType: ${f.sqlTypeExpression}',
            "tableName: '$tableName'",
            "schema: '$schema'",
            'alias: alias',
            if (f.nullable) 'nullable: true',
            if (f.hidden) 'hidden: true',
            if (f.unique) 'unique: true',
            if (f.primaryKey) 'primaryKey: true',
            if (f.idStrategy == IdStrategy.autoIncrement) 'autoIncrement: true',
            if (f.version) 'version: true',
            if (f.createdAt) 'createdAt: true',
            if (f.updatedAt) 'updatedAt: true',
            if (f.deletedAt) 'deletedAt: true',
            if (f.defaultValue != null) 'defaultValue: ${f.defaultValue}',
            if (f.idStrategy != null)
              'idStrategy: IdStrategy.${f.idStrategy!.name}',
          ];
          return '    ${f.fieldName} = ColumnRef<${f.dartType}>(${args.join(', ')});';
        })
        .join('\n');

    final relationInits = <String>[];
    final relationDecls = <String>[];
    final relationHelpers = <String>[];
    for (final r in resolved) {
      final fieldName = r.rel.fieldName;
      final cap = _cap(fieldName);
      final targetClass = r.target.className;
      final targetCols = '\$${r.target.gateway}Columns';
      final attachHelper = '\$${className}Attach$cap';
      final attachExpr = r.isMany
          ? (r.rel.nullable
                ? 'value == null ? null : (value as List).cast<$targetClass>()'
                : '(value as List).cast<$targetClass>()')
          : 'value as $targetClass${r.rel.nullable ? '?' : ''}';
      relationHelpers.add(
        '$className $attachHelper($className e, Object? value) => '
        '${_construct(source, fieldName: fieldName, replacement: attachExpr)};',
      );
      String? setSourceHelper;
      if (r.sourceFkField != null) {
        final fkField = source.columns.firstWhere(
          (f) => f.fieldName == r.sourceFkField,
        );
        setSourceHelper = '\$${className}Set${cap}Source';
        relationHelpers.add(
          '$className $setSourceHelper($className e, Object? key) => '
          '${_construct(source, fieldName: fkField.fieldName, replacement: 'key as ${fkField.dartType}')};',
        );
      }
      String? setTargetHelper;
      if (r.targetFkField != null) {
        final fkField = r.target.columns.firstWhere(
          (f) => f.fieldName == r.targetFkField,
        );
        setTargetHelper = '\$${className}Set${cap}Target';
        relationHelpers.add(
          '$targetClass $setTargetHelper($targetClass e, Object? key) => '
          '${_construct(r.target, fieldName: fkField.fieldName, replacement: 'key as ${fkField.dartType}')};',
        );
      }
      relationDecls.add(
        '  late final RelationRef<$className, $targetClass, $targetCols> $fieldName;',
      );
      final args = [
        "name: '$fieldName'",
        'kind: RelationKind.${r.rel.kind.name}',
        'isInverse: ${r.isInverse}',
        'isMany: ${r.isMany}',
        "sourceColumn: '${r.sourceColumn}'",
        "targetColumn: '${r.targetColumn}'",
        'sourceAlias: alias',
        "through: ${r.through == null ? 'null' : "'${r.through}'"}",
        "throughSourceColumn: ${r.throughSourceColumn == null ? 'null' : "'${r.throughSourceColumn}'"}",
        "throughTargetColumn: ${r.throughTargetColumn == null ? 'null' : "'${r.throughTargetColumn}'"}",
        'sourceTable: () => $gateway',
        'targetTable: () => ${r.target.gateway}',
        'childCols: () => ${r.target.gateway}.cols',
        'sourceValue: (e) => (e as $className).${r.sourceKeyField}',
        'targetValue: (e) => (e as $targetClass).${r.targetKeyField}',
        'readValue: (e) => (e as $className).$fieldName',
        'attachValue: (e, v) => $attachHelper(e as $className, v)',
        'setSourceForeignKey: ${setSourceHelper == null ? 'null' : '(e, k) => $setSourceHelper(e as $className, k)'}',
        'setTargetForeignKey: ${setTargetHelper == null ? 'null' : '(c, k) => $setTargetHelper(c as $targetClass, k)'}',
        'targetSave: (child, {bool cascade = false, Object? session}) async => '
            '${r.target.gateway}.save(child as $targetClass, cascade: cascade, session: session as dynamic)',
      ];
      relationInits.add(
        '    $fieldName = RelationRef<$className, $targetClass, $targetCols>(${args.join(', ')});',
      );
    }

    final fieldDecls = fields
        .map((f) => '  late final ColumnRef<${f.dartType}> ${f.fieldName};')
        .join('\n\n');
    final allRefs = fields.map((f) => '    ${f.fieldName},').join('\n');
    final fromRow = fields
        .map(
          (f) =>
              "    ${f.fieldName}: cols.${f.fieldName}.decode(row['${f.columnName}']),",
        )
        .join('\n');
    final pks = fields.where((f) => f.primaryKey).toList();
    final String find;
    if (pks.length == 1) {
      final pk = pks.single;
      find =
          '  Future<$className?> findByPk(${pk.dartType} id) =>\n'
          '      where((row) => row.${pk.fieldName}.eq(id)).firstOrNull();';
    } else {
      final record =
          '({${pks.map((f) => '${f.dartType} ${f.fieldName}').join(', ')}})';
      final predicate = pks
          .map((f) => 'row.${f.fieldName}.eq(key.${f.fieldName})')
          .join(' & ');
      find =
          '  Future<$className?> findByPk($record key) =>\n'
          '      where((row) => $predicate).firstOrNull();';
    }

    final insertArgs = fields
        .where(_isInsertable)
        .map((f) => '${f.fieldName}: e.${f.fieldName}')
        .join(', ');
    final patchArgs = fields
        .where(_isPatchable)
        .map((f) => '${f.fieldName}: Optional.set(e.${f.fieldName})')
        .join(', ');
    final pkValues = pks.map((f) => 'e.${f.fieldName}').join(', ');
    final insertOfName = '\$${className}InsertOf';
    final patchOfName = '\$${className}PatchOf';
    final pkValuesName = '\$${className}PkValues';
    final saveHelpers =
        '${className}Insert $insertOfName($className e) => ${className}Insert($insertArgs);\n'
        '${className}Patch $patchOfName($className e) => ${className}Patch($patchArgs);\n'
        'List<Object?> $pkValuesName($className e) => <Object?>[$pkValues];';

    final relationOverride = resolved.isEmpty
        ? ''
        : '''
  @override
  List<RelationRef<dynamic, dynamic, dynamic>> get relations => [
${resolved.map((r) => '    cols.${r.rel.fieldName},').join('\n')}
  ];
''';
    final indexEntries = <String>[];
    for (final field in fields) {
      final index = field.vectorIndex;
      if (index == null) continue;
      final name = index.name ?? '${tableName}_${field.columnName}_idx';
      indexEntries.add(
        '    IndexSpec('
        'name: ${_stringLiteral(name)}, '
        'column: ${_stringLiteral(field.columnName)}, '
        'method: VectorIndexMethod.${index.method.name}, '
        'metric: VectorMetric.${index.metric.name}, '
        'm: ${index.m}, '
        'efConstruction: ${index.efConstruction}, '
        'lists: ${index.lists}),',
      );
    }
    final indexOverride = indexEntries.isEmpty
        ? ''
        : '''
  @override
  List<IndexSpec> get indexes => [
${indexEntries.join('\n')}
  ];
''';

    final lazyMethods = resolved
        .map((r) {
          final cap = _cap(r.rel.fieldName);
          final targetClass = r.target.className;
          final ref = '$gateway.cols.${r.rel.fieldName}';
          if (r.isMany) {
            return '''  Future<List<$targetClass>> load$cap({OrmSession? session}) async {
    final rows = await (session ?? OrmSession.current).loadRelationMany(this, $ref);
    return rows.cast<$targetClass>();
  }''';
          }
          return '''  Future<$targetClass?> load$cap({OrmSession? session}) async =>
      (await (session ?? OrmSession.current).loadRelationOne(this, $ref)) as $targetClass?;''';
        })
        .join('\n\n');
    final lazyExtension = resolved.isEmpty
        ? ''
        : '''
extension \$${className}Relations on $className {
$lazyMethods
}

''';

    final b = StringBuffer()
      ..writeln('// ignore_for_file: non_constant_identifier_names')
      ..write('''
final class $cols {
  $cols({this.alias}) {
$columnLines
${relationInits.join('\n')}
  }

  final String? alias;

$fieldDecls
${relationDecls.isEmpty ? '' : '\n${relationDecls.join('\n\n')}\n'}
  List<ColumnRef<dynamic>> get all => [
$allRefs
  ];
}

final class $table extends DbTable<$className, $table, $cols> {
  $table({String? alias}) : this._($cols(alias: alias));

  $table._(this.cols)
    : super(
        name: '$tableName',
        schema: '$schema',
        alias: cols.alias,
        columns: cols.all,
      );

  @override
  final $cols cols;

  @override
  $table get self => this;

  @override
  $table as(String alias) => $table(alias: alias);
$relationOverride$indexOverride
$find

  Future<$className> save($className entity, {bool cascade = false, OrmSession? session}) =>
      (session ?? OrmSession.current).saveEntity<$className, $table, $cols>(
        this,
        entity,
        toInsert: $insertOfName,
        toPatch: $patchOfName,
        primaryKeyValues: $pkValuesName,
        cascade: cascade,
        session: session,
      );

  @override
  $className fromRow(Map<String, Object?> row) => $className(
$fromRow
  );
}

final $gateway = $table();

${saveHelpers.trim()}

${relationHelpers.join('\n')}

$lazyExtension''');
    _writeInsert(b, className, fields.where(_isInsertable).toList());
    _writePatch(b, className, fields.where(_isPatchable).toList());
    _writeJson(b, className, fields);
    return b.toString();
  }

  void _writeInsert(StringBuffer b, String className, List<_F> fields) {
    final params = fields
        .map(
          (f) =>
              '    ${!f.nullable && f.defaultValue == null ? 'required ' : ''}this.${f.fieldName},',
        )
        .join('\n');
    final decls = fields
        .map((f) => '  final ${f.dartType} ${f.fieldName};')
        .join('\n');
    final rows = fields
        .map(
          (f) => f.nullable
              ? "    if (${f.fieldName} != null) '${f.columnName}': ${f.fieldName},"
              : "    '${f.columnName}': ${f.fieldName},",
        )
        .join('\n');
    b.write('''
final class ${className}Insert implements InsertDto<$className> {
  const ${className}Insert({
$params
  });

$decls

  @override
  Map<String, Object?> toRow() => {
$rows
  };
}

''');
  }

  void _writePatch(StringBuffer b, String className, List<_F> fields) {
    final params = fields.map((f) => '    this.${f.fieldName},').join('\n');
    final decls = fields
        .map((f) => '  final Optional<${f.dartType}>? ${f.fieldName};')
        .join('\n');
    final body = fields
        .map((f) {
          final n = f.fieldName;
          return '    if ($n != null) {\n'
              "      row['${f.columnName}'] = $n!.isNull ? null : $n!.value;\n"
              '    }';
        })
        .join('\n');
    b.write('''
final class ${className}Patch implements PatchDto<$className> {
  const ${className}Patch({
$params
  });

$decls

  @override
  Map<String, Object?> toRow() {
    final row = <String, Object?>{};
$body
    return row;
  }
}

''');
  }

  void _writeJson(StringBuffer b, String className, List<_F> fields) {
    final entries = fields
        .where((f) => !f.hidden)
        .map((f) {
          final entry = "'${f.columnName}': ${_jsonValue(f)},";
          return f.nullable
              ? '      if (${f.fieldName} != null) $entry'
              : '      $entry';
        })
        .join('\n');
    b.write('''
extension ${className}OrmJson on $className {
  Map<String, Object?> toJson() {
    return <String, Object?>{
$entries
    };
  }
}

''');
  }

  String _jsonValue(_F field) {
    final access = field.fieldName;
    final String conversion;
    if (field.primaryKey && field.idStrategy == IdStrategy.snowflake) {
      conversion = 'toString()';
    } else if (field.baseType == 'DateTime') {
      conversion = 'toUtc().toIso8601String()';
    } else if (field.baseType == 'Decimal' ||
        field.baseType.startsWith('Range<')) {
      conversion = 'toString()';
    } else if (field.baseType == 'Vector') {
      conversion = 'toJson()';
    } else if (field.isEnum) {
      conversion = 'name';
    } else {
      return access;
    }
    return field.nullable ? '$access!.$conversion' : '$access.$conversion';
  }

  bool _isInsertable(_F f) =>
      !(f.primaryKey && f.idStrategy != IdStrategy.assigned) &&
      !(f.createdAt || f.updatedAt || f.deletedAt || f.version);

  bool _isPatchable(_F f) =>
      !f.primaryKey &&
      !(f.createdAt || f.updatedAt || f.deletedAt || f.version);

  int? _enumIndex(ConstantReader reader, String field) {
    final value = reader.peek(field)?.objectValue;
    return value?.getField('index')?.toIntValue();
  }

  ColumnType? _columnType(ConstantReader? reader) {
    final index = reader == null ? null : _enumIndex(reader, 'type');
    return index == null || index < 0 || index >= ColumnType.values.length
        ? null
        : ColumnType.values[index];
  }

  String _sqlTypeExpression({
    required DartType type,
    required ConstantReader? columnReader,
    required ColumnType? columnType,
    required String baseType,
    required String schema,
    required EnumType? enumeratedType,
    required String? enumTypeName,
  }) {
    final length = columnReader?.peek('length')?.intValue;
    final precision = columnReader?.peek('precision')?.intValue ?? 18;
    final scale = columnReader?.peek('scale')?.intValue ?? 6;
    if (columnType != null) {
      return switch (columnType) {
        ColumnType.varchar => 'SqlType.varchar(${length ?? 255})',
        ColumnType.numeric => 'SqlType.numeric($precision, $scale)',
        ColumnType.vector =>
          'SqlType.vector(${columnReader?.peek('dimensions')?.intValue})',
        _ => _simpleSqlTypes[columnType]!,
      };
    }
    if (type.element is EnumElement) {
      if (enumeratedType == EnumType.native) {
        final enumElement = type.element as EnumElement;
        final values = [
          for (final constant in enumElement.constants) constant.name!,
        ];
        final typeName = enumTypeName ?? _snakeCase(enumElement.name!);
        final valuesLiteral = values.map(_stringLiteral).join(', ');
        return 'SqlType.enumNative<$baseType>(const NativeEnumType('
            '${_stringLiteral(typeName)}, ${_stringLiteral(schema)}, '
            '[$valuesLiteral]), '
            '(v) => v.name, (s) => $baseType.values.byName(s))';
      }
      return 'SqlType.enumText<$baseType>((v) => v.name, (s) => $baseType.values.byName(s))';
    }
    if (baseType == 'String') {
      return length == null ? 'SqlType.text' : 'SqlType.varchar($length)';
    }
    if (baseType == 'Decimal') return 'SqlType.numeric($precision, $scale)';
    return _baseSqlTypes[baseType] ?? 'SqlType.text';
  }

  String? _defaultLiteral(ConstantReader? reader) {
    final value = reader?.peek('defaultValue');
    if (value == null || value.isNull) return null;
    if (value.isString) return jsonEncode(value.stringValue);
    if (value.isBool) return value.boolValue.toString();
    if (value.isInt) return value.intValue.toString();
    if (value.isDouble) return value.doubleValue.toString();
    return null;
  }

  String _stringLiteral(String value) =>
      "'${value.replaceAll(r'\', r'\\').replaceAll("'", r"\'")}'";

  String _baseType(DartType type) =>
      type.getDisplayString().replaceFirst(RegExp(r'\?$'), '');

  String _snakeCase(String input) => [
    for (var i = 0; i < input.length; i++)
      if (i != 0 &&
          input[i].toUpperCase() == input[i] &&
          input[i].toLowerCase() != input[i])
        '_${input[i].toLowerCase()}'
      else
        input[i].toLowerCase(),
  ].join();

  String _pluralize(String input) {
    if (input.endsWith('y') &&
        input.length > 1 &&
        !'aeiou'.contains(input[input.length - 2].toLowerCase())) {
      return '${input.substring(0, input.length - 1)}ies';
    }
    return RegExp(r'(s|x|z|ch|sh)$').hasMatch(input)
        ? '${input}es'
        : '${input}s';
  }
}

final class _Rel {
  _Rel({
    required this.fieldName,
    required this.kind,
    required this.targetElement,
    required this.targetClassName,
    required this.targetTypeName,
    required this.isList,
    required this.nullable,
    required this.mappedBy,
    required this.foreignKey,
    required this.localKey,
    required this.through,
    required this.sourceColumn,
    required this.targetColumn,
  });

  final String fieldName;
  final RelationKind kind;
  final ClassElement targetElement;
  final String targetClassName;
  final String targetTypeName;
  final bool isList;
  final bool nullable;
  final String? mappedBy;
  final String? foreignKey;
  final String? localKey;
  final String? through;
  final String? sourceColumn;
  final String? targetColumn;
}

final class _ModelInfo {
  _ModelInfo({
    required this.element,
    required this.className,
    required this.tableName,
    required this.schema,
    required this.gateway,
    required this.columns,
    required this.relations,
  });

  final ClassElement element;
  final String className;
  final String tableName;
  final String schema;
  final String gateway;
  final List<_F> columns;
  final List<_Rel> relations;
}

final class _ResolvedRel {
  _ResolvedRel({
    required this.rel,
    required this.source,
    required this.target,
    required this.isInverse,
    required this.isMany,
    required this.sourceColumn,
    required this.targetColumn,
    required this.sourceKeyField,
    required this.targetKeyField,
    required this.sourceFkField,
    required this.targetFkField,
    required this.through,
    required this.throughSourceColumn,
    required this.throughTargetColumn,
  });

  final _Rel rel;
  final _ModelInfo source;
  final _ModelInfo target;
  final bool isInverse;
  final bool isMany;
  final String sourceColumn;
  final String targetColumn;
  final String sourceKeyField;
  final String targetKeyField;
  final String? sourceFkField;
  final String? targetFkField;
  final String? through;
  final String? throughSourceColumn;
  final String? throughTargetColumn;
}
