// 한 연결은 양방향으로 조회한다. 어느 쪽의 구간도 전체 조합으로 늘리지 않는다.
enum AlignmentKind {
  full('전체 대응'),
  partial('부분 대응'),
  absent('대응 없음');

  const AlignmentKind(this.title);
  final String title;
}

enum AlignmentAction {
  draft('임시 저장'),
  hold('보류'),
  confirm('확정'),
  prefer('사용자 우선'),
  keep('기존 유지'),
  disable('사용 중단'),
  delete('삭제'),
  restore('복구 초안');

  const AlignmentAction(this.title);
  final String title;
  bool get applies => this == confirm || this == prefer;
  bool get stops => this == disable || this == delete;
}

typedef SpanId = ({
  String edition,
  String book,
  String chapter,
  String verse,
  int occurrence,
});
typedef AlignmentSpan = ({
  SpanId id,
  String version,
  String parsing,
  int start,
  int end,
  int length,
  String reference,
  String fingerprint,
});
typedef AlignmentEdge = ({int left, int right});
typedef AlignmentStamp = ({String set, int generation});
typedef AlignmentHit = ({AlignmentSpan from, AlignmentSpan to, int order});
typedef BasicSpan = ({String ref, int start, int? end});
typedef BasicPair = ({BasicSpan a, BasicSpan b, String proof});

String spanRef(SpanId id) =>
    '${id.edition}.${id.book}.${id.chapter}.${id.verse}';
bool overlaps(AlignmentSpan a, AlignmentSpan b) =>
    a.id == b.id && a.start < b.end && b.start < a.end;
void requireAlignment(bool value, [String message = '장절 대응 구조 또는 이력 오류']) {
  if (!value) throw StateError(message);
}

class AlignmentData {
  final String leftEdition, rightEdition, reason, memo, absenceVersion;
  final AlignmentKind kind;
  final List<AlignmentSpan> left, right;
  final List<AlignmentEdge> edges;
  AlignmentData({
    required this.leftEdition,
    required this.rightEdition,
    required this.kind,
    required List<AlignmentSpan> left,
    required List<AlignmentSpan> right,
    required List<AlignmentEdge> edges,
    required this.reason,
    this.memo = '',
    this.absenceVersion = '',
  }) : left = List.unmodifiable(left),
       right = List.unmodifiable(right),
       edges = List.unmodifiable(edges);
  Iterable<AlignmentSpan> get spans => left.followedBy(right);
  void check() {
    requireAlignment(
      leftEdition.isNotEmpty &&
          rightEdition.isNotEmpty &&
          leftEdition != rightEdition,
      '서로 다른 판본을 선택하세요.',
    );
    requireAlignment(left.isNotEmpty, '기준 구간을 선택하세요.');
    requireAlignment(
      (kind == AlignmentKind.absent) == absenceVersion.isNotEmpty,
      '대상 판본 버전을 확인하세요.',
    );
    if (kind == AlignmentKind.absent) {
      requireAlignment(
        right.isEmpty && edges.isEmpty,
        '대응 없음에는 상대 구간을 지정하지 않습니다.',
      );
    } else {
      requireAlignment(right.isNotEmpty, '비교 구간을 선택하세요.');
      requireAlignment(
        edges.toSet().length == edges.length &&
            edges.every(
              (e) =>
                  e.left >= 0 &&
                  e.left < left.length &&
                  e.right >= 0 &&
                  e.right < right.length,
            ) &&
            edges.map((e) => e.left).toSet().length == left.length &&
            edges.map((e) => e.right).toSet().length == right.length,
        '각 구간을 하나 이상 연결하고 중복 연결은 제거하세요.',
      );
    }
    for (final side in [left, right]) {
      final books = <String, (String, String)>{};
      for (final (i, s) in side.indexed) {
        final k = s.id;
        requireAlignment(
          k.edition == (identical(side, left) ? leftEdition : rightEdition) &&
              k.book.isNotEmpty &&
              k.chapter.isNotEmpty &&
              k.verse.isNotEmpty &&
              k.occurrence > 0 &&
              s.version.isNotEmpty &&
              s.reference.isNotEmpty &&
              RegExp(r'^[0-9a-f]{64}$').hasMatch(s.fingerprint) &&
              s.start >= 0 &&
              s.start < s.end &&
              s.end <= s.length,
          '판본 또는 선택 범위 오류',
        );
        requireAlignment(
          books.putIfAbsent(k.book, () => (s.version, s.parsing)) ==
              (s.version, s.parsing),
          '같은 책의 판본 버전이 다릅니다.',
        );
        requireAlignment(
          !side.take(i).any((t) => overlaps(s, t)),
          '같은 쪽에 겹치는 구간이 있습니다.',
        );
      }
    }
  }

