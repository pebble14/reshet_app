// 생성한 격리 자료를 사용한다. 개발 캐시와 실제 작업 DB에는 접근하지 않는다.
import 'dart:io';
import 'package:flutter/services.dart';
import 'package:reshet_app/ui/reader_book_names.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:reshet_app/data/repositories/scripture_repository.dart';
import 'package:reshet_app/ui/reader_controller.dart';
import 'package:reshet_app/ui/scripture_screen.dart';

final folder = Directory('build/reader_trial_v3/scripture');
final repo = ScriptureRepository(folder);

Future<ReaderPane> get(String key) async {
  final parts = key.split('.');
  final b = await repo.load(parts[0], parts[1]);
  final i = b.find(parts[2], parts[3]);
  expect(i, greaterThanOrEqualTo(0), reason: key);
  final p = ReaderPane(b, i);
  return ReaderPane(b, i, marks: [p.whole(i)]);
}

String address(ReaderPane p, int i) =>
    '${p.book.edition}.${p.book.code}.${p.book.rows[i].chapter}.${p.book.rows[i].verse}';
Future<ReaderPane> compare(String a, String b, {int? start, int? end}) async {
  final p = await get(a);
  return comparePassage(
    repo,
    start == null
        ? p
        : ReaderPane(
            p.book,
            p.row,
            marks: [(row: p.row, start: start, end: end!)],
          ),
    await get(b),
  );
}

// 위젯 시험에서는 실제 디스크에서 미리 읽은 책을 제공한다.
class Prepared extends ScriptureRepository {
  Prepared(this.data) : super(folder);
  final Map<String, ReadingBook> data;
  @override
  Future<void> open() async {}
  @override
  List<String> books(String edition) => [data[edition]!.code];
  @override
  Future<ReadingBook> load(String edition, [String? book]) async =>
      data[edition]!;
}

