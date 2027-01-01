part of 'reader_controller.dart';

// 탐색 위치만 저장한다. 번역 초안과 어휘 데이터는 저장 경계 밖에 둔다.
class _Resume {
  static List<Object> location(Passage v) => [v.chapter, v.verse, v.occurrence];
  static String encode(ReaderController c) => jsonEncode({
    'active': c.state.active,
    'sync': c.state.sync,
    if (!c.offerSyncChoice) 'syncMode': c.state.mode.name,
    'tab': c.tab,
    'size': c.size,
    'panes': [
      for (final p in c.state.panes)
        {
          'edition': p.book.edition,
          'book': p.book.code,
          'version': p.book.version,
          'parsing': p.book.parsing,
          'at': location(p.current),
          if (p.manualOnly) 'comparisonOnly': true,
          'offset': c.offsets[p] ?? 0,
          'ranges': [
            for (final r in p.marks)
              [...location(p.book.rows[r.row]), r.start, r.end],
          ],
        },
    ],
  });

  static Future<ReaderPane> pane(ScriptureRepository repo, Map data) async {
    final book = await repo.load(data['edition'], data['book']);
    final migrate =
        book.edition.startsWith('TAG') &&
        book.parsing == 'tagnt-v3' &&
        data['parsing'] == '';
    if (book.version != data['version'] ||
        (!migrate && book.parsing != data['parsing'])) {
      throw const ReaderError('판본 변경');
    }
    int index(List ref) {
      final i = book.find(ref[0], ref[1], ref[2]);
      if (i < 0) throw const ReaderError('위치 미확인');
      return i;
    }

    final marks = <SpanRange>[];
    for (final raw in data['ranges']) {
      final i = index(raw);
      int start = raw[3], end = raw[4];
      if (migrate) {
        (start, end) = book.rows[i].previousRange(start, end);
      }
      if (start < 0 || end < start || end > book.rows[i].units.length) {
        throw const ReaderError('선택 범위 오류');
      }
      marks.add((row: i, start: start, end: end));
    }
    final locked = data['comparisonOnly'] == true;
    return ReaderPane(
      book,
      index(data['at']),
      marks: locked ? const [] : marks,
      manualOnly: locked,
      status: locked ? '비교 위치 · 원문을 직접 선택하세요.' : '',
    );
  }
}
