import 'dart:io';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:reshet_app/data/repositories/reader_preferences.dart';
import 'package:reshet_app/data/repositories/reader_word_repository.dart';
import 'package:reshet_app/data/repositories/scripture_repository.dart';
import 'package:reshet_app/database/database_service.dart';
import 'package:reshet_app/domain/home/home_search_result_display_item.dart';
import 'package:reshet_app/domain/word/oshb_grammar.dart';
import 'package:reshet_app/ui/reader_controller.dart';
import 'package:reshet_app/ui/reader_word_sheet.dart';
import 'package:reshet_app/ui/scripture_screen.dart';
import 'package:reshet_app/ui/word_info_panel.dart';
import 'package:reshet_app/ui/word_explorer_screen.dart';
import 'strong_source_section_test.dart' as source_test show expand, follow;
import 'package:reshet_app/ui/word_graph_screen.dart';
import 'package:reshet_app/ui/approval_summary_screen.dart';

final folder = Directory('build/reader_trial_v3/scripture');
final repo = ScriptureRepository(folder);
const approvalFile = String.fromEnvironment('READER_APPROVAL_COPY');
final dbRoot = Directory('build/reader_word_tests');

class FakeWords extends ReaderWordRepository {
  @override
  Future<List<HomeSearchResultDisplayItem>> candidates(String code) async {
    if (code == 'G2') throw StateError('읽기 실패');
    return [
      if (code == 'G1')
        for (final s in ['가', '나'])
          HomeSearchResultDisplayItem(
            wordId: 'internal-$s',
            representativeSpelling: s,
          ),
    ];
  }
}

class MemoryBooks extends ScriptureRepository {
  MemoryBooks(this.book) : super(folder);
  final ReadingBook book;
  @override
  Future<void> open() async {}
  @override
  List<String> books(String edition) => [book.code];
  @override
  Future<ReadingBook> load(String edition, [String? code]) async => book;
}

class DiskPosition implements ReaderPreferences {
  final File file = File('build/reader_word_tests/position.json');
  @override
  Future<String?> read() async =>
      file.existsSync() ? file.readAsStringSync() : null;
  @override
  Future<void> write(String snapshot) async {
    file.writeAsStringSync(snapshot, flush: true);
  }
}

