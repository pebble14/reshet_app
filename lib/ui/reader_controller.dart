import 'reader_address.dart';
import 'dart:convert';
import '../data/repositories/reader_preferences.dart';
import 'package:flutter/foundation.dart';
import '../data/repositories/scripture_repository.dart';
part 'reader_resume.dart';

typedef SpanRange = ({int row, int start, int end});
typedef Anchor = ({String ref, int start, int? end});
typedef MatchPair = ({Anchor a, Anchor b, String proof});

// 4단계에서 직접 대조한 입력에만 적용한다. 버전이 바뀌면 이동을 보류한다.
const _versions = {
  'Ps': 'fe55eef316a65fb0f46d833d526ca2fd722e86ff7339f1a39f0c5b7f9062ced2',
  'Jer': '1a7ad7bc26a2cae1d3964230e8eb73043bc1f32505cb86cd69a25261dc39f493',
  'Deut': '04f8087442a1e67a631cd70f2ac4e42fe0a780ae132edb165a3a29f3f290358f',
  'Joel': 'c0fefc6881afe949b023968106cdccc05a690734b8bb6e9aa48914d77e5369af',
  '2CO': '500e00228db3b04f5eff6de2dc2614ff44dba60b7085a194f96e2c121b2adad9',
  '1PE': '78bced495de92e84be3210e879fdb5d10d0aa0b4d3f68003a33c11e7702667fd',
  'TAG_Byz': '524e32375361e6d3fa2f7ef00b87605fdc4317a762f395651a05fdc31ad031b7',
  'TAG_SBL': '524e32375361e6d3fa2f7ef00b87605fdc4317a762f395651a05fdc31ad031b7',
  'LXX': 'a3c01a5facdc49ae7d10663919c3f9207062a0d7b0b77338e80885ba26163576',
  'WEB': webVersion,
  'SBL': sblVersion,
};
bool _pinned(ReadingBook b) =>
    b.version == (_versions[b.edition] ?? _versions[b.code]);

final _links = () {
  final links = <MatchPair>[];
  void pair(
    String a,
    String b,
    String proof, {
    int start = 0,
    int? end,
    int target = 0,
    int? stop,
  }) {
    links.add((
      a: (ref: a, start: start, end: end),
      b: (ref: b, start: target, end: stop),
      proof: proof,
    ));
  }

  for (final n in [29, 30]) {
    pair('OSHB.Ps.104.$n', 'LXX.PSA.103.$n', '시편 장 번호 대조');
  }
  for (final n in [1, 2]) {
    final why = n == 1 ? '표제' : '본문 시작';
    pair('OSHB.Ps.42.$n', 'LXX.PSA.41.$n', why);
    pair('OSHB.Ps.42.$n', 'WEB.PSA.42.${n == 1 ? "d" : "1"}', why);
    pair('OSHB.Joel.3.$n', 'WEB.JOL.2.${27 + n}', 'OSHB 대체 주소 및 WEB 본문');
    pair(
      'OSHB.Deut.23.${24 + n}',
      'WEB.DEU.23.${23 + n}',
      'OSHB 대체 주소 및 WEB 본문',
    );
  }
  for (final (a, b) in [
    ('45.1', '51.31'),
    ('46.2', '26.2'),
    ('49.35', '25.15'),
    ('46.25', '26.25'),
    ('46.27', '26.27'),
  ]) {
    pair('OSHB.Jer.$a', 'LXX.JER.$b', '예레미야 단락 경계 대조');
  }
  for (final (i, n) in [(0, 12), (5, 13)]) {
    pair('SBL.2Cor.13.12', 'RP.2CO.13.$n', '인사말 분절', start: i, end: i + 5);
    pair('TAG_SBL.2Co.13.12', 'WEB.2CO.13.$n', '인사말 분절', start: i, end: i + 5);
  }
  pair('SBL.2Cor.13.13', 'RP.2CO.13.14', '축도 공통 20개', stop: 20);
  pair('RP.2CO.13.14', 'WEB.2CO.13.14', '축도와 아멘');
  pair('SBL.1Pet.1.22', 'TAG_SBL.1Pe.1.22', '해당 절의 SBL 표지와 본문 대조');
  pair('RP.1PE.1.22', 'TAG_Byz.1Pe.1.22', '해당 절의 Byz 표지와 본문 대조');
  for (final (a, b, c) in [(0, 9, 0), (11, 15, 9), (16, 20, 13)]) {
    pair(
      'RP.1PE.1.22',
      'SBL.1Pet.1.22',
      'TAGNT 출현 번호 대조',
      start: a,
      end: b,
      target: c,
      stop: c + b - a,
    );
  }
  return links;
}();

