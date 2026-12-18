import 'dart:io';

/// How to react when the wall clock moves backwards.
enum ClockBackoff { wait, throwError }

/// Snowflake id generator configuration.
final class SnowflakeConfig {
  const SnowflakeConfig({
    this.nodeId = 0,
    this.epoch,
    this.clockBackoff = ClockBackoff.throwError,
  });

  final int nodeId;
  final DateTime? epoch;
  final ClockBackoff clockBackoff;

  int get epochMillis =>
      (epoch ?? DateTime.utc(2024, 1, 1)).millisecondsSinceEpoch;

  void validate() {
    if (nodeId < 0 || nodeId > 1023) {
      throw ArgumentError.value(nodeId, 'nodeId', 'must be between 0 and 1023');
    }
  }
}

/// 64-bit Snowflake ids: `0 | 41 bit timestamp(ms) | 10 bit node | 12 bit sequence`
final class Snowflake {
  Snowflake(this.config) : _lastTimestamp = -1, _sequence = 0 {
    config.validate();
  }

  final SnowflakeConfig config;
  int _lastTimestamp, _sequence;
  static const int _nodeBits = 10, _sequenceBits = 12;
  static const int _maxSequence = (1 << _sequenceBits) - 1;

  int _now() => DateTime.now().millisecondsSinceEpoch;

  int next() {
    var timestamp = _now();
    if (timestamp < _lastTimestamp) {
      if (config.clockBackoff == ClockBackoff.throwError) {
        throw StateError(
          'Clock moved backwards by ${_lastTimestamp - timestamp}ms.',
        );
      }
      while (timestamp < _lastTimestamp) {
        sleep(const Duration(milliseconds: 1));
        timestamp = _now();
      }
    }
    if (timestamp == _lastTimestamp) {
      _sequence = (_sequence + 1) & _maxSequence;
      if (_sequence == 0) {
        while (timestamp <= _lastTimestamp) {
          sleep(const Duration(milliseconds: 1));
          timestamp = _now();
        }
      }
    } else {
      _sequence = 0;
    }
    _lastTimestamp = timestamp;
    final sinceEpoch = timestamp - config.epochMillis;
    if (sinceEpoch < 0 || sinceEpoch >= (1 << 41)) {
      throw StateError('Snowflake timestamp is outside the 41-bit range.');
    }
    return (sinceEpoch << (_nodeBits + _sequenceBits)) |
        (config.nodeId << _sequenceBits) |
        _sequence;
  }

  List<int> nextBatch(int count) {
    if (count < 0) throw ArgumentError.value(count, 'count');
    return List<int>.generate(count, (_) => next(), growable: false);
  }
}