  // 뒤에서 조회해도 연결 순서와 상대 원문 범위는 저장된 그대로 반환한다.
  List<AlignmentHit> lookup(AlignmentSpan source, String target) {
    final direct = source.id.edition == leftEdition && target == rightEdition;
    if (!direct &&
        !(source.id.edition == rightEdition && target == leftEdition)) {
      return [];
    }
    final hits = <AlignmentHit>[];
    for (final (i, e) in edges.indexed) {
      final from = direct ? left[e.left] : right[e.right];
      if (overlaps(source, from) &&
          source.version == from.version &&
          source.parsing == from.parsing &&
          source.fingerprint == from.fingerprint) {
        hits.add((
          from: from,
          to: direct ? right[e.right] : left[e.left],
          order: i,
        ));
      }
    }
    return hits;
  }

  bool intersects(AlignmentData other) {
    if (!({
      leftEdition,
      rightEdition,
    }.containsAll([other.leftEdition, other.rightEdition]))) {
      return false;
    }
    return spans.any((s) => other.spans.any((t) => overlaps(s, t)));
  }

  bool sameAs(AlignmentData other) {
    if (kind != other.kind ||
        leftEdition != other.leftEdition && leftEdition != other.rightEdition) {
      return false;
    }
    if (kind == AlignmentKind.absent) {
      return rightEdition == other.rightEdition &&
          left.length == other.left.length &&
          left.toSet().containsAll(other.left);
    }
    final pairs = edges.map((e) => (left[e.left], right[e.right])).toSet();
    return other.edges.length == pairs.length &&
        other.edges.every(
          (e) => pairs.contains(
            leftEdition == other.leftEdition
                ? (other.left[e.left], other.right[e.right])
                : (other.right[e.right], other.left[e.left]),
          ),
        );
  }
}

class AlignmentRevision {
  final String id, change;
  final int number;
  final AlignmentAction action;
  final AlignmentData data;
  final DateTime created;
  final int? restoredFrom;
  final List<String> decisions;
  AlignmentRevision(
    this.id,
    this.number,
    this.action,
    this.data,
    this.created,
    this.change,
    this.restoredFrom,
    List<String> decisions,
  ) : decisions = List.unmodifiable(decisions);
}

class AlignmentHistory {
  final List<AlignmentRevision> revisions;
  final int? applied;
  AlignmentHistory(List<AlignmentRevision> revisions, this.applied)
    : revisions = List.unmodifiable(revisions);
  AlignmentRevision get last => revisions.last;
  AlignmentRevision? get current =>
      applied == null ? null : revisions[applied! - 1];
}

class AlignmentIndex {
  final AlignmentStamp stamp;
  final List<AlignmentHistory> records;
  const AlignmentIndex.empty()
    : stamp = (set: '', generation: 0),
      records = const [];
  AlignmentIndex(this.stamp, List<AlignmentHistory> records)
    : records = List.unmodifiable(records);
  AlignmentHistory? find(String id) =>
      records.where((r) => r.last.id == id).firstOrNull;
  Iterable<AlignmentRevision> get active =>
      records.map((r) => r.current).whereType<AlignmentRevision>();
  List<AlignmentRevision> conflicts(AlignmentData data, String? id) =>
      active.where((r) => r.id != id && r.data.intersects(data)).toList();
}
