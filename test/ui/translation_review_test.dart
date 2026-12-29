import 'dart:io';
import 'dart:convert';
import 'package:reshet_app/database/approved_content_sha256.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:reshet_app/data/models/translation.dart';
import 'package:reshet_app/data/repositories/translation_repository.dart';
import 'package:reshet_app/database/database_service.dart';
import 'package:reshet_app/ui/translation_controller.dart';
import 'translation_workspace_test.dart'
    show until, open, start, field, input, phrase;
import 'translation_research_test.dart' show tap, current;

const repo = TranslationRepository();
TranslationRange span({
  String book = 'Gen',
  String edition = 'OSHB',
  String version = 'v1',
  String verse = '1',
  int occurrence = 1,
  bool partial = false,
  bool citation = false,
}) => (
  edition: edition,
  version: version,
  parsing: 'test',
  book: book,
  chapter: '1',
  verse: verse,
  occurrence: occurrence,
  start: partial ? 0 : null,
  end: partial ? 1 : null,
  reading: '가상',
  reference: 'test',
  citation: citation,
);
TranslationText sample(String body, List<TranslationRange> ranges) =>
    TranslationText(
      body: body,
      ranges: ranges,
      reason: '가상 이유',
      question: '가상 질문',
      evidence: const [
        (
          kind: 'variant',
          range: 0,
          wordId: null,
          strong: null,
          source: 'test',
          version: 'v1',
          location: '1',
          reading: 'A',
          form: '',
          reason: '시험',
        ),
      ],
    );
