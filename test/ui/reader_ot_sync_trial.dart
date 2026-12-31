// P-5 · 고정된 오프라인 v3 사본에서만 실행한다.
// flutter test test/ui/reader_ot_sync_trial.dart
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:reshet_app/data/repositories/scripture_repository.dart';
import 'package:reshet_app/ui/reader_address.dart';
import 'package:reshet_app/ui/reader_controller.dart';
import 'package:reshet_app/ui/scripture_screen.dart';
import 'package:reshet_app/ui/translation_workspace.dart';
import 'reader_address_trial.dart' show MemoryPosition, at, repo, folder;

// 제품의 허용 구간이나 코드 변환을 참조하지 않고 P-5-B 조사에서 나온
// 대체 주소 양끝과 시편 119편의 반복 표제를 보류 기댓값으로 사용한다.
const _blocked = <String, Set<int>>{
  'GEN': {31, 32},
  'EXO': {7, 8, 21, 22},
  'LEV': {5, 6},
  'NUM': {16, 17, 25, 26, 29, 30},
  'DEU': {12, 13, 22, 23, 28, 29},
  '1SA': {20, 21, 23, 24},
  '2SA': {18, 19},
  '1KI': {4, 5, 18, 20, 22},
  '2KI': {11, 12},
  '1CH': {5, 6, 12},
  '2CH': {1, 2, 13, 14},
  'NEH': {3, 4, 7, 9, 10},
  'JOB': {40, 41},
  'ECC': {4, 5},
  'SNG': {6, 7},
  'ISA': {8, 9, 63, 64},
  'JER': {8, 9},
  'EZK': {20, 21},
  'DAN': {3, 4, 5, 6},
  'HOS': {1, 2, 11, 12, 13, 14},
  'JOL': {2, 3, 4},
  'JON': {1, 2},
  'MIC': {4, 5},
  'NAM': {1, 2},
  'ZEC': {1, 2},
  'MAL': {3, 4},
};
const _links = {
  'PSA.42.1': 'PSA.42.d',
  'PSA.42.2': 'PSA.42.1',
  'JOL.3.1': 'JOL.2.28',
  'JOL.3.2': 'JOL.2.29',
  'DEU.23.25': 'DEU.23.24',
  'DEU.23.26': 'DEU.23.25',
};
const hold = '구약 장절 대조 필요 · 위치 유지';

class _Modified extends ScriptureRepository {
  _Modified(this.book, {this.duplicate = false}) : super(folder);
  final ReadingBook book;
  final bool duplicate;
  @override
  List<String> books(String edition) => [
    ...repo.books(edition),
    if (duplicate && edition == book.edition) book.code,
  ];
  @override
  Future<ReadingBook> load(String edition, [String? code]) =>
      edition == book.edition ? Future.value(book) : repo.load(edition, code);
}

