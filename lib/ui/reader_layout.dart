import 'dart:math' as math;

// 한 번의 배치 계산을 판본 선택기, 본문, 번역 시작에서 함께 사용한다.
class ReaderLayout {
  const ReaderLayout._(
    this.visible,
    this.preferred,
    this.reason,
    this.translationIndex,
    this.compactHeight,
  );
  final List<int> visible;
  final int preferred, translationIndex;
  final String reason;
  final bool compactHeight;
  bool get reduced => visible.length < preferred;

  factory ReaderLayout.resolve({
    required double width,
    required double height,
    required double generalScale,
    required double original,
    required int preferred,
    required int count,
    required int tab,
    required int active,
    required List<int> recent,
  }) {
    assert(count > 0 && preferred >= 1 && preferred <= 4);
    final minimum = generalScale >= 1.5 || original >= 35
        ? 520
        : generalScale >= 1.3 || original >= 29
        ? 480
        : 440;
    final widthLimit = width < 880 ? 1 : math.max(2, (width / minimum).floor());
    final compact = height < 340 + generalScale * 94 + original * 3.3;
    // 작은 높이에서는 두 줄과 절 번호 공간을 먼저 확보하고 보조 조작을 접는다.
    final heightLimit = height < 192 + generalScale * 66 + original * 3.3
        ? 1
        : compact
        ? 2
        : 4;
    final limit = math.min(math.min(widthLimit, heightLimit), count);
    final n = math.min(preferred, limit);
    final selected = tab.clamp(0, count - 1);
    final order = <int>{
      if (n > 1) 0,
      selected,
      for (final i in recent)
        if (i > 0 && i < count) i,
      for (int i = 1; i < count; i++) i,
    };
    final visible = order.take(n).toList()..sort();
    final reason = n == preferred
        ? '선택한 배치를 사용합니다.'
        : n == count
        ? '열린 판본이 $count개입니다.'
        : heightLimit < widthLimit
        ? '본문 높이가 부족해 표시 수를 줄였습니다.'
        : '창 너비와 글자 크기에 맞춰 표시 수를 줄였습니다.';
    return ReaderLayout._(
      List.unmodifiable(visible),
      preferred,
      reason,
      visible.contains(active) ? active : selected,
      compact,
    );
  }
}