class ReaderPane {
  const ReaderPane(
    this.book,
    this.row, {
    this.marks = const [],
    this.addressRows = const {},
    this.status = '',
    this.candidates = const [],
    this.proof = '',
    this.candidateBook,
  });
  final ReadingBook book;
  final ReadingBook? candidateBook;
  final int row;
  final List<SpanRange> marks, candidates;
  // 주소 안내는 단어 선택, 번역 범위와 근거에 포함하지 않는다.
  final Set<int> addressRows;
  final String status, proof;
  Passage get current => book.rows[row];
  // 현재 장 전체와 다른 장에서 선택한 구간의 앞뒤 문맥을 함께 보여 준다.
  List<int> get visibleRows => ({
    ...contextRows,
    for (final (j, v) in book.rows.indexed)
      if (v.chapter == current.chapter) j,
  }.toList()..sort());
  ReaderPane atAddress(int index) {
    if (!addressRows.contains(index)) throw ArgumentError('자동 이동 범위를 벗어난 주소');
    return ReaderPane(
      book,
      index,
      addressRows: addressRows,
      status: status,
      proof: proof,
    );
  }

  ReaderPane clear([String status = '']) =>
      ReaderPane(book, row, status: status);
  SpanRange whole(int i) => (row: i, start: 0, end: book.rows[i].units.length);
  List<int> get contextRows {
    final positions = {row, ...addressRows, ...marks.map((e) => e.row)};
    return ({
      for (final i in positions)
        for (int j = i - 1; j <= i + 1; j++)
          if (j >= 0 && j < book.rows.length) j,
    }).toList()..sort();
  }
}

Future<ReaderPane> comparePassage(
  ScriptureRepository repo,
  ReaderPane from,
  ReaderPane old,
) async {
  final book = from.book, edition = old.book.edition;
  final hits = <SpanRange>{}, pending = <SpanRange>{}, proofs = <String>{};
  var incomplete = false, absent = false;
  ReadingBook? target;
  for (final s in from.marks) {
    final v = book.rows[s.row];
    if (v.units.isEmpty) {
      incomplete = true;
      continue;
    }
    final key = '${book.edition}.${book.code}.${v.chapter}.${v.verse}';
    if (key == 'OSHB.Jer.46.1' && edition == 'LXX' && _pinned(book)) {
      final jer = await repo.load('LXX', 'JER');
      if (!_pinned(jer)) return old.clear('판본 변경 · 재확인 필요');
      proofs.add('Brenton 26:1 주소는 판본상 부재 · 본문 대응은 미확인');
    }
    if (key == 'OSHB.Jer.46.26' && edition == 'LXX' && _pinned(book)) {
      final jer = await repo.load('LXX', 'JER');
      if (!_pinned(jer)) return old.clear('판본 변경 · 재확인 필요');
      absent = true;
      proofs.add('Brenton 26:25 끝과 27 시작 사이에 독립 구간 없음');
    }
    var covered = 0;
    for (final link in _links) {
      final (src, dst) = link.a.ref == key
          ? (link.a, link.b)
          : (link.b, link.a);
      if (src.ref != key ||
          v.occurrence != 1 ||
          !dst.ref.startsWith('$edition.')) {
        continue;
      }
      final end = src.end ?? v.units.length;
      if (s.end <= src.start || s.start >= end) continue;
      final fields = dst.ref.split('.');
      target ??= await repo.load(edition, fields[1]);
      if (!_pinned(book) || !_pinned(target)) {
        return old.clear('판본 변경 · 재확인 필요');
      }
      final row = target.find(fields[2], fields[3]);
      if (row < 0 || target.code != fields[1]) {
        throw const ReaderError('대응 색인 오류');
      }
      final n = target.rows[row].units.length;
      final part = (row: row, start: dst.start, end: dst.end ?? n);
      if (end > v.units.length || part.end > n || part.start >= part.end) {
        throw const ReaderError('구간 오류');
      }
      proofs.add(link.proof);
      if (src.start < s.start || end > s.end) {
        pending.add(part);
      } else {
        hits.add(part);
        covered += end - src.start;
      }
    }
    incomplete |= covered < s.end - s.start;
  }
  if (hits.isEmpty && pending.isEmpty) {
    return ReaderPane(
      old.book,
      old.row,
      status: absent ? '대응 없음 · 해당 구간' : '대응 미확인',
      proof: proofs.join(' · '),
    );
  }
  final sorted = hits.toList()
    ..sort(
      (a, b) =>
          a.row == b.row ? a.start.compareTo(b.start) : a.row.compareTo(b.row),
    );
  return ReaderPane(
    sorted.isEmpty ? old.book : target!,
    sorted.isEmpty ? old.row : sorted.first.row,
    marks: sorted,
    status: sorted.isEmpty
        ? '후보 · 위치 유지'
        : incomplete
        ? '부분 대응'
        : '확인됨',
    candidates: pending.toList(),
    proof: proofs.join(' · '),
    candidateBook: pending.isEmpty ? null : target,
  );
}

