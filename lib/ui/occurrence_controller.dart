import 'reader_address.dart';
import '../data/repositories/alignment_repository.dart';
import 'strong_number_display.dart';
import 'dart:async';
import 'package:flutter/foundation.dart';
import '../data/repositories/occurrence_repository.dart';
import '../data/repositories/scripture_repository.dart';
import 'reader_controller.dart';
import 'reader_book_names.dart';

String occurrenceFailure(Object error) => switch (error) {
  OccurrenceError e => e.message,
  ReaderError e => e.message,
  _ => '용례를 읽을 수 없습니다. 원문과 색인 파일을 확인하세요.',
};

class OccurrenceController extends ChangeNotifier {
  OccurrenceController(this.repo, this.code);
  final OccurrenceRepository repo;
  final String code;
  Map<String, int> counts = {};
  Map<String, Set<String>> options = {};
  List<Occurrence> rows = [];
  int hits = 0, verses = 0;
  late OccurrenceFilter filter;
  String? error;
  bool busy = true;
  bool _disposed = false;
  int _request = 0;
  List<String> get forms =>
      (filter.book == null
              ? options.values.expand((s) => s).toSet()
              : options[filter.book]!)
          .toList()
        ..sort();

  ReaderPane entryFor(OccurrenceContext src, Occurrence hit) {
    final token = hit.token;
    return ReaderPane(
      src.book,
      src.row,
      marks: [if (token != null) (row: src.row, start: token, end: token + 1)],
      status: token == null
          ? '${displayStrong(code)} · 절 단위 낭독형 · 단어 위치 미확인'
          : '${displayStrong(code)} · ${hit.reading} · ${token + 1}번째',
    );
  }

  // 사용자가 고른 원행의 식별 정보만 제공한다. 비교 본문·각주·승인 정보는 제외한다.
  String evidence(OccurrenceContext src, Occurrence hit) {
    final book = src.book;
    final origin = switch (hit.profile) {
      'OSHB' => '절 안의 원자료 단어 순번',
      'RP' => '절 안의 원자료 단어 순번',
      'TAGNT' || 'TAG_Byz' || 'TAG_SBL' => '원자료 파일 행',
      _ => throw const OccurrenceError('지원하지 않는 근거 자료'),
    };
    return [
      'Reshet 용례 근거 · $code',
      '${readingNames[hit.profile]} · ${readerBookName(hit.book)} (${hit.book}) ${hit.address}',
      '읽기 · ${hit.reading}',
      if (hit.token == null)
        '절 단위 · 단어 위치 미확인'
      else
        '화면 위치 · ${hit.token! + 1}번째',
      if (hit.alignment == 'source') '판본 어순 미확인 · 원자료 순서',
      if (hit.alignment == 'moved') '판본 어순 반영',
      '원자료 참조 · ${hit.ref} · $origin ${hit.rawPosition}',
      '형태 코드 · ${hit.forms}',
      'Reshet에서 선택한 출현의 위치와 형태 표지를 발췌했습니다.',
      book.sourceInfo,
    ].join('\n');
  }

  Future<void> start(String? preferred) async {
    try {
      await repo.open();
      if (_disposed) return;
      counts = await repo.totals(code);
      if (_disposed) return;
      await select(
        profile: counts.containsKey(preferred) ? preferred : counts.keys.first,
      );
    } catch (e) {
      if (_disposed) return;
      error = occurrenceFailure(e);
      busy = false;
      notifyListeners();
    }
  }

  Future<void> select({
    String? profile,
    String? book,
    String? form,
    bool more = false,
  }) async {
    if (_disposed || more && (busy || rows.isEmpty || rows.length >= hits)) {
      return;
    }
    final id = ++_request;
    error = null;
    busy = true;
    if (!more) {
      rows = [];
      hits = verses = 0;
      if (profile != null) options = {};
      filter = (profile: profile ?? filter.profile, book: book, form: form);
    }
    notifyListeners();
    try {
      if (profile != null) {
        final data = await repo.filters(code, profile);
        if (id != _request) return;
        options = data;
      }
      final data = await repo.page(
        code,
        filter,
        after: more ? rows.last : null,
      );
      if (id != _request) return;
      if (!more) {
        hits = data.hits;
        verses = data.verses;
      }
      if (data.rows.isEmpty && rows.length < hits) {
        throw const OccurrenceError('용례 목록과 집계 불일치');
      }
      rows.addAll(data.rows);
    } catch (e) {
      if (id == _request) error = occurrenceFailure(e);
    } finally {
      if (id == _request) {
        busy = false;
        notifyListeners();
      }
    }
  }

  late final alignments = AlignmentNavigation(
    AlignmentRepository(repo.scripture),
  );

  Future<Set<String>> personalEditions(OccurrenceContext source) async {
    final b = source.book, v = b.rows[source.row];
    final result = <String>{};
    try {
      final index = await alignments.repository.comparisonIndex();
      for (final r in index.active) {
        final d = r.data;
        if (d.spans.any(
          (s) =>
              s.id ==
              (
                edition: b.edition,
                book: b.code,
                chapter: v.chapter,
                verse: v.verse,
                occurrence: v.occurrence,
              ),
        )) {
          result.add(
            d.leftEdition == b.edition ? d.rightEdition : d.leftEdition,
          );
        }
      }
    } catch (_) {
      // 원행은 계속 제공하고 비교 요청에서 재검토 사유를 안내한다.
    }
    return result;
  }

  Future<ReaderPane> compare(
    OccurrenceContext source,
    Occurrence hit,
    String target,
  ) async {
    final b = source.book;
    final v = b.rows[source.row];
    // 용례 단어는 해당 구간을 찾는 데만 쓴다. 대상 단어를 추정하지 않는다.
    final start = ReaderPane(b, source.row);
    final from = ReaderPane(b, source.row, marks: [start.whole(source.row)]);
    final user = await alignments.compare(
      from,
      start,
      target,
      occurrenceToken: hit.token,
    );
    if (user != null) return user;
    final keys = repo.scripture.books(target);
    final candidates = keys
        .where((k) => readerBookKey(k) == readerBookKey(b.code))
        .toList();
    if (candidates.length != 1) {
      throw const OccurrenceError('대조할 책을 확인할 수 없습니다.');
    }
    final other = await repo.scripture.load(target, candidates.single);
    if (target.startsWith('TAG') && hit.profile.startsWith('TAG')) {
      for (final (i, r) in other.rows.indexed) {
        final j = r.references.indexOf(hit.ref);
        if (j >= 0) {
          return ReaderPane(
            other,
            i,
            status: '같은 TAGNT 원자료 행',
            marks: [(row: i, start: j, end: j + 1)],
          );
        }
      }
      throw const OccurrenceError('이 판본 조건에 같은 TAGNT 원자료 행이 없습니다.');
    }
    final pair = await comparePassage(
      repo.scripture,
      from,
      ReaderPane(other, 0),
    );
    if (pair.marks.isNotEmpty ||
        pair.status != '대응 미확인' ||
        pair.proof.isNotEmpty) {
      return pair;
    }
    final row = other.find(v.chapter, v.verse, v.occurrence);
    if (row < 0) return pair;
    return ReaderPane(
      other,
      row,
      status: addressOnlyStatus,
      proof: '장절 표기만 같습니다. 본문 일치는 확인되지 않았습니다.',
    );
  }

  @override
  void dispose() {
    _disposed = true;
    _request++;
    unawaited(repo.close());
    super.dispose();
  }
}
