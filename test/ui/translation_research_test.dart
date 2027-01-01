import 'dart:io';
import 'dart:convert';
import 'package:reshet_app/database/approved_content_sha256.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:reshet_app/data/models/translation.dart';
import 'package:reshet_app/data/repositories/translation_repository.dart';
import 'package:reshet_app/data/repositories/scripture_repository.dart';
import 'package:reshet_app/data/repositories/occurrence_repository.dart';
import 'package:reshet_app/database/database_service.dart';
import 'package:reshet_app/ui/translation_research.dart';
import 'package:reshet_app/ui/translation_workspace.dart';
import 'package:reshet_app/ui/reader_word_sheet.dart';
import 'package:reshet_app/ui/word_info_panel.dart';
import 'package:reshet_app/ui/word_graph_screen.dart';
import 'package:reshet_app/ui/scripture_screen.dart';
import 'translation_workspace_test.dart'
    show Books, until, open, start, field, input, phrase;

const repo = TranslationRepository();
final folder = Directory('build/reader_trial_v3/scripture');
Future<TranslationState> current(WidgetTester t) async =>
    (await t.runAsync(() async => repo.load((await repo.units()).single)))!;
Future<void> tap(WidgetTester t, Finder f) async {
  await t.ensureVisible(f.first);
  await t.pump(const Duration(milliseconds: 300));
  await t.tap(f.first);
  await t.pump(const Duration(milliseconds: 400));
}

