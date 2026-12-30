import 'package:flutter/foundation.dart';

/// 한 필드를 한 줄로 취급한다. 같은 내용이라도 등록된 행 수를 보존한다.
@immutable
class GraphMeanings {
  static const limit = 3;
  final List<String> lines;
  final int remaining;

  const GraphMeanings._(this.lines, this.remaining);

  factory GraphMeanings(Iterable<String> ordered) {
    final lines = <String>[];
    var remaining = 0;
    for (final raw in ordered) {
      final value = raw.trim();
      if (value.isEmpty) continue;
      if (lines.length < limit) {
        lines.add(value);
      } else {
        remaining++;
      }
    }
    return GraphMeanings._(List.unmodifiable(lines), remaining);
  }

  @override
  bool operator ==(Object other) =>
      other is GraphMeanings &&
      remaining == other.remaining &&
      listEquals(lines, other.lines);

  @override
  int get hashCode => Object.hash(Object.hashAll(lines), remaining);
}