enum ReaderSync {
  off('동기화 끄기'),
  verified('확인된 대응만'),
  address('같은 장절도 이동');

  const ReaderSync(this.label);
  final String label;
}

typedef ReaderState = ({List<ReaderPane> panes, int active, ReaderSync mode});

extension ReaderSyncState on ReaderState {
  bool get sync => mode != ReaderSync.off;
}

// 확인된 대응과 자동으로 찾아간 주소를 서로 다른 상태로 유지한다.
Future<ReaderPane> syncedPane(
  ScriptureRepository repo,
  ReaderPane from,
  ReaderPane old,
  ReaderSync mode,
) async {
  if (mode == ReaderSync.off) return old.clear();
  final allow =
      mode == ReaderSync.address &&
      supportsAddressSync(from.book.edition, old.book.edition);
  final source = from.marks.isEmpty && allow
      ? ReaderPane(from.book, from.row, marks: [from.whole(from.row)])
      : from;
  if (source.marks.isEmpty) return old.clear();
  final resolved = await comparePassage(repo, source, old);
  if (!allow ||
      resolved.status != '대응 미확인' ||
      resolved.proof.isNotEmpty ||
      resolved.marks.isNotEmpty ||
      resolved.candidates.isNotEmpty) {
    return resolved;
  }
  final book = source.book;
  final edition = old.book.edition;
  final key = readerBookKey(book.code);
  final ot = book.edition == 'OSHB' || edition == 'OSHB';
  if (ot) {
    final sources = repo
        .books(book.edition)
        .where((code) => readerBookKey(code) == key);
    if (sources.length != 1 || sources.single != book.code) {
      return old.clear('출발 책 미확인 · 위치 유지');
    }
  }
  final options = repo
      .books(edition)
      .where((code) => readerBookKey(code) == key)
      .toList();
  if (options.length != 1) return old.clear('대상 책 미확인 · 위치 유지');
  final target = await repo.load(edition, options.single);
  if (!addressVersionMatches(book) || !addressVersionMatches(target)) {
    return old.clear('판본 변경 · 재확인 필요');
  }
  final rows = <int>{};
  int? focus;
  int missing = 0;
  for (final m in source.marks) {
    final verse = book.rows[m.row];
    final row = uniqueAddress(target, verse);
    if (uniqueAddress(book, verse) != m.row || row == -1) {
      return old.clear('중복 주소 · 위치 유지');
    }
    // 구약은 범위 중 하나라도 보류하면 일부 주소로만 이동하지 않는다.
    if (ot) {
      if (!allowsOtAddress(book, target, verse)) {
        return old.clear('구약 장절 대조 필요 · 위치 유지');
      }
      if (row == null ||
          verse.units.isEmpty ||
          target.rows[row].units.isEmpty) {
        return old.clear('해당 장절 없음 · 위치 유지');
      }
    }
    // comparePassage에서 확인·부분 대응·후보가 없더라도 등록 구간
    // 밖의 선택을 같은 절 전체에 대한 안내로 바꾸지 않는다.
    if (hasSplitAddress(book, verse, edition)) {
      return old.clear('절 구분이 다름 · 위치 유지');
    }
    if (book.edition == 'SBL' || edition == 'SBL') {
      final ref =
          '${book.edition}.${book.code}.${verse.chapter}.${verse.verse}';
      if (_links.any(
        (link) =>
            (link.a.ref == ref && link.b.ref.startsWith('$edition.')) ||
            (link.b.ref == ref && link.a.ref.startsWith('$edition.')),
      )) {
        return old.clear('확인된 대응 범위 밖 · 위치 유지');
      }
    }
    if (row == null) {
      missing++;
      continue;
    }
    rows.add(row);
    if (m.row == source.row) focus = row;
  }
  if (rows.isEmpty) return old.clear('해당 장절 없음 · 위치 유지');
  final pivot = focus ?? rows.first;
  final unavailable = rows.where((i) => target.rows[i].units.isEmpty).length;
  return ReaderPane(
    target,
    pivot,
    addressRows: Set.unmodifiable(rows),
    status: addressOnlyStatus,
    proof: [
      if (rows.length > 1) '같은 장절 ${rows.length}곳',
      if (missing > 0) '대상에 없는 장절 $missing곳',
      if (unavailable > 0)
        rows.length == 1 ? target.rows[pivot].status : '본문 없는 장절 $unavailable곳',
    ].join(' · '),
  );
}