Finder label(String name) => find.byWidgetPredicate(
  (w) => w is TextField && w.decoration?.labelText == name,
);
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const copy = String.fromEnvironment(
    'READER_APPROVAL_COPY',
    defaultValue: 'data/reshet_seed.db',
  );
  late Directory dir;
  Future<List<String>> researchHashes() async {
    final db = DatabaseService.currentWorkDatabase!;
    final result = <String>[];
    for (final name in [
      'RESEARCH_SOURCE',
      'RESEARCH_SUBJECT',
      'RESEARCH_DECISION',
      'RESEARCH_MEANING_SNAPSHOT',
      'RESEARCH_RELATION_SNAPSHOT',
    ]) {
      final rows = (await db.query(name)).map(jsonEncode).toList()..sort();
      result.add(ApprovedContentSha256.bytes(utf8.encode(jsonEncode(rows))));
    }
    return result;
  }

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await DatabaseService.initialize();
    dir = await Directory.systemTemp.createTemp('r74-');
    await File(copy).copy('${dir.path}/reshet_work.db');
    DatabaseService.setDataRootOverrideForTest(dir.path);
    final db = await DatabaseService.openDatabaseFile();
    expect(
      await FileSystemEntity.identical(File(db.path).parent.path, dir.path),
      true,
    );
  });
  tearDown(() async {
    final db = await DatabaseService.openDatabaseFile();
    expect(
      (await db.rawQuery('PRAGMA integrity_check')).single.values.single,
      'ok',
    );
    expect(await db.rawQuery('PRAGMA foreign_key_check'), isEmpty);
    await DatabaseService.closeDatabase();
    DatabaseService.setDataRootOverrideForTest(null);
    await dir.delete(recursive: true);
  });
  testWidgets('이문 선택·판단 이유·질문 저장과 제외 취소, 개정 보존', (t) async {
    final reader = await open(t);
    await reader.chooseRange(0, 0, 1, append: false);
    await t.pumpAndSettle();
    await start(t);
    await t.enterText(field, phrase);
    await tap(t, find.text('번역 근거 · 0'));
    await until(t, find.text('번역 근거와 질문'));
    for (final name in ['번역 판단 이유', '미해결 질문', '선택한 읽기와 대안', '이문 선택 이유']) {
      await t.ensureVisible(label(name));
      await t.enterText(label(name), '가상 $name');
    }
    await tap(t, find.text('기록 저장'));
    expect(find.textContaining('이문은 해당 구간'), findsOneWidget);
    await tap(t, find.text('이문을 기록할 구간 선택'));
    await tap(t, find.textContaining('창세기 1:2').hitTestable().last);
    await tap(t, find.text('기록 저장'));
    await until(t, find.text('번역 근거 · 1'));
    await until(t, find.text('자동 저장됨'));
    await tap(t, find.text('저장'));
    await until(t, find.text('직접 저장됨'));
    final item = await current(t);
    expect(
      await evidenceWarning(item.text.evidence.single, Books()..updated = true),
      contains('자료 버전 변경'),
    );
    expect(item.text.reason, '가상 번역 판단 이유');
    expect(item.text.question, '가상 미해결 질문');
    final e = item.text.evidence.single;
    expect(
      (e.kind, e.range, e.reading, e.reason),
      ('variant', 1, '가상 선택한 읽기와 대안', '가상 이문 선택 이유'),
    );
    for (final cancel in [true, false]) {
      await tap(t, find.text('번역 근거 · 1'));
      await until(t, find.byTooltip('근거 목록에서 제외'));
      await tap(t, find.byTooltip('근거 목록에서 제외'));
      await tap(t, find.text(cancel ? '취소' : '기록 저장'));
      await until(t, find.text('번역 근거 · ${cancel ? 1 : 0}'));
      if (!cancel) await until(t, find.text('자동 저장됨'));
      expect((await current(t)).text.evidence.length, cancel ? 1 : 0);
    }
    final history = await t.runAsync(() => repo.history(item.unit));
    expect(history!.single.text.evidence.single, e);
    await t.pumpWidget(const SizedBox.shrink());
  });
  testWidgets('근거 저장 실패 시 초안과 근거를 유지하고 재시도', (t) async {
    await open(t);
    await start(t);
    await t.enterText(field, phrase);
    await tap(t, find.text('번역 근거 · 0'));
    await until(t, find.text('번역 근거와 질문'));
    final db = DatabaseService.currentWorkDatabase!;
    await t.runAsync(() => db.rawQuery('PRAGMA query_only=ON'));
    await t.enterText(label('미해결 질문'), '시험 질문');
    await tap(t, find.text('기록 저장'));
    await until(t, find.textContaining('저장 실패 · 입력'));
    expect(input(t).text, phrase);
    await t.runAsync(() => db.rawQuery('PRAGMA query_only=OFF'));
    expect((await current(t)).text.question, isEmpty);
    await tap(t, find.text('재시도'));
    await until(t, find.text('자동 저장됨'));
    expect((await current(t)).text.question, '시험 질문');
    await t.pumpWidget(const SizedBox.shrink());
  });
  test('번호 없는 어휘와 반복 위치의 표기 및 등록 해제 경고', () async {
    const id = '12121212-1111-4111-8111-121212121212';
    final word = relatedWord(id, '', '가상 표기');
    expect(word.strong, isNull);
    expect(word.location, '가상 표기');
    expect(await evidenceWarning(word, Books()), contains('등록 어휘 연결 불가'));
    final b = await Books().load('OSHB', 'Gen');
    final refs = [
      for (final i in [0, 1])
        relatedWord(id, '', '가상 표기', book: b, row: 0, token: i),
    ];
    expect(refs.first.location, isNot(refs.last.location));
  });
  if (!const bool.fromEnvironment('REAL_READER')) return;
  test('기록형·낭독형과 절 단위의 위치 및 출처 보존', () async {
    final index = OccurrenceRepository(folder);
    await index.open();
    addTearDown(index.close);
    Future<List<TranslationEvidence>> select(String code, String book) async {
      final rows = await index.page(code, (
        profile: 'OSHB',
        book: book,
        form: null,
      ));
      return [
        for (final h in rows.rows)
          if (h.token == null || h.address == '2:24')
            occurrenceEvidence(code, h, (await index.contextFor(code, h)).book),
      ];
    }

    final pair = await select('H5315', 'Jer');
    expect(pair.map((e) => e.reading), ['기록형', '낭독형']);
    expect(pair.first.location, isNot(pair.last.location));
    expect(
      await evidenceWarning(pair.first, ScriptureRepository(folder)),
      contains('원문 자료 연결 불가'),
    );
    final available = ScriptureRepository(folder);
    await available.open();
    expect(await evidenceWarning(pair.first, available), isEmpty);
    final loose = (await select(
      'H0413',
      'Ruth',
    )).firstWhere((e) => e.location.contains('절 단위'));
    expect(loose.location, isNot(contains('번째')));
    expect(loose.version, isNotEmpty);
  });
  testWidgets('실제 원문 → 상세·그래프·용례 → 번역 복귀 및 재시작', (t) async {
    await t.binding.setSurfaceSize(const Size(1280, 1000));
    addTearDown(() => t.binding.setSurfaceSize(null));
    final real = ScriptureRepository(folder);
    await t.pumpWidget(MaterialApp(home: ScriptureScreen(repository: real)));
    await until(t, find.byTooltip('자료 정보'));
    final reader = t
        .widget<TranslationWorkspace>(find.byType(TranslationWorkspace))
        .reader;
    await t.runAsync(() async {
      await reader.open(0, 'RP', 'MAT');
      await reader.open(1, 'SBL', real.books('SBL').first);
    });
    await t.pumpAndSettle();
    final before = copy == 'data/reshet_seed.db'
        ? null
        : await t.runAsync(researchHashes);
    await start(t);
    final body = List.filled(60, phrase).join('\n');
    final selection = TextSelection(
      baseOffset: body.length - 6,
      extentOffset: body.length - 1,
    );
    input(t).value = TextEditingValue(text: body, selection: selection);
    await t.pump(const Duration(seconds: 2));
    await until(t, find.text('자동 저장됨'));
    await t.runAsync(() => reader.select(0, 0, start: 0, end: 1));
    await t.pumpAndSettle();
    final original = reader.state.panes.first;
    final comparison = reader.state.panes[1];
    final passage = t
        .widget<CustomScrollView>(find.byType(CustomScrollView).first)
        .controller!;
    passage.jumpTo(24);
    await t.pumpAndSettle();
    expect(passage.offset, 24);
    final scroll = t
        .state<ScrollableState>(
          find.descendant(of: field, matching: find.byType(Scrollable)).first,
        )
        .position;
    scroll.jumpTo(scroll.maxScrollExtent / 2);
    await t.pumpAndSettle();
    final offset = scroll.pixels;
    expect(offset, greaterThan(0));
    await tap(t, find.textContaining('단어 정보 ·'));
    await until(t, find.text('관계 그래프'));
    for (final (button, screen) in [
      ('단어 상세', WordInfoPanel),
      ('관계 그래프', WordGraphScreen),
    ]) {
      await tap(t, find.text(button));
      await until(t, find.byType(screen));
      if (screen == WordGraphScreen) {
        final graph = t.widget<WordGraphScreen>(find.byType(screen));
        await until(
          t,
          find.byKey(ValueKey('graph-center-node:${graph.centerWordId}')),
        );
      }
      await t.pump(const Duration(milliseconds: 500));
      if (screen == WordGraphScreen) {
        const command = '번역에 관련 어휘 추가';
        if (find.byTooltip(command).evaluate().isEmpty) {
          await tap(t, find.byKey(const Key('mobile-graph-command-overflow')));
          await tap(t, find.text(command));
        } else {
          await tap(t, find.byTooltip(command));
        }
        await until(t, find.text('번역 근거 확인'));
        expect(find.text('관련 어휘 · G976'), findsOneWidget);
        await tap(t, find.text('취소'));
      } else {
        expect(find.text('관련 어휘 추가'), findsOneWidget);
      }
      await t.pageBack();
      await t.pump(const Duration(milliseconds: 500));
      await until(t, find.text('관계 그래프'));
    }
    expect((await current(t)).text.evidence, isEmpty);
    await tap(t, find.text('관련 어휘 추가'));
    await until(t, find.text('번역 근거 확인'));
    await tap(t, find.text('근거 추가'));
    await until(t, find.text('번역 근거를 저장했습니다.'));
    final word = (await current(t)).text.evidence.single;
    expect(word.strong, 'G0976');
    expect(word.kind, 'word');
    expect(word.wordId, isNotNull);
    await tap(t, find.text('전체 용례'));
    await until(t, find.byType(ListTile).hitTestable());
    await tap(t, find.byType(ListTile).hitTestable());
    await until(t, find.text('번역 근거에 추가'));
    for (final action in ['취소', '근거 추가', '근거 추가']) {
      await tap(t, find.text('번역 근거에 추가'));
      await until(t, find.text('번역 근거 확인'));
      await tap(t, find.text(action));
      if (action == '취소') {
        expect((await current(t)).text.evidence.length, 1);
      } else if (find.text('같은 근거가 이미 있습니다.').evaluate().isNotEmpty) {
        await tap(t, find.text('취소'));
      } else {
        await until(t, find.text('번역 근거를 저장했습니다.'));
      }
    }
    await tap(t, find.text('닫기'));
    await t.pageBack();
    await until(t, find.byType(ReaderWordSheet));
    Navigator.pop(t.element(find.byType(ReaderWordSheet)));
    await until(t, find.text('번역 근거 · 2'));
    expect(reader.state.panes.first, same(original));
    expect(reader.state.panes[1], same(comparison));
    expect(passage.offset, 24);
    expect(input(t).text, body);
    expect(input(t).selection, selection);
    expect(scroll.pixels, closeTo(offset, 1));
    await tap(t, find.text('저장'));
    await until(t, find.text('직접 저장됨'));
    await t.pumpWidget(const SizedBox.shrink());
    await t.runAsync(() async {
      await DatabaseService.closeDatabase();
      await DatabaseService.openDatabaseFile();
    });
    final result = await current(t);
    if (before != null) expect(await t.runAsync(researchHashes), before);
    expect(result.text.body, body);
    expect(result.text.evidence.first, word);
    final occurrence = result.text.evidence.last;
    expect(occurrence.kind, 'occurrence');
    expect(occurrence.strong, 'G0976');
    expect(occurrence.source, contains('RP'));
    expect(occurrence.location, contains('원자료 순번'));
    expect(result.text.ranges.single.edition, 'RP');
    expect(await t.runAsync(() => evidenceWarning(word, real)), isEmpty);
    expect(await t.runAsync(() => evidenceWarning(occurrence, real)), isEmpty);
  });
}
