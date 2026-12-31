// P-4 신약 3판본 검증. reader_address_trial.dart와 같은 격리 v3 자료를 쓴다.
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:reshet_app/ui/scripture_screen.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:reshet_app/data/repositories/scripture_repository.dart';
import 'package:reshet_app/ui/reader_address.dart';
import 'package:reshet_app/ui/reader_controller.dart';
import 'package:reshet_app/ui/translation_workspace.dart';
import 'reader_address_trial.dart' show MemoryPosition, repo, start, at;

// 앱의 책 코드 변환과 독립적으로 원자료 순서에서 기대값을 구성한다.
final books = {
  'SBL':
      'Matt Mark Luke John Acts Rom 1Cor 2Cor Gal Eph Phil Col 1Thess 2Thess 1Tim 2Tim Titus Phlm Heb Jas 1Pet 2Pet 1John 2John 3John Jude Rev'
          .split(' '),
  'RP':
      'MAT MAR LUK JOH ACT ROM 1CO 2CO GAL EPH PHP COL 1TH 2TH 1TI 2TI TIT PHM HEB JAM 1PE 2PE 1JO 2JO 3JO JUD REV'
          .split(' '),
  'WEB':
      'MAT MRK LUK JHN ACT ROM 1CO 2CO GAL EPH PHP COL 1TH 2TH 1TI 2TI TIT PHM HEB JAS 1PE 2PE 1JN 2JN 3JN JUD REV'
          .split(' '),
};

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(repo.open);
  for (final (left, right, counts) in [
    ('SBL', 'RP', [7, 15844, 33, 0]),
    ('SBL', 'WEB', [0, 15846, 35, 4]),
    ('RP', 'WEB', [2, 15912, 1, 0]),
  ]) {
    test(
      '$left ↔ $right · 27권 전수 이동과 구간·상태',
      () async {
        final totals = [0, 0, 0, 0];
        for (var j = 0; j < 27; j++) {
          final a = await repo.load(left, books[left]![j]);
          final b = await repo.load(right, books[right]![j]);
          for (final (src, dst) in [(a, b), (b, a)]) {
            final lookup = {for (final (i, v) in dst.rows.indexed) v.ref: i};
            expect(lookup.length, dst.rows.length);
            final old = ReaderPane(dst, 2);
            for (final (i, v) in src.rows.indexed) {
              final result = await syncedPane(
                repo,
                at(src, i),
                old,
                ReaderSync.address,
              );
              final key = '${src.edition}.${src.code}.${v.ref}';
              final row = lookup[v.ref];
              if (result.book != dst || result.candidates.isNotEmpty) fail(key);
              final spans = switch ((key, dst.edition)) {
                ('SBL.2Cor.13:12', 'RP') => [('13:12', 0, 5), ('13:13', 0, 5)],
                ('SBL.2Cor.13:13', 'RP') => [('13:14', 0, 20)],
                ('RP.2CO.13:12', 'SBL') => [('13:12', 0, 5)],
                ('RP.2CO.13:13', 'SBL') => [('13:12', 5, 10)],
                ('RP.2CO.13:14', 'SBL') => [('13:13', 0, 20)],
                ('RP.1PE.1:22', 'SBL') => [
                  ('1:22', 0, 9),
                  ('1:22', 9, 13),
                  ('1:22', 13, 17),
                ],
                ('SBL.1Pet.1:22', 'RP') => [
                  ('1:22', 0, 9),
                  ('1:22', 11, 15),
                  ('1:22', 16, 20),
                ],
                ('RP.2CO.13:14', 'WEB') ||
                ('WEB.2CO.13:14', 'RP') => [('13:14', 0, 21)],
                _ => <(String, int, int)>[],
              };
              if (spans.isNotEmpty) {
                totals[0]++;
                final partial =
                    dst.edition == 'SBL' &&
                    (key == 'RP.2CO.13:14' || key == 'RP.1PE.1:22');
                expect(result.status, partial ? '부분 대응' : '확인됨', reason: key);
                expect(result.current.ref, spans.first.$1);
                expect(result.addressRows, isEmpty);
                expect([
                  for (final r in result.marks)
                    (dst.rows[r.row].ref, r.start, r.end),
                ], spans);
                continue;
              }
              if (result.marks.isNotEmpty) fail('임의 선택 $key');
              final hold =
                  left == 'SBL' &&
                  right == 'WEB' &&
                  books['WEB']![j] == '2CO' &&
                  (v.ref == '13:12' || v.ref == '13:13');
              if (row == null || hold) {
                totals[hold ? 3 : 2]++;
                expect(result.row, old.row, reason: key);
                expect(result.addressRows, isEmpty);
                expect(
                  result.status,
                  hold ? '절 구분이 다름 · 위치 유지' : '해당 장절 없음 · 위치 유지',
                  reason: key,
                );
              } else {
                totals[1]++;
                if (result.row != row ||
                    result.status != addressOnlyStatus ||
                    result.addressRows.length != 1 ||
                    !result.addressRows.contains(row)) {
                  fail('주소 이동 $key');
                }
                if (v.units.isEmpty) {
                  expect(result.proof, dst.edition == 'WEB' ? '각주만 있음' : '빈 절');
                }
              }
            }
          }
        }
        expect(totals, counts);
      },
      timeout: const Timeout(Duration(minutes: 3)),
    );
  }

  test('분절·부분 대응과 미연결 선택은 주소 이동보다 우선한다', () async {
    final c = await start();
    await c.open(2, 'SBL');
    await c.open(0, 'RP', '2CO');
    final rp = c.state.panes[0].book;
    final i = rp.find('13', '14');
    await c.select(0, i);
    expect(c.state.panes[1].status, '확인됨');
    expect(c.state.panes[2].status, '부분 대응');
    final s = c.state.panes[2].book;
    final k = s.find('13', '12');
    await c.select(2, k, start: 6, end: 8);
    expect(c.state.panes[0].status, contains('후보'));
    expect(c.state.panes[0].candidates.single.row, i - 1);
    expect(c.state.panes[1].current.ref, '13:14');
    expect(c.state.panes[1].status, contains('절 구분'));
    await c.chooseRange(2, k - 1, k, append: false);
    expect(c.state.panes[0].marks.map((r) => r.row), [i - 2, i - 1]);
    expect(c.state.panes[0].status, '부분 대응');
    expect(c.state.panes[0].addressRows, isEmpty);
    expect(c.state.panes[1].status, contains('절 구분'));
    expect(c.state.panes[1].addressRows, isEmpty);
    await c.select(0, i, start: 20, end: 21);
    expect(c.state.panes[2].status, contains('범위 밖'));
    expect(c.state.panes[1].status, contains('후보'));
    await c.open(0, 'RP', '1PE');
    final j = c.state.panes.first.book.find('1', '22');
    for (final (start, end) in [(9, 11), (15, 16)]) {
      await c.select(0, j - 1);
      await c.select(0, j, start: start, end: end, append: true);
      final last = c.state.panes.last;
      expect(last.current.ref, '1:21');
      expect(last.status, contains('범위 밖'));
      expect(last.marks, isEmpty);
      expect(last.addressRows, isEmpty);
      expect(c.state.panes[1].addressRows.length, 2);
      await c.select(0, j, start: start, end: end);
      expect(c.state.panes.last.status, contains('범위 밖'));
    }
  });

  test('요 7~8장 경계와 섞인 범위에서 없는 주소를 보충하지 않는다', () async {
    final c = await start();
    await c.open(2, 'SBL');
    expect(c.state.panes.last.book.code, 'Matt');
    await c.open(2, 'SBL', 'John');
    expect(c.state.panes.last.book.code, 'John');
    final n = c.state.panes[2].book.find('7', '52');
    expect(n, greaterThanOrEqualTo(0));
    await c.select(2, n);
    await c.step(2, 1);
    for (final p in c.state.panes) {
      expect(p.current.ref, '8:12');
    }
    final rp = c.state.panes.first.book;
    await c.chooseRange(
      0,
      rp.find('7', '52'),
      rp.find('8', '12'),
      append: false,
    );
    final last = c.state.panes.last;
    expect(last.addressRows, {n, n + 1});
    expect(last.proof, contains('없는 장절 12곳'));
    expect(c.state.panes[1].addressRows.length, 14);
    await c.select(0, rp.find('7', '53'));
    expect(c.state.panes.last.current.ref, '7:52');
    expect(c.state.panes.last.status, contains('해당 장절 없음'));
  });

  test('세 창 출발점·복귀·늦은 요청·재실행과 자동 주소 번역 차단', () async {
    final prefs = MemoryPosition();
    final c = await start(prefs);
    await c.open(2, 'SBL');
    for (final i in [2, 1, 0, 1, 2]) {
      await c.select(i, 5 + i);
      expect(c.state.active, i);
      for (final (j, p) in c.state.panes.indexed) {
        expect(p.current.ref, '1:${6 + i}');
        if (i == j && i != 1) {
          expect(translationSelection(p).single.edition, p.book.edition);
        } else {
          expect(() => translationSelection(p), throwsA(isA<ReaderError>()));
        }
      }
    }
    final before = c.state;
    await c.select(0, 9);
    c.back();
    expect(c.state, before);
    await Future.wait([c.open(2, 'SBL', 'Mark'), c.open(2, 'SBL', 'Luke')]);
    expect(c.state.panes.map((p) => p.book.code), ['LUK', 'LUK', 'Luke']);
    await c.select(1, 4);
    c.tab = 2;
    await c.persist();
    final raw = jsonDecode(prefs.value!);
    expect(raw['panes'][2]['ranges'], isEmpty);
    final restored = ReaderController(repo, preferences: prefs);
    addTearDown(restored.dispose);
    await restored.start();
    expect(restored.state.active, 1);
    expect(restored.tab, 2);
    expect(restored.state.panes.last.addressRows, {4});
    expect(
      () => translationSelection(restored.state.panes.last),
      throwsA(isA<ReaderError>()),
    );
    await restored.setSync(ReaderSync.verified);
    await restored.select(2, 7);
    expect(restored.state.panes.first.current.ref, '1:5');
    await restored.setSync(ReaderSync.off);
    await restored.select(1, 8);
    expect(restored.state.panes.last.current.ref, '1:8');
  });

  test('SBL 버전·분석·중복과 별도 판본은 주소 동기화를 제한한다', () async {
    final b = await repo.load('SBL', 'Matt');
    final old = ReaderPane(await repo.load('RP', 'MAT'), 4);
    for (final (version, parsing, rows) in [
      ('changed', '', b.rows),
      (b.version, 'other', b.rows),
      (b.version, '', [b.rows.first, ...b.rows]),
    ]) {
      final fake = ReadingBook(
        'SBL',
        b.code,
        version,
        b.source,
        rows,
        parsing,
        b.schema,
      );
      final result = await syncedPane(
        repo,
        at(fake, 0),
        old,
        ReaderSync.address,
      );
      expect(result.row, old.row);
      expect(result.status, contains(rows == b.rows ? '판본 변경' : '중복 주소'));
      expect(result.addressRows, isEmpty);
    }
    for (final name in readingNames.keys) {
      expect(supportsAddressSync('SBL', name), name == 'RP' || name == 'WEB');
      expect(supportsAddressSync(name, 'SBL'), name == 'RP' || name == 'WEB');
    }
    final gen = await repo.load('WEB', 'GEN');
    final result = await syncedPane(
      repo,
      at(gen, 0),
      ReaderPane(b, 4),
      ReaderSync.address,
    );
    expect(result.row, 4);
    expect(result.status, contains('대상 책 미확인'));
  });
  for (final narrow in [false, true]) {
    testWidgets('SBL 기준 세 판본 분절 안내와 직접 대응 · 좁은 창 $narrow', (t) async {
      final sbl = (await t.runAsync(() => repo.load('SBL', '2Cor')))!;
      final pane = at(sbl, sbl.find('13', '12'));
      await t.binding.setSurfaceSize(
        narrow ? const Size(360, 640) : const Size(1366, 768),
      );
      addTearDown(() => t.binding.setSurfaceSize(null));
      await t.pumpWidget(
        MaterialApp(
          theme: narrow ? ThemeData.dark() : ThemeData.light(),
          home: ScriptureScreen.fromOccurrence(source: repo, initial: pane),
        ),
      );
      await t.pumpAndSettle();
      final c = t
          .widget<TranslationWorkspace>(find.byType(TranslationWorkspace))
          .reader;
      await t.runAsync(() => c.open(1, 'RP'));
      c.tab = 1;
      await t.pumpAndSettle();
      expect(c.state.panes[1].marks.length, 2);
      expect(find.text('확인됨'), findsOneWidget);
      c.tab = 2;
      await t.runAsync(() => c.open(2, 'WEB'));
      await t.pumpAndSettle();
      expect(find.text('절 구분이 다름 · 위치 유지'), findsOneWidget);
      await t.tap(find.byTooltip('동기화 방식 선택'));
      await t.pumpAndSettle();
      expect(find.textContaining('SBLGNT·RP 기본판·WEB 신약'), findsOneWidget);
      expect(t.takeException(), isNull);
    });
  }
}