void main() {
  setUpAll(repo.open);
  test('예레미야 두 장 선택과 순서, 부분 해제 및 전체 해제, 복귀', () async {
    final c = ReaderController(repo);
    addTearDown(c.dispose);
    await c.start();
    await c.open(0, 'OSHB', 'Jer');
    await c.open(1, 'LXX', 'JER');
    final b = c.state.panes.first.book;
    final a = b.find('45', '1'), z = b.find('46', '2');
    await c.chooseRange(0, a, a, append: false);
    expect(c.state.panes.first.visibleRows, contains(b.find('45', '5')));
    await c.chooseRange(0, z, z, append: true);
    ReaderPane dest() => c.state.panes.last;
    expect(dest().marks.map((m) => dest().book.rows[m.row].ref), [
      '26:2',
      '51:31',
    ]);
    await c.removeSelection(0, c.state.panes.first.marks.last);
    expect(dest().current.ref, '51:31');
    await c.removeSelection(0);
    expect(dest().marks, isEmpty);
    expect(c.state.panes.first.marks, isEmpty);
    c.back();
    expect(dest().marks, hasLength(1));
    await c.chooseRange(0, a, z, append: false);
    expect(c.state.panes.first.marks.length, z - a + 1);
    expect(dest().status, '부분 대응');
    expect(() => c.chooseRange(0, z, a, append: false), throwsArgumentError);
  });
  testWidgets('장 전체 스크롤, 선택 추가, 범위 읽기와 해제', (w) async {
    w.view.physicalSize = const Size(480, 720);
    w.view.devicePixelRatio = 1;
    addTearDown(w.view.resetPhysicalSize);
    addTearDown(w.view.resetDevicePixelRatio);
    final b = (await w.runAsync(() => repo.load('OSHB', 'Jer')))!;
    final sample = ReadingBook(
      'OSHB',
      'Jer',
      b.version,
      b.source,
      b.rows.sublist(b.find('45', '1'), b.find('47', '1')),
    );
    await w.pumpWidget(
      MaterialApp(
        home: ScriptureScreen(repository: Prepared({'OSHB': sample})),
      ),
    );
    await w.pumpAndSettle();
    Future<void> tap(Finder f) async {
      await w.tap(f);
      await w.pumpAndSettle();
    }

    await tap(find.text('예레미야 45:1'));
    await tap(find.text('선택 추가'));
    await tap(find.byKey(const ValueKey('시작 장')));
    await tap(find.text('46장').last);
    await tap(find.byKey(const ValueKey('시작 절')));
    await tap(find.text('2').last);
    await tap(find.text('추가'));
    expect(find.text('45:1'), findsOneWidget);
    expect(find.text('46:2'), findsOneWidget);
    expect(find.text('예레미야 46:2').hitTestable(), findsOneWidget);
    await tap(find.byTooltip('전체 해제'));
    expect(find.byType(InputChip), findsNothing);
    await tap(find.text('범위 읽기'));
    await tap(find.byKey(const ValueKey('끝 절')));
    await tap(find.text('4').last);
    await tap(find.text('읽기'));
    expect(find.byType(InputChip), findsNWidgets(3));
    expect(find.text('46:4'), findsOneWidget);
    await w.drag(find.byType(CustomScrollView).first, const Offset(0, -600));
    await w.pumpAndSettle();
    await tap(find.text('46:2'));
    expect(find.text('예레미야 46:2').hitTestable(), findsOneWidget);
    await tap(find.byTooltip('46:2 해제'));
    expect(find.text('46:2'), findsNothing);
    await w.pumpAndSettle();
    expect(w.takeException(), isNull);
  });
  test('책 표시와 판본별 식별자', () {
    for (final edition in readingNames.keys) {
      for (final code in repo.books(edition)) {
        expect(readerBookName(code), isNot(code));
      }
    }
    for (final code in ['2Cor', '2CO', '2Co']) {
      expect(readerBookName(code), '고린도후서');
    }
    expect(readerBookName('UNKNOWN'), 'UNKNOWN');
  });
  testWidgets('고후 부분 선택 후보와 Shift 범위 확정, 직접 열기', (w) async {
    w.view.physicalSize = const Size(1360, 930);
    w.view.devicePixelRatio = 1;
    addTearDown(w.view.resetPhysicalSize);
    addTearDown(w.view.resetDevicePixelRatio);
    final a = (await w.runAsync(() => get('SBL.2Cor.13.12')))!;
    final b = (await w.runAsync(() => get('RP.2CO.13.12')))!;
    ReadingBook sample(ReaderPane p, int count) => ReadingBook(
      p.book.edition,
      p.book.code,
      p.book.version,
      p.book.source,
      p.book.rows.sublist(p.row, p.row + count),
    );
    await w.pumpWidget(
      MaterialApp(
        home: ScriptureScreen(
          repository: Prepared({
            'OSHB': sample(a, 1),
            'SBL': sample(a, 1),
            'RP': sample(b, 3),
          }),
        ),
      ),
    );
    await w.pumpAndSettle();
    Future<void> tap(Finder f) async {
      await w.tap(f);
      await w.pumpAndSettle();
    }

    await tap(find.text('＋ 비교 판본'));
    await tap(find.text('RP 2018–2023').last);
    Finder token(int n) => find.byKey(ValueKey('token-0-0-$n'));
    await tap(token(9));
    expect(find.text('후보 · 위치 유지'), findsOneWidget);
    await tap(find.text('후보 열기 · 고린도후서 13:13'));
    expect(find.text('확인됨'), findsOneWidget);
    await tap(token(5));
    await w.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
    await tap(token(9));
    await w.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
    expect(find.text('후보 · 위치 유지'), findsNothing);
    expect(find.text('확인됨'), findsOneWidget);
    expect(find.textContaining('RP 2018–2023 · 13:13'), findsOneWidget);
  });
  test('전체 색인과 각주·원문 위치', () async {
    final counts = <String, int>{};
    var notes = 0, titles = 0, books = 0;
    final gaps = <String>[];
    for (final e in readingNames.keys) {
      for (final code in repo.books(e)) {
        final b = await repo.load(e, code);
        books++;
        for (final row in b.rows) {
          if (row.verse != 'd') counts[e] = (counts[e] ?? 0) + 1;
          if (e == 'WEB') {
            if (row.verse == 'd' && code == 'PSA' && row.chapter == '119') {
              expect(row.occurrence, ++titles);
            }
            if (row.status == '각주만 있음') {
              gaps.add('$code.${row.chapter}.${row.verse}');
            }
            notes += row.notes.length;
          }
        }
      }
    }
    expect(titles, 22);
    expect(notes, 1231);
    expect(
      gaps,
      unorderedEquals([
        'LUK.17.36',
        'ACT.8.37',
        'ACT.15.34',
        'ACT.24.7',
        'ROM.16.25',
      ]),
    );
    expect(counts, {
      'OSHB': 23213,
      'RP': 7957,
      'RP_PA': 12,
      'RP_ACT24': 3,
      'RP_var': 7957,
      'RP_var_PA': 12,
      'RP_var_ACT24': 3,
      'WEB': 31103,
      'LXX': 28597,
      'SBL': 7927,
      'TAGNT': 7942,
      'TAG_SBL': 7917,
      'TAG_Byz': 7954,
    });
    expect(books, 323);
  }, timeout: const Timeout(Duration(minutes: 2)));

  test('4단계 장 이동·표제·경계와 단락의 양방향 대조', () async {
    for (final (a, b) in [
      ('OSHB.Ps.104.29', 'LXX.PSA.103.29'),
      ('OSHB.Ps.104.30', 'LXX.PSA.103.30'),
      ('OSHB.Ps.42.1', 'LXX.PSA.41.1'),
      ('OSHB.Ps.42.2', 'LXX.PSA.41.2'),
      ('OSHB.Ps.42.1', 'WEB.PSA.42.d'),
      ('OSHB.Ps.42.2', 'WEB.PSA.42.1'),
      ('OSHB.Joel.3.1', 'WEB.JOL.2.28'),
      ('OSHB.Joel.3.2', 'WEB.JOL.2.29'),
      ('OSHB.Deut.23.26', 'WEB.DEU.23.25'),
      ('OSHB.Deut.23.25', 'WEB.DEU.23.24'),
      ('OSHB.Jer.45.1', 'LXX.JER.51.31'),
      ('OSHB.Jer.46.2', 'LXX.JER.26.2'),
      ('OSHB.Jer.49.35', 'LXX.JER.25.15'),
      ('RP.2CO.13.14', 'WEB.2CO.13.14'),
      ('RP.1PE.1.22', 'TAG_Byz.1Pe.1.22'),
      ('SBL.1Pet.1.22', 'TAG_SBL.1Pe.1.22'),
      ('OSHB.Jer.46.25', 'LXX.JER.26.25'),
      ('OSHB.Jer.46.27', 'LXX.JER.26.27'),
    ]) {
      for (final (src, dst) in [(a, b), (b, a)]) {
        final result = await compare(src, dst);
        expect(result.status, '확인됨', reason: src);
        expect(address(result, result.marks.single.row), dst);
      }
    }
  });
  test('예레미야 순서와 비연속 구간 및 제한된 대응 부재', () async {
    final first = await get('OSHB.Jer.45.1');
    final selection = ReaderPane(
      first.book,
      first.row,
      marks: [
        ...first.marks,
        ...(await get('OSHB.Jer.46.2')).marks,
        ...(await get('OSHB.Jer.49.35')).marks,
      ],
    );
    final r = await comparePassage(repo, selection, await get('LXX.PSA.41.1'));
    expect(r.marks.map((s) => r.book.rows[s.row].ref), [
      '25:15',
      '26:2',
      '51:31',
    ]);
    expect(r.contextRows.length, 9);
    expect(
      (await compare('OSHB.Jer.46.26', 'LXX.JER.26.2')).status,
      startsWith('대응 없음'),
    );
    expect((await compare('OSHB.Jer.46.1', 'LXX.JER.26.2')).status, '대응 미확인');
    expect(r.book.find('26', '1'), -1);
  });
  test('합절 분절과 축도·태그 읽기', () async {
    for (final (a, b) in [('SBL.2Cor', 'RP.2CO'), ('TAG_SBL.2Co', 'WEB.2CO')]) {
      final r = await compare('$a.13.12', '$b.13.14');
      expect(r.marks.map((s) => r.book.rows[s.row].verse), ['12', '13']);
      for (final (n, i) in [(12, 0), (13, 5)]) {
        final back = await compare('$b.13.$n', '$a.13.13');
        expect(back.current.verse, '12');
        expect(back.marks.single.start, i);
        expect(back.marks.single.end, i + 5);
        expect(
          (await compare(
            '$a.13.12',
            '$b.13.14',
            start: i,
            end: i + 5,
          )).current.verse,
          '$n',
        );
      }
      final pending = await compare('$a.13.12', '$b.13.14', start: 6, end: 8);
      expect(pending.current.verse, '14');
      expect(pending.marks, isEmpty);
      expect(
        pending.candidateBook!.rows[pending.candidates.single.row].verse,
        '13',
      );
    }
    final blessing = await compare('SBL.2Cor.13.13', 'RP.2CO.13.12');
    expect(blessing.current.verse, '14');
    expect(blessing.marks.single.end, 20);
    expect((await compare('RP.2CO.13.14', 'SBL.2Cor.13.12')).status, '부분 대응');
  });
  test('같은 절의 판본별 구간 분리', () async {
    final r = await compare('SBL.1Pet.1.22', 'RP.1PE.1.21');
    expect(r.marks.map((m) => (m.start, m.end)), [(0, 9), (11, 15), (16, 20)]);
    expect((await compare('RP.1PE.1.22', 'SBL.1Pet.1.21')).status, '부분 대응');
    expect(
      (await compare('RP.1PE.1.22', 'SBL.1Pet.1.21', start: 9, end: 11)).marks,
      isEmpty,
    );
  });
  test('빈 절과 각주 전용 주소, 별도 읽기', () async {
    for (final ref in ['LUK.17.36', 'ACT.8.37', 'ACT.15.34', 'ACT.24.7']) {
      expect((await get('RP.$ref')).current.status, '빈 절');
      final web = (await get('WEB.$ref')).current;
      expect(web.status, '각주만 있음');
      expect(web.notes.single, isNotEmpty);
    }
    expect((await get('RP_ACT24.ACT.24.7')).current.status, '본문');
    expect((await get('RP_PA.JOH.7.53')).current.status, '본문');
    expect((await get('LXX.PSA.115.4a')).current.label, '4a');
    expect(
      (await get('WEB.GEN.1.1')).current.units.join(' '),
      startsWith('In the beginning,'),
    );
  });
  test('독립 이동·재동기화·복귀·늦은 요청', () async {
    final c = ReaderController(repo);
    addTearDown(c.dispose);
    await c.start();
    await c.open(1, 'WEB', 'GEN');
    await c.open(0, 'OSHB', 'Joel');
    final a = c.state.panes.first.book.find('3', '1');
    await c.select(0, a);
    expect(c.state.panes.last.current.ref, '2:28');
    final before = c.state;
    await c.toggle();
    await c.step(1, 1);
    expect(c.state.panes.first.current.ref, '3:1');
    await c.toggle();
    expect(c.state.panes.first.current.ref, '3:2');
    c.back();
    c.back();
    c.back();
    expect(c.state, before);
    await Future.wait([c.open(0, 'SBL', 'Matt'), c.open(0, 'RP', '1PE')]);
    expect(c.state.panes.first.book.code, '1PE');
  });
  test('입력 버전 교체 시 이전 범위를 강제로 연결하지 않는다', () async {
    final p = await get('OSHB.Ps.104.29');
    final old = await get('LXX.PSA.41.2');
    final changed = ReadingBook(
      'OSHB',
      'Ps',
      'new',
      p.book.source,
      p.book.rows,
    );
    final result = await comparePassage(
      repo,
      ReaderPane(changed, p.row, marks: p.marks),
      old,
    );
    expect(result.status, contains('판본 변경'));
    expect(result.current, old.current);
    expect(result.marks, isEmpty);
    final missing = await compare('OSHB.Jer.46.1', 'LXX.PSA.41.2');
    expect(missing.proof, contains('주소는 판본상 부재'));
    expect(missing.status, '대응 미확인');
  });
  test('선택을 전파하지 않으며 확인되지 않은 같은 번호로 건너뛰지 않는다', () async {
    final c = ReaderController(repo);
    addTearDown(c.dispose);
    await c.start();
    await c.open(1, 'LXX', 'PSA');
    await c.open(2, 'WEB', 'PSA');
    await c.open(0, 'OSHB', 'Ps');
    final ps = c.state.panes.first.book;
    await c.select(0, ps.find('42', '2'));
    expect(c.state.panes[1].current.ref, '41:2');
    expect(c.state.panes[2].current.ref, '42:1');
    await c.select(1, c.state.panes[1].book.find('41', '1'));
    expect(c.state.panes.first.current.ref, '42:1');
    expect(c.state.panes[2].current.ref, '42:1');
    expect(c.state.panes[2].marks, isEmpty);
    await c.select(0, ps.find('104', '28'));
    expect(c.state.panes[1].current.ref, '41:1');
    expect(c.state.panes[1].marks, isEmpty);
  });
  test('자료 누락과 해시 불일치 격리', () async {
    final dir = await Directory.systemTemp.createTemp('reader');
    addTearDown(() => dir.delete(recursive: true));
    final local = ScriptureRepository(dir);
    await expectLater(local.open(), throwsA(isA<ReaderError>()));
    for (final f in ['catalog.json', 'catalog.sha256', 'RP_1PE.gz']) {
      await File('${folder.path}/$f').copy('${dir.path}/$f');
    }
    await local.open();
    await expectLater(
      local.load('RP', 'MAT'),
      throwsA(predicate((e) => e.toString() == '파일 미설치')),
    );
    await File('${dir.path}/RP_MAT.gz').writeAsString('invalid');
    await expectLater(
      local.load('RP', 'MAT'),
      throwsA(predicate((e) => e.toString() == '해시 불일치')),
    );
    expect((await local.load('RP', '1PE')).code, '1PE');
  });

  testWidgets('각주 전용 절은 본문 없이 별도 창에서 읽는다', (tester) async {
    final src = (await tester.runAsync(() => get('WEB.ACT.24.7')))!;
    final row = src.current;
    final one = ReadingBook('WEB', 'ACT', src.book.version, src.book.source, [
      row,
    ]);
    await tester.pumpWidget(
      MaterialApp(
        home: ScriptureScreen(repository: Prepared({'OSHB': one, 'WEB': one})),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('각주만 있음'), findsOneWidget);
    expect(find.text(row.notes.single), findsNothing);
    await tester.tap(find.text('각주 열기 (1)'));
    await tester.pumpAndSettle();
    expect(find.text(row.notes.single), findsOneWidget);
    await tester.tap(find.text('닫기'));
    await tester.pumpAndSettle();
    expect(find.text(row.notes.single), findsNothing);
  });

  testWidgets('좁은 창과 넓은 창 · 판본 추가와 원위치 복귀', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(1280, 900);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    final ps = (await tester.runAsync(() => get('OSHB.Ps.104.29')))!;
    final lxx = (await tester.runAsync(() => get('LXX.PSA.103.29')))!;
    ReadingBook sample(ReaderPane p) => ReadingBook(
      p.book.edition,
      p.book.code,
      p.book.version,
      p.book.source,
      p.book.rows.sublist(p.row, p.row + 2),
    );
    await tester.pumpWidget(
      MaterialApp(
        home: ScriptureScreen(
          repository: Prepared({'OSHB': sample(ps), 'LXX': sample(lxx)}),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(
      Directionality.of(tester.element(find.text(ps.current.units.first))),
      TextDirection.rtl,
    );
    await tester.tap(find.text('시편 104:29'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('＋ 비교 판본'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Brenton · 칠십인역').last);
    await tester.pumpAndSettle();
    expect(find.text('확인됨'), findsOneWidget);
    expect(find.text('시편 103:29'), findsOneWidget);
    await tester.tap(find.byTooltip('다음 절').first);
    await tester.pumpAndSettle();
    expect(find.textContaining('칠십인역 · 103:30'), findsOneWidget);
    await tester.tap(find.byTooltip('선택 복귀'));
    await tester.pumpAndSettle();
    expect(find.textContaining('칠십인역 · 103:29'), findsOneWidget);
    tester.view.physicalSize = const Size(480, 720);
    await tester.pumpAndSettle();
    expect(find.text('시편 104:29'), findsOneWidget);
    expect(find.text('시편 103:29'), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
