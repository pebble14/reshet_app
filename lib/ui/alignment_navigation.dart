part of 'reader_controller.dart';

typedef ComparisonGroup = ({ReadingBook book, List<SpanRange> ranges});

// 사용자 확정 범위는 화면 강조용이다. 직접 선택과 번역 원전으로 승격하지 않는다.
extension UserComparison on ReaderPane {
  List<SpanRange> get highlights =>
      groups.where((g) => g.book == book).firstOrNull?.ranges ?? const [];
  ReaderPane atGroup(int index) {
    final g = groups[index];
    return ReaderPane(
      g.book,
      g.ranges.first.row,
      groups: groups,
      manualOnly: true,
      status: status,
      proof: proof,
    );
  }
}

class AlignmentNavigation {
  AlignmentNavigation(this.repository);
  final AlignmentRepository repository;

  Future<ReaderPane?> compare(
    ReaderPane source,
    ReaderPane old,
    String target, {
    int? occurrenceToken,
  }) async {
    if (source.book.edition == target || source.manualOnly) return null;
    ReaderPane stop(String status, [String proof = '']) => ReaderPane(
      old.book,
      old.row,
      status: status,
      proof: proof,
      manualOnly: true,
    );
    try {
      final index = await repository.comparisonIndex();
      if (index.active.isEmpty) return null;
      final ranges = source.marks.isEmpty
          ? [source.whole(source.row)]
          : source.marks;
      final targets = <AlignmentSpan>{};
      final evidence = <String>{};
      var partial = false, absent = false, candidate = false, outside = false;
      for (final mark in ranges) {
        final v = source.book.rows[mark.row];
        final SpanId id = (
          edition: source.book.edition,
          book: source.book.code,
          chapter: v.chapter,
          verse: v.verse,
          occurrence: v.occurrence,
        );
        final relevant = index.active.where((r) {
          final d = r.data;
          return (d.leftEdition == id.edition && d.rightEdition == target) ||
              (d.rightEdition == id.edition && d.leftEdition == target);
        });
        final sameRow = relevant.where(
          (r) => r.data.spans.any((s) => s.id == id),
        );
        if (mark.end <= mark.start) {
          if (sameRow.isNotEmpty) return stop('사용자 대응 재검토 · 본문 없음');
          partial = true;
          continue;
        }
        final from = captureSpan(source.book, mark.row, mark.start, mark.end);
        final matches = await repository.lookup(index, from, target);
        final covered = <AlignmentSpan>{};
        for (final item in matches) {
          if (item.review) {
            return stop(
              '사용자 대응 재검토 · 위치 유지',
              '원문 자료 또는 기본 대응이 달라졌습니다. 장절 대응 관리에서 확인하세요.',
            );
          }
          final r = item.revision, d = r.data;
          bool relevantPart(AlignmentSpan s) =>
              s.id == id &&
              overlaps(s, from) &&
              (occurrenceToken == null ||
                  (s.start <= occurrenceToken && occurrenceToken < s.end));
          final spans = d.spans.where(relevantPart);
          if (spans.isEmpty) continue;
          evidence.add(
            '${r.action.title} · 개정 ${r.number} · ${d.kind.title} · ${d.reason}',
          );
          partial |= d.kind == AlignmentKind.partial;
          for (final s in spans) {
            if (s.start < from.start || s.end > from.end) {
              candidate = true;
              continue;
            }
            covered.add(s);
            if (d.kind == AlignmentKind.absent) absent = true;
          }
          for (final hit in item.hits) {
            if (covered.contains(hit.from)) targets.add(hit.to);
          }
        }
        if (covered.isEmpty && !candidate) {
          // 우선 적용으로 대체된 기본 연결의 반대쪽도 기존 목적지로 돌아가지 않는다.
          for (final r in relevant) {
            if (repository.replacesAt(r, from, target)) {
              if (repository.rulesChanged(r) ||
                  !await repository.available(r.data)) {
                return stop('사용자 대응 재검토 · 위치 유지');
              }
              return stop(
                '기본 대응 대체됨 · 위치 유지',
                '사용자 우선 결정이 있어 이전 연결로 이동하지 않습니다.',
              );
            }
          }
          // 같은 절이어도 다른 구간에 등록된 기본 연결은 계속 사용한다.
          outside |= sameRow.isNotEmpty && !repository.hasBasicAt(from, target);
        }
        partial |=
            covered.fold<int>(0, (n, s) => n + s.end - s.start) <
            mark.end - mark.start;
      }
      if (candidate && targets.isEmpty) {
        return stop(
          '사용자 대응 후보 · 위치 유지',
          '선택한 범위가 등록 구간의 일부입니다. 전체 구간을 직접 선택하세요.\n${evidence.join("\n")}',
        );
      }
      if (targets.isEmpty && absent) {
        return stop('사용자 대응 없음 · 위치 유지', evidence.join('\n'));
      }
      if (targets.isEmpty) {
        if (outside) return stop('사용자 대응 범위 밖 · 위치 유지');
        return null;
      }
      final groups = <ComparisonGroup>[];
      for (final code in targets.map((s) => s.id.book).toSet()) {
        final book = await repository.source.load(target, code);
        final spans = <SpanRange>[];
        for (final s in targets.where((s) => s.id.book == code)) {
          final i = book.find(s.id.chapter, s.id.verse, s.id.occurrence);
          if (i < 0 || captureSpan(book, i, s.start, s.end) != s) {
            return stop('사용자 대응 재검토 · 위치 유지');
          }
          spans.add((row: i, start: s.start, end: s.end));
        }
        groups.add((book: book, ranges: List.unmodifiable(spans)));
      }
      return ReaderPane(
        groups.first.book,
        groups.first.ranges.first.row,
        manualOnly: true,
        groups: List.unmodifiable(groups),
        status: partial || absent || candidate ? '사용자 부분 대응' : '사용자 확정 대응',
        proof: [
          '${targets.length}개 구간 · 비교용 강조',
          if (partial) '등록된 구간만 표시합니다.',
          if (absent) '대응 없음 구간 포함',
          if (candidate) '일부만 선택한 연결은 이동 보류',
          ...evidence,
        ].join('\n'),
      );
    } catch (_) {
      return stop('사용자 대응 재검토 · 위치 유지', '대응 기록 또는 원문 자료를 확인할 수 없습니다.');
    }
  }
}