class ReaderController extends ChangeNotifier {
  ReaderController(this.repo, {this.preferences}) : entry = null;

  // 이미 검증한 책에서 별도 탐색을 시작한다. 기존 창의 위치를 읽거나 저장하지 않는다.
  ReaderController.fromOccurrence(this.repo, ReaderPane initial)
    : entry = initial,
      preferences = null {
    state = (panes: [initial], active: 0, mode: ReaderSync.address);
  }
  final ReaderPane? entry;
  final ReaderPreferences? preferences;
  final offsets = Expando<double>();
  int tab = 0;
  double size = 21;
  bool blocked = false;
  bool offerSyncChoice = false;
  bool _closed = false;
  String? restoreNotice;
  Future<void> persist() async {
    if (blocked || preferences == null || state.panes.isEmpty) return;
    try {
      await preferences!.write(_Resume.encode(this));
    } catch (_) {
      if (!_closed) {
        blocked = true;
        restoreNotice = '읽기 위치 저장 실패';
        notifyListeners();
      }
    }
  }

  Future<ReaderState?> _resume() async {
    final raw = await preferences?.read();
    if (raw == null) return null;
    final data = jsonDecode(raw);
    final panes = <ReaderPane>[];
    final failed = <String>[];
    int active = 0;
    for (final (i, p) in (data['panes'] as List).indexed) {
      try {
        final pane = await _Resume.pane(repo, p);
        if (i == data['active']) active = panes.length;
        if (i == data['tab']) tab = panes.length;
        offsets[pane] = pane.book.parsing == p['parsing']
            ? (p['offset'] as num).toDouble()
            : 0;
        panes.add(pane);
      } on ReaderError catch (e) {
        failed.add('${p["edition"]} ${p["book"]} · ${e.message}');
      }
    }
    size = (data['size'] as num).toDouble().clamp(15, 35);
    if (failed.isNotEmpty) {
      blocked = true;
      restoreNotice = '이전 위치 보존 · 저장 일시 중지 · ${failed.join(", ")}';
    }
    if (panes.isEmpty) return null;
    final bool sync = data['sync'];
    final String? saved = data['syncMode'];
    final mode = !sync
        ? ReaderSync.off
        : saved == null
        ? ReaderSync.verified
        : ReaderSync.values.byName(saved);
    offerSyncChoice = sync && saved == null && failed.isEmpty;
    if (mode != ReaderSync.off &&
        failed.isEmpty &&
        (panes[active].marks.isNotEmpty || mode == ReaderSync.address)) {
      for (int i = 0; i < panes.length; i++) {
        if (i != active) {
          final old = panes[i];
          var next = await syncedPane(repo, panes[active], old, mode);
          if (old.book == next.book && next.addressRows.contains(old.row)) {
            next = next.atAddress(old.row);
          }
          panes[i] = next;
          if (old.book == next.book && old.row == next.row) {
            offsets[next] = offsets[old];
          }
        }
      }
    }
    return (panes: panes, active: active, mode: mode);
  }