Future<void> until(WidgetTester tester, Finder f) async {
  for (int i = 0; i < 100; i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 30)),
    );
    await tester.pump(const Duration(milliseconds: 100));
    if (f.evaluate().isNotEmpty) return;
  }
  expect(f, findsWidgets);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const stage = String.fromEnvironment('READER_RESTART');
  if (stage.isNotEmpty) {
    test('별도 프로세스 위치 복원 $stage', () async {
      await dbRoot.create(recursive: true);
      final marker = File('build/reader_word_tests/marker.json');
      final store = DiskPosition();
      final c = ReaderController(repo, preferences: store);
      addTearDown(c.dispose);
      const original =
          '{"id":"P1","rev":3,"ranges":["Joel.2.27","Joel.3.1"],"text":"시험 표식"}';
      if (stage == 'save') {
        marker.writeAsStringSync(original);
        await c.start();
        await c.open(0, 'SBL', '2Cor');
        await c.open(1, 'RP', '2CO');
        final row = c.state.panes[0].book.find('13', '12');
        await c.select(0, row, start: 5, end: 10);
        c.offsets[c.state.panes.first] = 35;
        c.tab = 1;
        c.size = 25;
        await c.persist();
      } else {
        await c.start();
        expect(c.restoreNotice, isNull);
        expect(c.state.active, 0);
        expect(c.tab, 1);
        expect(c.size, 25);
        expect(c.offsets[c.state.panes.first], 35);
        expect(c.state.panes.first.current.ref, '13:12');
        expect(c.state.panes.first.marks.single.start, 5);
        expect(c.state.panes.first.marks.single.end, 10);
        expect(c.state.panes.last.current.ref, '13:13');
        expect(marker.readAsStringSync(), original);
      }
    });
    return;
  }
  late Directory isolated;
  setUpAll(() async {
    await repo.open();
    SharedPreferences.setMockInitialValues({});
    await DatabaseService.initialize();
    isolated = await Directory.systemTemp.createTemp('reader-word-');
    for (final suffix in ['seed', 'work']) {
      await File(
        approvalFile.isEmpty ? 'data/reshet_work.db' : approvalFile,
      ).copy('${isolated.path}/reshet_$suffix.db');
    }
    DatabaseService.setDataRootOverrideForTest(isolated.path);
    final db = await DatabaseService.openDatabaseFile();
    expect(File(db.path).absolute.parent.path, isolated.absolute.path);
  });
  tearDownAll(() async {
    final db = DatabaseService.currentWorkDatabase!;
    expect(
      (await db.rawQuery('PRAGMA integrity_check')).single.values.single,
      'ok',
    );
    expect(await db.rawQuery('PRAGMA foreign_key_check'), isEmpty);
    await DatabaseService.closeDatabase();
    DatabaseService.setDataRootOverrideForTest(null);
    await isolated.delete(recursive: true);
  });
  test('히브리어·아람어와 접사, 미해석 코드', () {
    expect(explainOshb('HR/Ncfsa'), '히브리어 / 전치사 / 보통명사 · 여성 · 단수 · 절대형');
    expect(explainOshb('HVqp3ms'), contains('칼 · 완료형 · 3인칭 · 남성 · 단수'));
    expect(explainOshb('AVqp3ms'), contains('페알'));
    expect(explainOshb('HZz'), contains('미확인'));
  });
  test('위치별 분석 수 · 기록형과 낭독형 · 미확정 코드', () async {
    final db = DatabaseService.currentWorkDatabase!;
    final known = (await db.rawQuery(
      'SELECT RMAC FROM RMAC_TABLE INTERSECT SELECT RMAC FROM RMAC_TABLE_KR',
    )).map((r) => r['RMAC']).toSet();
    expect(known.length, 1227);
    final simple = RegExp(r'^G(\d+)(?:_[A-Za-z])?$');
    for (final (edition, units, extra, unknown) in [
      ('OSHB', 305507, 1214, 0),
      ('RP', 140149, 27, 31),
      ('TAGNT', 138029, 0, 8119),
      ('TAG_SBL', 137210, 0, 8070),
      ('TAG_Byz', 137240, 0, 8184),
    ]) {
      int count = 0, multi = 0, unparsed = 0, loose = 0;
      for (final code in repo.books(edition)) {
        final b = await repo.load(edition, code);
        for (final v in b.rows) {
          expect(v.analyses.length, v.units.length);
          loose += v.looseReadings.length;
          for (final group in v.analyses) {
            count++;
            multi += group.length - 1;
            if (edition == 'OSHB' && group.length > 1) {
              expect(group.map((a) => a.reading), ['기록형', '낭독형']);
            }
            for (final item in group) {
              if (edition != 'OSHB' && !known.contains(item.code)) unparsed++;
              if (edition.startsWith('TAG')) {
                final match = simple.firstMatch(item.simpleStrong!.trim());
                // 기존 Strong 정규화 계약은 G0001~G5624만 허용한다.
                final value = int.tryParse(match?[1] ?? '') ?? 0;
                final valid = value < 1 || value > 5624
                    ? <String>[]
                    : ['G${value.toString().padLeft(4, '0')}'];
                if (item.numbers.join(',') != valid.join(',')) {
                  fail('12열과 다른 번호 연결');
                }
              }
            }
          }
        }
      }
      expect(
        (count, multi, unparsed, loose),
        (units, extra, unknown, edition == 'OSHB' ? 64 : 0),
      );
    }
  }, timeout: const Timeout(Duration(minutes: 2)));
  test('TAGNT 이전 화면 선택의 재배치와 분리된 범위 보호', () async {
    SharedPreferences.setMockInitialValues({});
    final prefs = ReaderPreferences();
    final b = await repo.load('TAG_Byz', 'Act');
    final row = b.rows.firstWhere((v) => v.previousPositions.indexOf(0) > 0);
    final src = {
      'active': 0,
      'tab': 0,
      'size': 21,
      'sync': true,
      'panes': [
        {
          'edition': b.edition,
          'book': b.code,
          'version': b.version,
          'parsing': '',
          'offset': 90,
          'at': [row.chapter, row.verse, 1],
          'ranges': [
            [row.chapter, row.verse, 1, 0, 1],
          ],
        },
      ],
    };
    await prefs.write(jsonEncode(src));
    final c = ReaderController(repo, preferences: prefs);
    await c.start();
    expect(c.blocked, isFalse);
    final p = c.state.panes.single;
    expect(p.marks.single.start, row.previousPositions.indexOf(0));
    expect(c.offsets[p], 0);
    c.dispose();
    const split = Passage(
      '1',
      '1',
      1,
      ['a', 'b', 'c'],
      [],
      [],
      [],
      [],
      'source',
      [0, -1, 1],
    );
    expect(() => split.previousRange(0, 2), throwsA(isA<ReaderError>()));
  });
  test('분석 없는 판본에 외부 번호를 붙이지 않는다', () async {
    for (final e in ['RP_PA', 'RP_ACT24', 'RP_var', 'LXX', 'WEB', 'SBL']) {
      expect(
        (await repo.load(e)).rows.every((v) => v.analyses.isEmpty),
        isTrue,
      );
    }
  });
  test('RP·TAGNT 원문 표지 및 격리 DB의 RMAC와 후보 조회', () async {
    final service = ReaderWordRepository();
    final rp = (await repo.load('RP', 'MAT')).rows.first.at(0).single;
    final tag = (await repo.load('TAGNT', 'Mat')).rows.first.at(0).single;
    expect(rp.numbers, ['G976']);
    expect(tag.lemma, isNotEmpty);
    expect(tag.code, 'N-NSF');
    expect(tag.raw, 'G0976');
    final expanded = (await repo.load('TAGNT', 'Mat')).rows.first.at(2).single;
    expect(expanded.raw, 'G2424G');
    expect(expanded.numbers, ['G2424']);
    expect(expanded.simpleStrong, startsWith('G2424'));
    for (final source in [tag, rp]) {
      expect(await service.grammar(source), contains('주격'));
      expect(await service.grammar(source), contains('단수'));
      expect(await service.grammar(source), contains('여성'));
    }
    expect(
      await service.grammar(
        const TokenAnalysis('RP', '', '', '', 'UNKNOWN', [], []),
      ),
      '해석 미확인',
    );
    final matches = await service.candidates('G0976');
    expect(matches, isNotEmpty);
    if (approvalFile.isEmpty) {
      expect(matches.single.approvalStatus, isNull);
    } else {
      expect(matches.single.approvalStatus, isNotNull);
      final db = DatabaseService.currentWorkDatabase!;
      expect(
        (await db.rawQuery(
          "SELECT count(*) AS n FROM RESEARCH_SUBJECT WHERE subject_type='meaning'",
        )).single['n'],
        1510,
      );
      final sample = await service.candidates('H2416');
      expect(sample.single.approvalStatus?.label, '승인 완료');
    }
    expect(await service.candidates('G99999'), isEmpty);
  });
  test('창별 위치·선택·동기화 해제 복구 및 버전 변경 시 이전 참조 보존', () async {
    SharedPreferences.setMockInitialValues({});
    final prefs = ReaderPreferences();
    ReaderController fresh() =>
        ReaderController(ScriptureRepository(folder), preferences: prefs);
    final a = fresh();
    await a.start();
    // 창을 추가하기 전에 동기화를 꺼서 첫 창의 장절을 따라가지 않게 한다.
    await a.toggle();
    await a.open(1, 'WEB', 'PSA');
    final psalms = a.state.panes.last.book;
    expect(psalms.code, 'PSA');
    final i = psalms.find('119', 'd', 22);
    expect(i, greaterThanOrEqualTo(0));
    expect(psalms.rows[i].occurrence, 22);
    await a.select(1, i, start: 0, end: 1);
    await a.persist();
    a.dispose();
    final b = fresh();
    await b.start();
    expect(b.state.sync, isFalse);
    expect(b.state.active, 1);
    expect(b.state.panes.last.current.occurrence, 22);
    expect(b.state.panes.last.marks.single.end, 1);
    b.dispose();
    final raw = jsonDecode((await prefs.read())!);
    for (final field in ['version', 'book']) {
      final damaged = jsonDecode(jsonEncode(raw));
      damaged['panes'][1][field] = 'missing';
      final before = jsonEncode(damaged);
      await prefs.write(before);
      final c = fresh();
      await c.start();
      expect(c.blocked, isTrue);
      expect(c.state.panes.single.book.edition, 'OSHB');
      await c.step(0, 1);
      await c.persist();
      expect(await prefs.read(), before);
      c.dispose();
    }
  });
  testWidgets('복수 분석·후보, 자료 오류, 미등록, 번호 없음 분리', (t) async {
    t.view.physicalSize = const Size(1100, 1800);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.resetPhysicalSize);
    addTearDown(t.view.resetDevicePixelRatio);
    final p = Passage(
      '1',
      '1',
      1,
      ['가'],
      [],
      [],
      [
        [
          const TokenAnalysis('RP', '가', '1', '', 'N-NSF', [
            'G1',
            'G2',
            'G3',
          ], []),
          const TokenAnalysis('본문', '나', 'b', '', 'HR', [], []),
        ],
      ],
    );
    await t.pumpWidget(
      MaterialApp(
        home: ReaderWordSheet(
          book: ReadingBook('RP', 'MAT', '1', '', [p]),
          row: 0,
          position: 0,
          repository: FakeWords(),
        ),
      ),
    );
    await until(t, find.text('등록 후보 2개 · 직접 선택'));
    expect(find.text('조회 실패 · 다시 조회'), findsOneWidget);
    expect(find.text('DB 미등록'), findsOneWidget);
    expect(find.text('번호 없음'), findsOneWidget);
    expect(find.textContaining('internal-'), findsNothing);
    expect(find.byType(WordGraphScreen), findsNothing);
    await t.pumpWidget(const SizedBox.shrink());
  });
  testWidgets('Strong 내부 링크를 따라간 후 원래 분석으로 복귀', (t) async {
    t.view.physicalSize = const Size(1024, 1100);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.resetPhysicalSize);
    addTearDown(t.view.resetDevicePixelRatio);
    final p = Passage(
      '1',
      '1',
      1,
      ['시험'],
      [],
      [],
      [
        [
          const TokenAnalysis('본문', '시험', '2', '', 'HNcmsa', ['H2'], []),
        ],
      ],
    );
    await t.pumpWidget(
      MaterialApp(
        home: ReaderWordSheet(
          book: ReadingBook('OSHB', 'Test', '1', '', [p]),
          row: 0,
          position: 0,
        ),
      ),
    );
    await until(t, find.text('관계 그래프'));
    await source_test.expand(t);
    await source_test.follow(t);
    await t.pump(const Duration(milliseconds: 50));
    await t.pump(const Duration(milliseconds: 400));
    await until(t, find.text('H1 · 원자료 연결'));
    await t.pageBack();
    await t.pump(const Duration(milliseconds: 500));
    await until(t, find.text('H2'));
    // 복귀한 화면의 선택 원문과 본문 분석 표기를 따로 대조한다.
    final original = find.byElementPredicate((element) {
      final widget = element.widget;
      return widget is Text &&
          widget.data == '시험' &&
          element.findAncestorWidgetOfExactType<Wrap>() == null;
    });
    expect(original, findsOneWidget);
    expect(
      find.descendant(
        of: find.widgetWithText(Wrap, '본문'),
        matching: find.text('시험'),
      ),
      findsOneWidget,
    );
    await t.pumpWidget(const SizedBox.shrink());
  });
  testWidgets('원문 선택에서 상세·그래프·승인 현황을 열고 정확히 복귀', (t) async {
    t.view.physicalSize = const Size(1280, 1000);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.resetPhysicalSize);
    addTearDown(t.view.resetDevicePixelRatio);
    final b = (await t.runAsync(() => repo.load('RP', 'MAT')))!;
    final homeId = (await t.runAsync(
      () => ReaderWordRepository().candidates('H120'),
    ))!.single.wordId;
    await t.pumpWidget(
      MaterialApp(
        home: Scaffold(body: WordExplorerScreen(initialWordId: homeId)),
      ),
    );
    final center = find.byKey(ValueKey('graph-center-node:$homeId'));
    await until(t, center);
    await t.pump(const Duration(milliseconds: 500));
    final explorer = t.state(find.byType(WordExplorerScreen));
    final graph = t.state(find.byType(WordGraphScreen));
    final camera = t
        .widget<InteractiveViewer>(find.byType(InteractiveViewer).first)
        .transformationController!;
    final previous = camera.value.clone();
    Navigator.of(t.element(find.byType(WordExplorerScreen))).push(
      MaterialPageRoute(
        builder: (_) => ScriptureScreen(repository: MemoryBooks(b)),
      ),
    );
    await t.pumpAndSettle();
    await t.tap(find.text(b.rows.first.units.first).first);
    await t.pumpAndSettle();
    await t.tap(find.textContaining('단어 정보 ·'));
    await until(t, find.text('관계 그래프'));
    await t.pump(const Duration(milliseconds: 400));
    expect(find.textContaining('의미 승인'), findsOneWidget);
    for (final (title, view) in [
      ('단어 상세', WordInfoPanel),
      ('관계 그래프', WordGraphScreen),
      ('승인 현황', ApprovalSummaryScreen),
    ]) {
      await t.tap(find.text(title).first);
      await until(t, find.byType(view));
      await t.pump(const Duration(milliseconds: 500));
      if (view == WordGraphScreen) {
        final screen = t.widget<WordGraphScreen>(find.byType(view));
        await until(
          t,
          find.byKey(ValueKey('graph-center-node:${screen.centerWordId}')),
        );
      }
      if (view == ApprovalSummaryScreen) {
        await t.pageBack();
        await until(t, find.text('연구 승인 현황'));
      }
      await t.pageBack();
      await t.pump(const Duration(milliseconds: 500));
      await until(t, find.text('관계 그래프'));
      expect(find.textContaining('MAT 1:1 · 1번째'), findsOneWidget);
    }
    Navigator.of(t.element(find.byType(ReaderWordSheet))).pop();
    await t.pumpAndSettle();
    expect(find.textContaining('단어 정보 ·'), findsOneWidget);
    await t.pageBack();
    await t.pumpAndSettle();
    expect(t.state(find.byType(WordExplorerScreen)), same(explorer));
    expect(t.state(find.byType(WordGraphScreen)), same(graph));
    expect(center, findsOneWidget);
    expect(camera.value, previous);
    await t.pumpWidget(const SizedBox.shrink());
  });
}