Future<ReaderController> opened(String code, [MemoryPosition? prefs]) async {
  final c = ReaderController(repo, preferences: prefs);
  addTearDown(c.dispose);
  await c.start();
  await c.open(0, 'OSHB', code);
  await c.open(1, 'WEB');
  return c;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(repo.open);
  test(
    '구약 39권 46,496행 양방향 · 확인된 연결, 주소 안내, 보류',
    () async {
      final source =
          'Gen Exod Lev Num Deut Josh Judg Ruth 1Sam 2Sam 1Kgs 2Kgs 1Chr 2Chr Ezra Neh Esth Job Ps Prov Eccl Song Isa Jer Lam Ezek Dan Hos Joel Amos Obad Jonah Mic Nah Hab Zeph Hag Zech Mal'
              .split(' ');
      final target =
          'GEN EXO LEV NUM DEU JOS JDG RUT 1SA 2SA 1KI 2KI 1CH 2CH EZR NEH EST JOB PSA PRO ECC SNG ISA JER LAM EZK DAN HOS JOL AMO OBA JON MIC NAM HAB ZEP HAG ZEC MAL'
              .split(' ');
      expect(repo.books('OSHB'), unorderedEquals(source));
      final reverse = {for (final p in _links.entries) p.value: p.key};
      final totals = {
        'OSHB': [0, 0, 0],
        'WEB': [0, 0, 0],
      };
      final allowed = <String>{}, blocked = <String>{};
      final headings = <int>[];
      for (int j = 0; j < 39; j++) {
        final key = target[j];
        final o = await repo.load('OSHB', source[j]);
        final w = await repo.load('WEB', key);
        final psHeaders = {
          for (final row in w.rows)
            if (row.verse == 'd') row.chapter,
        };
        for (final (src, dst, pairs) in [(o, w, _links), (w, o, reverse)]) {
          final old = ReaderPane(dst, 2);
          final total = totals[src.edition]!;
          for (final (i, v) in src.rows.indexed) {
            final ch = '$key.${v.chapter}';
            final label = '$ch.${v.verse}';
            final id = '${src.edition} $label #${v.occurrence}';
            final stop =
                psHeaders.contains(v.chapter) ||
                (_blocked[key]?.contains(int.parse(v.chapter)) ?? false);
            (stop ? blocked : allowed).add(ch);
            final p = await syncedPane(
              repo,
              at(src, i),
              old,
              ReaderSync.address,
            );
            if (p.book != dst || p.candidates.isNotEmpty) fail(id);
            if (label == 'PSA.119.d') headings.add(v.occurrence);
            if (pairs.containsKey(label)) {
              total[0]++;
              expect(p.status, '확인됨', reason: id);
              expect(
                '$key.${p.current.chapter}.${p.current.verse}',
                pairs[label],
              );
              expect(p.marks, [p.whole(p.row)]);
              expect(p.addressRows, isEmpty);
            } else if (stop) {
              total[2]++;
              final reason = label == 'PSA.119.d' ? '중복 주소 · 위치 유지' : hold;
              if (p.marks.isNotEmpty ||
                  p.addressRows.isNotEmpty ||
                  p.row != old.row ||
                  p.status != reason) {
                fail('$id 보류 실패 ${p.status}');
              }
            } else {
              total[1]++;
              if (p.marks.isNotEmpty ||
                  p.addressRows.length != 1 ||
                  !p.addressRows.contains(p.row) ||
                  p.status != addressOnlyStatus ||
                  p.current.chapter != v.chapter ||
                  p.current.verse != v.verse ||
                  p.current.occurrence != 1) {
                fail('$id 위치 오류');
              }
            }
          }
        }
      }
      expect(allowed.length, 731);
      expect(blocked.length, 199);
      expect(totals, {
        'OSHB': [6, 19015, 4192],
        'WEB': [6, 19015, 4262],
      });
      expect(headings, List.generate(22, (i) => i + 1));
    },
    timeout: const Timeout(Duration(minutes: 4)),
  );
  test('LXX 기존 9쌍 양방향과 예레미야 두 예외를 보존한다', () async {
    for (final (code, other, pairs) in [
      (
        'Ps',
        'PSA',
        {
          '104:29': '103:29',
          '104:30': '103:30',
          '42:1': '41:1',
          '42:2': '41:2',
        },
      ),
      (
        'Jer',
        'JER',
        {
          '45:1': '51:31',
          '46:2': '26:2',
          '49:35': '25:15',
          '46:25': '26:25',
          '46:27': '26:27',
        },
      ),
    ]) {
      final a = await repo.load('OSHB', code),
          b = await repo.load('LXX', other);
      for (final pair in pairs.entries) {
        for (final (src, dst, x, y) in [
          (a, b, pair.key, pair.value),
          (b, a, pair.value, pair.key),
        ]) {
          final from = at(src, src.rows.indexWhere((v) => v.ref == x));
          final p = await syncedPane(
            repo,
            from,
            ReaderPane(dst, 0),
            ReaderSync.address,
          );
          expect(p.current.ref, y);
          expect(p.status, '확인됨');
          expect(p.marks, [p.whole(p.row)]);
          expect(p.addressRows, isEmpty);
        }
      }
      if (code == 'Jer') {
        final old = ReaderPane(b, 4);
        for (final (verse, status) in [
          ('1', '대응 미확인'),
          ('26', '대응 없음 · 해당 구간'),
        ]) {
          final p = await syncedPane(
            repo,
            at(a, a.find('46', verse)),
            old,
            ReaderSync.address,
          );
          expect(p.row, old.row);
          expect(p.status, status);
          expect(
            p.proof,
            contains(verse == '1' ? '26:1 주소는 판본상 부재' : '독립 구간 없음'),
          );
          expect(p.addressRows, isEmpty);
        }
      }
    }
  });
  test('LXX 별도 책과 문자 절, WEB↔LXX 및 신약 WEB→OSHB는 자동 이동하지 않는다', () async {
    final o = ReaderPane(await repo.load('OSHB', 'Gen'), 4);
    final w = ReaderPane(await repo.load('WEB', 'GEN'), 4);
    for (final code in ['GEN', 'ESG', 'DAG', 'EZR', 'PRO', 'PSA']) {
      final l = await repo.load('LXX', code);
      final i = code == 'PSA'
          ? l.find('151', '1')
          : code == 'GEN'
          ? l.rows.indexWhere((v) => int.tryParse(v.verse) == null)
          : 0;
      expect(i, greaterThanOrEqualTo(0));
      for (final p in [o, w]) {
        for (final (src, dst) in [
          (at(l, i), p),
          (at(p.book, 1), ReaderPane(l, i)),
        ]) {
          final r = await syncedPane(repo, src, dst, ReaderSync.address);
          expect(r.row, dst.row);
          expect(r.book, same(dst.book));
          expect(r.addressRows, isEmpty);
          expect(r.marks, isEmpty);
        }
      }
    }
    final nt = await repo.load('WEB', 'MAT');
    final r = await syncedPane(repo, at(nt, 0), o, ReaderSync.address);
    expect(r.row, 4);
    expect(r.addressRows, isEmpty);
    expect(r.status, contains('대상 책 미확인'));
  });
  test('시편 세 창에서 출발 기준과 직접 연결이 독립적이며 추가·교체 시 선택을 보존한다', () async {
    final c = await opened('Ps');
    final a = c.state.panes.first.book;
    await c.select(0, a.find('104', '29'));
    await c.open(2, 'LXX');
    final direct = c.state.panes[2];
    expect(direct.current.ref, '103:29');
    expect(direct.status, '확인됨');
    expect(c.state.panes[1].current.ref, '104:29');
    expect(c.state.panes[1].status, addressOnlyStatus);
    await c.select(1, c.state.panes[1].book.find('104', '30'));
    expect(c.state.panes.first.current.ref, '104:30');
    expect(c.state.panes.first.marks, isEmpty);
    expect(c.state.panes[2].current.ref, '103:29');
    expect(c.state.panes[2].status, '대응 미확인');
    final marks = c.state.panes[1].marks;
    await c.open(2, 'OSHB');
    expect(c.state.active, 1);
    expect(c.state.panes[1].marks, marks);
    expect(c.state.panes[2].current.ref, '104:30');
    expect(c.state.panes[2].status, addressOnlyStatus);
  });
  test('연속·복수 선택과 보류 장의 양끝, 부분 대응·후보 보존', () async {
    final c = await opened('Gen');
    final g = c.state.panes.first.book;
    await c.select(0, 4, start: 0, end: 1);
    expect(c.state.panes.last.addressRows, {4});
    expect(c.state.panes.last.marks, isEmpty);
    await c.select(0, 6, append: true);
    expect(c.state.panes.last.addressRows, {4, 6});
    final edge = g.find('31', '1');
    await c.chooseRange(0, edge - 1, edge, append: false);
    expect(c.state.panes.last.row, 6);
    expect(c.state.panes.last.status, hold);
    expect(c.state.panes.last.addressRows, isEmpty);
    await c.select(0, g.find('32', '1'));
    expect(c.state.panes.last.row, 6);
    await c.select(0, g.find('33', '1'));
    expect(c.state.panes.last.current.ref, '33:1');
    await c.open(0, 'OSHB', 'Num');
    final n = c.state.panes.first.book;
    for (final chapter in ['25', '26']) {
      await c.select(0, n.find(chapter, '1'));
      expect(c.state.panes.last.status, hold);
    }
    await c.open(0, 'OSHB', 'Joel');
    final j = c.state.panes.first.book.find('3', '1');
    await c.select(0, j, start: 0, end: 1);
    expect(c.state.panes.last.status, contains('후보'));
    expect(c.state.panes.last.addressRows, isEmpty);
    await c.chooseRange(0, j - 1, j, append: false);
    expect(c.state.panes.last.status, '부분 대응');
    expect(c.state.panes.last.current.ref, '2:28');
    expect(c.state.panes.last.addressRows, isEmpty);
  });
  test('중복 책, 자료 버전·분석 변경, 절 누락·중복은 위치 유지', () async {
    final o = await repo.load('OSHB', 'Gen'), w = await repo.load('WEB', 'GEN');
    for (final (a, b) in [(o, w), (w, o)]) {
      final old = ReaderPane(b, 4);
      ReadingBook changed(
        ReadingBook book, {
        String? version,
        String? parsing,
        List<Passage>? rows,
      }) => ReadingBook(
        book.edition,
        book.code,
        version ?? book.version,
        book.source,
        rows ?? book.rows,
        parsing ?? book.parsing,
        book.schema,
      );
      for (final (src, r, why) in [
        (changed(a, version: 'other'), repo, '판본 변경'),
        (changed(a, parsing: 'other'), repo, '판본 변경'),
        (a, _Modified(changed(b, version: 'other')), '판본 변경'),
        (a, _Modified(changed(b, parsing: 'other')), '판본 변경'),
        (a, _Modified(changed(b, rows: b.rows.skip(1).toList())), '해당 장절 없음'),
        (a, _Modified(changed(b, rows: [b.rows.first, ...b.rows])), '중복 주소'),
        (changed(a, rows: [a.rows.first, ...a.rows]), repo, '중복 주소'),
        (a, _Modified(a, duplicate: true), '출발 책 미확인'),
        (a, _Modified(b, duplicate: true), '대상 책 미확인'),
      ]) {
        final p = await syncedPane(r, at(src, 0), old, ReaderSync.address);
        expect(p.book, same(b));
        expect(p.row, 4);
        expect(p.status, contains(why));
        expect(p.addressRows, isEmpty);
        expect(p.marks, isEmpty);
      }
    }
  });
  test('세 동기화 방식·복귀·재실행과 WEB에서 따라온 원전 번역 차단', () async {
    final prefs = MemoryPosition();
    final c = await opened('Gen', prefs);
    await c.select(1, 4);
    expect(c.state.panes.first.addressRows, {4});
    expect(
      () => translationSelection(c.state.panes.first),
      throwsA(isA<ReaderError>()),
    );
    await c.setSync(ReaderSync.off);
    await c.select(1, 6);
    expect(c.state.panes.first.row, 4);
    await c.setSync(ReaderSync.verified);
    expect(c.state.panes.first.row, 4);
    await c.setSync(ReaderSync.address);
    expect(c.state.panes.first.addressRows, {6});
    await c.select(0, 6);
    expect(translationSelection(c.state.panes.first).single.edition, 'OSHB');
    c.back();
    expect(c.state.panes.first.addressRows, {6});
    await c.chooseRange(1, 5, 7, append: false);
    c.focusAddress(0, 7);
    c.tab = 0;
    await c.persist();
    final again = ReaderController(repo, preferences: prefs);
    addTearDown(again.dispose);
    await again.start();
    expect(again.restoreNotice, isNull);
    expect(again.state.active, 1);
    expect(again.tab, 0);
    final pane = again.state.panes.first;
    expect(pane.row, 7);
    expect(pane.addressRows, {5, 6, 7});
    expect(pane.marks, isEmpty);
    expect(() => translationSelection(pane), throwsA(isA<ReaderError>()));
  });
  for (final narrow in [false, true]) {
    testWidgets('구약 창세기 안내와 보류 사유, 좁은 창 $narrow', (t) async {
      final book = (await t.runAsync(() => repo.load('OSHB', 'Gen')))!;
      await t.binding.setSurfaceSize(
        narrow ? const Size(360, 640) : const Size(1366, 768),
      );
      addTearDown(() => t.binding.setSurfaceSize(null));
      await t.pumpWidget(
        MaterialApp(
          theme: narrow ? ThemeData.dark() : ThemeData.light(),
          home: ScriptureScreen.fromOccurrence(
            source: repo,
            initial: at(book, 4),
          ),
        ),
      );
      await t.pumpAndSettle();
      final c = t
          .widget<TranslationWorkspace>(find.byType(TranslationWorkspace))
          .reader;
      await t.runAsync(() => c.open(1, 'WEB'));
      await t.pumpAndSettle();
      await t.tap(find.byTooltip('열린 판본 목록'));
      await t.pumpAndSettle();
      final option = find.byKey(const ValueKey('reader-option-1'));
      await t.ensureVisible(option);
      await t.pumpAndSettle();
      await t.tap(option);
      await t.pumpAndSettle();
      expect(find.text(addressOnlyStatus), findsOneWidget);
      expect(c.state.panes.last.current.ref, '1:5');
      await t.runAsync(() => c.select(0, book.find('32', '1')));
      await t.pumpAndSettle();
      expect(find.text(hold), findsOneWidget);
      expect(c.state.panes.last.current.ref, '1:5');
      expect(c.state.panes.last.addressRows, isEmpty);
      expect(t.takeException(), isNull);
    });
  }
}