  final ScriptureRepository repo;
  ReaderState state = (panes: [], active: 0, mode: ReaderSync.address);
  final _history = <ReaderState>[];
  int _generation = 0;
  String? error;
  bool get canBack => _history.isNotEmpty;
  @override
  void dispose() {
    _closed = true;
    _generation++;
    super.dispose();
  }

  Future<void> start() async {
    final request = ++_generation;
    try {
      await repo.open();
      ReaderState? previous;
      try {
        previous = await _resume();
      } catch (_) {
        blocked = true;
        restoreNotice = '저장한 위치 확인 필요 · 이전 기록 보존';
      }
      if (request != _generation) return;
      if (previous != null) {
        state = previous;
        error = null;
        notifyListeners();
        return;
      }
      ReadingBook? first;
      for (final key in readingNames.keys) {
        try {
          first = await repo.load(key);
          break;
        } on ReaderError {
          continue;
        }
      }
      if (first == null) throw const ReaderError('읽을 수 있는 원문이 없습니다.');
      if (request != _generation) return;
      state = (
        panes: [ReaderPane(first, 0)],
        active: 0,
        mode: ReaderSync.address,
      );
      error = null;
    } on ReaderError catch (e) {
      if (request != _generation) return;
      error = e.message;
    }
    notifyListeners();
  }

  void back() {
    if (!canBack) return;
    _generation++;
    state = _history.removeLast();
    tab = state.active;
    persist();
    error = null;
    notifyListeners();
  }

  void _save(ReaderState next, {int? focus}) {
    _history.add(state);
    if (_history.length > 30) _history.removeAt(0);
    for (int i = 0; i < next.panes.length && i < state.panes.length; i++) {
      final a = state.panes[i], b = next.panes[i];
      if (i != focus && a.book == b.book && a.row == b.row) {
        offsets[b] = offsets[a];
      }
    }
    state = next;
    tab = tab.clamp(0, next.panes.length - 1);
    persist();
    error = null;
    notifyListeners();
  }

  void close(int i) {
    _generation++;
    final panes = [...state.panes]..removeAt(i);
    _save((
      panes: panes.map((p) => p.clear()).toList(),
      active: 0,
      mode: state.mode,
    ));
  }

  Future<void> open(int i, String edition, [String? code, int row = 0]) async {
    final request = ++_generation;
    try {
      final book = await repo.load(edition, code);
      if (request != _generation) return;
      if (i == state.panes.length) {
        final panes = [...state.panes];
        final from = panes[state.active];
        var added = ReaderPane(book, 0);
        if (state.sync &&
            (from.marks.isNotEmpty || state.mode == ReaderSync.address)) {
          try {
            added = await syncedPane(repo, from, added, state.mode);
          } on ReaderError catch (e) {
            added = added.clear(e.message);
          }
        }
        if (request == _generation) {
          _save((
            panes: [...panes, added],
            active: state.active,
            mode: state.mode,
          ));
        }
      } else if (code == null &&
          i != state.active &&
          state.mode == ReaderSync.address &&
          supportsAddressSync(
            state.panes[state.active].book.edition,
            edition,
          )) {
        // 비교 판본만 바꿀 때 출발 창의 선택과 활성 판본을 보존한다.
        final panes = [...state.panes];
        panes[i] = await syncedPane(
          repo,
          panes[state.active],
          ReaderPane(book, 0),
          state.mode,
        );
        if (request == _generation) {
          _save((panes: panes, active: state.active, mode: state.mode));
        }
      } else {
        await select(i, row, book: book);
      }
    } on ReaderError catch (e) {
      if (request == _generation) {
        error = e.message;
        notifyListeners();
      }
    }
  }

