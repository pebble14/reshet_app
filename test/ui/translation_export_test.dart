import 'dart:io';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:reshet_app/data/models/translation.dart';
import 'package:reshet_app/data/models/translation_export.dart';
import 'package:reshet_app/data/repositories/translation_repository.dart';
import 'package:reshet_app/database/database_service.dart';
import 'package:reshet_app/ui/translation_controller.dart';
import 'package:reshet_app/ui/translation_export_dialog.dart';
import 'package:reshet_app/ui/reader_book_names.dart';
import 'translation_workspace_test.dart' show until, open, start, field, phrase;
import 'translation_research_test.dart' show tap;
import 'translation_review_test.dart' show span;

const repo = TranslationRepository();
const source = String.fromEnvironment(
  'READER_APPROVAL_COPY',
  defaultValue: 'data/reshet_seed.db',
);
TranslationText fixture(
  String body, {
  String book = 'Gen',
  String verse = '2',
}) => TranslationText(
  body: body,
  reason: '비공개 판단',
  question: '비공개 질문',
  ranges: [
    span(book: book, verse: verse, partial: true),
    span(book: book, verse: '7', occurrence: 2),
  ],
  evidence: const [
    (
      kind: 'word',
      wordId: null,
      strong: null,
      range: 0,
      source: 'Reshet 어휘',
      location: '가상 어휘',
      version: 'v1',
      reading: '',
      form: '',
      reason: '비공개 이유',
    ),
    (
      kind: 'variant',
      wordId: null,
      strong: null,
      range: 1,
      source: '원자료 비공개',
      location: '이문 위치',
      version: 'v1',
      reading: '개인 대안',
      form: '',
      reason: '비공개 이문',
    ),
    (
      kind: 'occurrence',
      wordId: null,
      strong: 'G0001',
      range: null,
      source: '가상 출처',
      location: '용례 위치',
      version: 'v1',
      reading: '기록형',
      form: '가상 형태',
      reason: '',
    ),
  ],
);
MarkdownPreview render(
  List<ExportUnit> units,
  ExportStyle style, {
  bool confirmed = true,
  bool notes = false,
}) => renderTranslation(
  units,
  confirmed: confirmed,
  style: style,
  notes: notes,
  name: readerBookName,
);
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory root;
  late String id;
  setUpAll(DatabaseService.initialize);
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    root = await Directory.systemTemp.createTemp('reshet-md-');
    final data = await Directory('${root.path}/data').create();
    final work = await File(source).copy('${data.path}/reshet_work.db');
    DatabaseService.setDataRootOverrideForTest(data.path);
    expect(
      await FileSystemEntity.identical(
        (await DatabaseService.openDatabaseFile()).path,
        work.path,
      ),
      true,
    );
    id = repo.newUnit();
  });
  tearDown(() async {
    await DatabaseService.closeDatabase();
    DatabaseService.setDataRootOverrideForTest(null);
    await root.delete(recursive: true);
  });
  Future<void> prepare() async {
    await repo.save(
      id,
      0,
      fixture('한글 첫 줄\n둘째 줄'),
      TranslationStatus.confirmed,
    );
    await repo.autosave(id, 1, fixture('개인 초안'), cursor: 2, anchor: 0);
  }

  test('세 형식 UTF-8 저장과 외부 읽기, 개인 메모·원자료 제외', () async {
    await prepare();
    final list = await repo.exportUnits();
    final folder = await Directory('build/check76').create(recursive: true);
    for (final style in ExportStyle.values) {
      final preview = render(list, style);
      expect(preview.count, 1);
      final path = await repo.saveMarkdown(
        '${root.path}/${style.label}.md',
        preview.content,
      );
      final bytes = await File(path).readAsBytes();
      final text = utf8.decode(bytes);
      expect(text, preview.content);
      expect(text, contains('한글 첫 줄  \n둘째 줄'));
      expect(text, contains('창세기 1:2 [1–1], 창세기 1:7 (2)'));
      expect(text, contains('확정 · 개정 1'));
      for (final token in ['개인 초안', '비공개', '개인 대안', id]) {
        expect(text, isNot(contains(token)));
      }
      for (final token in ['가상 어휘', '용례 위치', '가상 출처', '기록형', '가상 형태', 'OSHB']) {
        expect(text.contains(token), style != ExportStyle.plain);
      }
      expect(text.contains('- [ ]'), style == ExportStyle.review);
      await File(path).copy('${folder.path}/${style.name}.md');
    }
    final notes = render(
      list,
      ExportStyle.review,
      confirmed: false,
      notes: true,
    ).content;
    for (final token in [
      '개인 초안',
      '비공개 질문',
      '비공개 판단',
      '비공개 이문',
      '비공개 이유',
      '개인 대안',
      '초안 · 자동 저장',
    ]) {
      expect(notes, contains(token));
    }
    expect(notes, isNot(contains('한글 첫 줄')));
    expect(notes, isNot(contains('원자료 비공개')));
    expect((await repo.load(id))!.generation, 2);
  });
  test('문단·책·전체 범위, 절 순서, 미확정·공백 제외와 미리보기 고정', () async {
    await prepare();
    await repo.save(
      repo.newUnit(),
      0,
      fixture('열째', verse: '10'),
      TranslationStatus.confirmed,
    );
    await repo.save(
      repo.newUnit(),
      0,
      fixture('검토본', book: 'Exod'),
      TranslationStatus.review,
    );
    await repo.save(repo.newUnit(), 0, fixture('  '), TranslationStatus.draft);
    final all = await repo.exportUnits();
    final valid = render(all, ExportStyle.plain);
    expect((valid.count, valid.skipped), (2, 2));
    expect(
      valid.content.indexOf('한글 첫 줄'),
      lessThan(valid.content.indexOf('열째')),
    );
    expect((await repo.exportUnits(unit: id)).length, 1);
    expect((await repo.exportUnits(book: 'Gen')).length, 3);
    expect(
      render(await repo.exportUnits(book: 'Exod'), ExportStyle.plain).count,
      0,
    );
    expect(render(all, ExportStyle.review, confirmed: false).count, 3);
    await repo.save(id, 2, fixture('재확정'), TranslationStatus.confirmed);
    expect(render(all, ExportStyle.plain).content, valid.content);
    expect(
      render(await repo.exportUnits(), ExportStyle.plain).content,
      contains('재확정'),
    );
  });
  test('기존 파일·잘못된 확장자·앱 데이터 폴더 거부', () async {
    final previous = await File('${root.path}/기존.md').writeAsString('원본');
    for (final path in [
      previous.path,
      '${root.path}/잘못.db',
      '${root.path}/data/개인.md',
    ]) {
      await expectLater(
        repo.saveMarkdown(path, 'test'),
        throwsA(anyOf(isA<FileSystemException>(), isA<StateError>())),
      );
    }
    expect(await previous.readAsString(), '원본');
    expect(await File('${root.path}/data/개인.md').exists(), false);
  });
  testWidgets('내보내기 창 · 취소, 실패 후 재시도와 저장 결과', (t) async {
    await t.binding.setSurfaceSize(const Size(1120, 900));
    addTearDown(() => t.binding.setSurfaceSize(null));
    final units = await t.runAsync(() async {
      await prepare();
      return repo.exportUnits();
    });
    final controller = TranslationController(repo);
    addTearDown(controller.dispose);
    final output = File('${root.path}/내 번역.md');
    final choices = <String?>[null, '${root.path}/data/금지.md', output.path];
    await t.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: TranslationExportDialog(
            controller: controller,
            units: units!,
            scope: '전체 문단',
            pick: (_) async => choices.removeAt(0),
          ),
        ),
      ),
    );
    await tap(t, find.text('최신 작업본'));
    await tap(t, find.text('검토용'));
    expect(find.textContaining('비공개 질문'), findsNothing);
    await tap(t, find.text('개인 메모 포함'));
    expect(find.textContaining('비공개 질문'), findsWidgets);
    await tap(t, find.text('확정본'));
    expect(find.textContaining('비공개 질문'), findsNothing);
    await tap(t, find.text('최신 작업본'));
    expect(find.textContaining('비공개 질문'), findsNothing);
    await tap(t, find.text('개인 메모 포함'));
    await tap(t, find.text('새 파일 저장'));
    await until(t, find.text('새 파일 저장'));
    await tap(t, find.text('새 파일 저장'));
    await until(t, find.textContaining('저장하지 못했습니다'));
    await tap(t, find.text('새 파일 저장'));
    await until(t, find.textContaining('저장 및 내용 확인 완료'));
    expect(
      await t.runAsync(() => output.readAsString()),
      render(units, ExportStyle.review, confirmed: false, notes: true).content,
    );
    await t.pumpWidget(const SizedBox.shrink());
  });
  testWidgets('작성 중 내보내기와 내 번역 목록 진입 · 확정본 대체 금지', (t) async {
    await open(t);
    await start(t);
    await t.enterText(field, phrase);
    await t.pump(const Duration(milliseconds: 50));
    await tap(t, find.byTooltip('검토·확정 및 개정 이력'));
    await tap(t, find.text('번역문 내보내기'));
    await until(t, find.text('선택한 조건에 맞는 번역문이 없습니다.'));
    expect(
      t
          .widget<FilledButton>(find.widgetWithText(FilledButton, '새 파일 저장'))
          .onPressed,
      isNull,
    );
    await tap(t, find.text('최신 작업본'));
    await until(t, find.textContaining('현재 문단 · Markdown'));
    await tap(t, find.text('취소'));
    await tap(t, find.byTooltip('작성 닫기'));
    await until(t, find.text('번역 시작'));
    await tap(t, find.byTooltip('내 번역'));
    await until(t, find.text('번역문 내보내기'));
    await tap(t, find.text('번역문 내보내기'));
    await until(t, find.textContaining('전체 문단 · Markdown'));
    await tap(t, find.text('취소'));
    await t.pumpWidget(const SizedBox.shrink());
  });
}
