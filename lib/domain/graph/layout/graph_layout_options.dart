import 'dart:ui';

/// 실제 화면 크기와 독립적인 graph layout coordinate 계산 옵션이다.
class GraphLayoutOptions {
  static const Size defaultLayoutSpaceSize = Size(800, 600);

  final Size layoutSpaceSize;

  const GraphLayoutOptions({this.layoutSpaceSize = defaultLayoutSpaceSize});
}

// 노드를 그릴 때와 관계선·배치의 경계를 계산할 때 동일한 지름을 사용한다.
abstract final class GraphNodeSize {
  static const center = 220.0;
  static const first = 112.0;
  static const second = 104.0;
}