  void focusAddress(int i, int row) {
    final panes = [...state.panes];
    final p = panes[i];
    if (!p.addressRows.contains(row)) return;
    _generation++;
    panes[i] = p.atAddress(row);
    _save((panes: panes, active: state.active, mode: state.mode), focus: i);
  }

  Future<void> step(int i, int delta) async {
    final p = state.panes[i], next = p.row + delta;
    if (next >= 0 && next < p.book.rows.length) return select(i, next);
    final books = repo.books(p.book.edition);
    final index = books.indexOf(p.book.code) + delta;
    if (index >= 0 && index < books.length) {
      await open(i, p.book.edition, books[index], delta < 0 ? -1 : 0);
    }
  }

  Future<void> toggle() =>
      setSync(state.sync ? ReaderSync.off : ReaderSync.verified);

  Future<void> setSync(ReaderSync mode) async {
    offerSyncChoice = false;
    if (mode == state.mode) {
      await persist();
      return;
    }
    final i = state.active;
    if (mode == ReaderSync.off) {
      _generation++;
      _save((
        panes: [
          for (final (j, p) in state.panes.indexed) j == i ? p : p.clear(),
        ],
        active: i,
        mode: mode,
      ));
    } else {
      await select(i, state.panes[i].row, mode: mode, keep: true);
    }
  }

  Future<void> chooseRange(int i, int first, int last, {required bool append}) {
    final p = state.panes[i];
    if (last < first) throw ArgumentError('역순 범위');
    RangeError.checkValidRange(first, last + 1, p.book.rows.length);
    return select(
      i,
      first,
      selection: [
        if (append) ...p.marks.where((m) => m.row < first || m.row > last),
        for (int r = first; r <= last; r++) p.whole(r),
      ],
    );
  }

  Future<void> removeSelection(int i, [SpanRange? part]) {
    final p = state.panes[i];
    final remaining = part == null
        ? <SpanRange>[]
        : p.marks.where((m) => m != part).toList();
    return select(
      i,
      remaining.isEmpty ? p.row : remaining.last.row,
      selection: remaining,
    );
  }

  Future<void> select(
    int i,
    int row, {
    ReadingBook? book,
    int? start,
    int? end,
    bool append = false,
    ReaderSync? mode,
    bool keep = false,
    bool focus = false,
    List<SpanRange>? selection,
  }) async {
    final request = ++_generation;
    final panes = [...state.panes];
    final old = panes[i];
    final b = book ?? old.book;
    if (row == -1) row = b.rows.length - 1;
    final stop = end ?? b.rows[row].units.length;
    final marks = <SpanRange>[
      if (append && b == old.book) ...old.marks.where((s) => s.row != row),
      (row: row, start: start ?? 0, end: stop),
    ];
    final from = ReaderPane(
      b,
      row,
      marks: selection ?? (keep && old.marks.isNotEmpty ? old.marks : marks),
    );
    panes[i] = from;
    final linked = mode ?? state.mode;
    if (linked != ReaderSync.off) {
      for (int j = 0; j < panes.length; j++) {
        if (j == i) continue;
        try {
          panes[j] = from.marks.isEmpty
              ? panes[j].clear()
              : await syncedPane(repo, from, panes[j], linked);
        } on ReaderError catch (e) {
          panes[j] = panes[j].clear(e.message);
        }
        if (request != _generation) return;
      }
    }
    _save((
      panes: panes,
      active: i,
      mode: linked,
    ), focus: focus || selection != null ? i : null);
  }
}