Future<void> menu(WidgetTester t, String item) async {
  final button = find.byTooltip('검토·확정 및 개정 이력');
  await tap(t, button);
  await tap(t, find.text(item));
}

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
      'WORD_TABLE',
      'WORD_RELATION',
      'word_expression_set',
      'word_meaning_set',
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
    dir = await Directory.systemTemp.createTemp('r75-');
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

  test('책별 현황 · 중복, 부분, 인용, 반복, 판본, 버전 및 유효 확정본', () async {
    expect(await repo.progress(), isEmpty);
    Future<TranslationState> add(
      List<TranslationRange> r,
      TranslationStatus status,
    ) => repo.save(repo.newUnit(), 0, sample('가상', r), status);
    final original = await add([
      span(),
      span(verse: '2', partial: true),
      span(verse: '3', citation: true),
    ], TranslationStatus.confirmed);
    await add([
      span(),
      span(partial: true),
      span(occurrence: 2),
      span(version: 'v2'),
      span(edition: 'B'),
    ], TranslationStatus.confirmed);
    await add([span(verse: '4')], TranslationStatus.review);
    await add([span(book: 'Exod')], TranslationStatus.draft);
    await repo.autosave(
      original.unit,
      original.generation,
      sample('수정', [span(verse: '5')]),
      cursor: 1,
      anchor: 1,
    );
    final books = await repo.progress();
    expect(books.length, 2);
    final g = books.singleWhere((b) => b.book == 'Gen');
    expect(TranslationStatus.values.map(g.count), [1, 1, 1]);
    expect((g.valid, g.included, g.whole, g.partial), (2, 6, 4, 1));
    expect(books.singleWhere((b) => b.book == 'Exod').valid, 0);
    expect(await repo.units('Gen'), hasLength(3));
    final state = (await repo.load(original.unit))!;
    await repo.save(
      state.unit,
      state.generation,
      state.text,
      TranslationStatus.confirmed,
    );
    final after = (await repo.progress()).singleWhere((b) => b.book == 'Gen');
    expect((after.valid, after.whole, after.partial), (2, 5, 0));
  });
  test('등록 의미의 가상 변경과 재연결 후 확정문·근거 보존', () async {
    final db = DatabaseService.currentWorkDatabase!;
    final entry = (await db.query(
      'word_meaning_set',
      columns: ['id', 'word_id'],
      limit: 1,
    )).single;
    final text = TranslationText(
      body: '가상 문단',
      ranges: [span()],
      evidence: [
        (
          kind: 'word',
          range: 0,
          wordId: entry['word_id'] as String,
          strong: null,
          source: 'Reshet 어휘',
          version: '시험',
          location: '가상 표기',
          reading: '',
          form: '',
          reason: '시험',
        ),
      ],
    );
    final state = await repo.save(
      repo.newUnit(),
      0,
      text,
      TranslationStatus.confirmed,
    );
    expect(
      await db.update(
        'word_meaning_set',
        {'meaning': '격리 회귀 검사용 임시 값'},
        where: 'id=?',
        whereArgs: [entry['id']],
      ),
      1,
    );
    await DatabaseService.closeDatabase();
    await DatabaseService.openDatabaseFile();
    final loaded = (await repo.load(state.unit))!;
    expect(TranslationCodec.draft(loaded.text), TranslationCodec.draft(text));
    expect((loaded.head, loaded.confirmed), (1, 1));
    expect((await repo.progress()).single.valid, 1);
  });
  test('확정 후 편집·검토·재확정과 오래된 복구 요청 거부', () async {
    final hashes = copy == 'data/reshet_seed.db'
        ? null
        : await researchHashes();
    final text = sample('가상 확정문', [span()]);
    final first = await repo.save(
      repo.newUnit(),
      0,
      text,
      TranslationStatus.confirmed,
    );
    final c = TranslationController(repo, initial: first);
    addTearDown(c.dispose);
    c.edit(sample('변경', [span(verse: '2')]), cursor: 0, anchor: 0);
    expect(c.stage, TranslationStatus.draft);
    expect(await c.flush(), isTrue);
    final stale = c.saved!;
    expect(await c.flush(commit: TranslationStatus.review), isTrue);
    expect(c.saved!.confirmed, 1);
    await expectLater(repo.restore(stale, 1), throwsStateError);
    expect(await c.flush(commit: TranslationStatus.confirmed), isTrue);
    expect(c.saved!.confirmed, 3);
    final restored = await c.restore(1);
    expect(
      (restored.head, restored.confirmed, restored.status),
      (4, 3, TranslationStatus.draft),
    );
    expect(TranslationCodec.draft(restored.text), TranslationCodec.draft(text));
    expect((await repo.history(first.unit)).first.restoredFrom, 1);
    expect(c.saved, restored);
    expect(c.stage, TranslationStatus.draft);
    if (hashes != null) expect(await researchHashes(), hashes);
  });
  testWidgets('검토·확정 취소와 확정 후 재편집·복구·책별 조회', (t) async {
    await open(t);
    await start(t);
    await t.enterText(field, phrase);
    await t.pump(const Duration(seconds: 2));
    await until(t, find.text('자동 저장됨'));
    await menu(t, '검토로 전환');
    await until(t, find.text('검토로 저장'));
    await tap(t, find.text('검토로 저장'));
    await until(t, find.text('검토 · 개정 1'));
    await menu(t, '번역 확정');
    await until(t, find.text('확정하기'));
    await tap(t, find.text('취소'));
    expect((await current(t)).confirmed, isNull);
    await menu(t, '번역 확정');
    await until(t, find.text('확정하기'));
    await tap(t, find.text('확정하기'));
    await until(t, find.text('확정 · 개정 2'));
    expect(
      t.widget<FilledButton>(find.widgetWithText(FilledButton, '저장')).onPressed,
      isNull,
    );
    await tap(t, find.text('번역 근거 · 0'));
    await until(t, find.text('기록 저장'));
    await tap(t, find.text('기록 저장'));
    expect((await current(t)).status, TranslationStatus.confirmed);
    await t.enterText(field, '편집 중');
    await t.pump(const Duration(seconds: 2));
    await until(t, find.text('자동 저장됨'));
    await menu(t, '개정 이력');
    await until(t, find.text('개정 1 · 검토'));
    for (final action in ['취소', '새 초안으로 복구']) {
      if (action == '취소') {
        await tap(t, find.text('개정 1 · 검토'));
        await t.pumpAndSettle();
      }
      await tap(t, find.text('개정 1 복구'));
      await tap(t, find.text(action));
      if (action == '취소') expect((await current(t)).head, 2);
    }
    await until(t, find.text('초안 · 개정 4 · 유효 확정본 2'));
    expect(input(t).text, phrase);
    final state = await current(t);
    final history = await t.runAsync(() => repo.history(state.unit));
    expect(history!.first.restoredFrom, 1);
    expect(history[1].text.body, '편집 중');
    await tap(t, find.byTooltip('작성 닫기'));
    await until(t, find.text('번역 시작'));
    await tap(t, find.byTooltip('내 번역'));
    await until(t, find.text('책별 진행 현황'));
    await tap(t, find.text('책별 진행 현황'));
    await until(t, find.textContaining('유효 확정본 1개'));
    await tap(t, find.text('창세기 · Gen'));
    await until(t, find.text('내 번역 · 창세기'));
    await tap(t, find.text(phrase));
    await until(t, field);
    expect(input(t).text, phrase);
    await t.pumpWidget(const SizedBox.shrink());
  });
  test('복구 전 초안 보존 실패 시 기존 확정본과 작업 사본 유지', () async {
    final db = DatabaseService.currentWorkDatabase!;
    final first = await repo.save(
      repo.newUnit(),
      0,
      sample('기존 확정', [span()]),
      TranslationStatus.confirmed,
    );
    final pending = await repo.autosave(
      first.unit,
      first.generation,
      sample('작업 중', [span()]),
      cursor: 1,
      anchor: 0,
    );
    final c = TranslationController(repo, initial: pending);
    addTearDown(c.dispose);
    await db.rawQuery('PRAGMA query_only=ON');
    try {
      await expectLater(c.restore(1), throwsStateError);
    } finally {
      await db.rawQuery('PRAGMA query_only=OFF');
    }
    final kept = (await repo.load(first.unit))!;
    expect((kept.pending, kept.confirmed, kept.text.body), (true, 1, '작업 중'));
    expect((await repo.history(first.unit)).single.text.body, '기존 확정');
    final restored = await c.restore(1);
    expect(
      (restored.head, restored.confirmed, restored.text.body),
      (3, 1, '기존 확정'),
    );
    expect((await repo.history(first.unit))[1].text.body, '작업 중');
  });
  testWidgets('빈 문장 확정 거부와 쓰기 실패 시 초안 유지', (t) async {
    await open(t);
    await start(t);
    await t.enterText(field, '  ');
    await t.pump(const Duration(seconds: 2));
    await until(t, find.text('자동 저장됨'));
    await menu(t, '번역 확정');
    await until(t, find.textContaining('번역문을 입력한 뒤'));
    await t.pump(const Duration(seconds: 6));
    await t.pumpAndSettle();
    expect((await current(t)).confirmed, isNull);
    await t.enterText(field, phrase);
    await t.pump(const Duration(seconds: 2));
    await until(t, find.text('자동 저장됨'));
    await menu(t, '번역 확정');
    await until(t, find.text('확정하기'));
    final db = DatabaseService.currentWorkDatabase!;
    await t.runAsync(() => db.rawQuery('PRAGMA query_only=ON'));
    try {
      await tap(t, find.text('확정하기'));
      await until(t, find.textContaining('저장 실패'));
    } finally {
      await t.runAsync(() => db.rawQuery('PRAGMA query_only=OFF'));
    }
    expect(input(t).text, phrase);
    expect((await current(t)).confirmed, isNull);
    await tap(t, find.text('재시도'));
    await until(t, find.text('자동 저장됨'));
    expect((await current(t)).status, TranslationStatus.draft);
    await t.pumpWidget(const SizedBox.shrink());
  });
}
