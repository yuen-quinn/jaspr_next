/// Distinguishes "field not provided" from "field explicitly set to null" in
/// generated patch DTOs.
sealed class Optional<T> {
  const Optional();
  const factory Optional.set(T value) = _SetOptional<T>;
  const factory Optional.nullValue() = _NullOptional<T>;

  bool get isNull;
  T get value;
  T? get valueOrNull => isNull ? null : value;
}

final class _SetOptional<T> extends Optional<T> {
  const _SetOptional(this.value);
  @override
  final T value;
  @override
  bool get isNull => false;
}

final class _NullOptional<T> extends Optional<T> {
  const _NullOptional();
  @override
  bool get isNull => true;
  @override
  T get value =>
      throw StateError('Optional.nullValue() does not carry a value.');
}
