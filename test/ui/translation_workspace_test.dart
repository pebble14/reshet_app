import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:reshet_app/data/repositories/scripture_repository.dart';
import 'package:reshet_app/data/repositories/translation_repository.dart';
import 'package:reshet_app/database/database_service.dart';
import 'package:reshet_app/ui/reader_controller.dart';
import 'package:reshet_app/ui/scripture_screen.dart';
import 'package:reshet_app/ui/translation_workspace.dart';

const book = ReadingBook('OSHB', 'Gen', 'v1', 'test', [
  Passage('1', '1', 1, ['A', 'B', 'C'], [], []),
  Passage('1', '2', 1, ['D', 'E'], [], []),
  Passage('2', '1', 1, ['F', 'G'], [], []),
  Passage('2', '2', 1, [], [], ['note']),
  Passage('2', '3', 1, [], [], []),
]);

class Books extends ScriptureRepository {
  Books({this.missing = false}) : super(Directory('unused'));
  final bool missing;
  bool updated = false;
  @override
  Future<void> open() async {
    if (missing) throw const ReaderError('원문 없음');
  }

  @override
  List<String> books(String edition) => ['Gen'];
  @override
  Future<ReadingBook> load(String edition, [String? code]) async {
    if (missing) throw const ReaderError('원문 없음');
    return edition == 'OSHB' && !updated
        ? book
        : ReadingBook(edition, 'Gen', 'v2', 'other', book.rows);
  }
}

final field = find.byKey(const ValueKey('translation-body'));
TextEditingController input(WidgetTester t) =>
    t.widget<TextField>(field).controller!;
Future<void> until(WidgetTester t, Finder f, {bool gone = false}) async {
  for (int i = 0; i < 120; i++) {
    await t.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 20)),
    );
    await t.pump(const Duration(milliseconds: 70));
    if (f.evaluate().isEmpty == gone) {
      await t.pump(const Duration(milliseconds: 400));
      return;
    }
  }
  expect(f, gone ? findsNothing : findsWidgets);
}

Future<ReaderController> open(
  WidgetTester t, {
  bool missing = false,
  Size size = const Size(1200, 840),
}) async {
  await t.binding.setSurfaceSize(size);
  addTearDown(() => t.binding.setSurfaceSize(null));
  await t.pumpWidget(
    MaterialApp(
      home: ScriptureScreen(repository: Books(missing: missing)),
    ),
  );
  await t.pumpAndSettle();
  return t
      .widget<TranslationWorkspace>(find.byType(TranslationWorkspace))
      .reader;
}

Future<void> start(WidgetTester t) async {
  await t.tap(find.text('번역 시작'));
  await t.pumpAndSettle();
  await t.tap(find.text('작성하기'));
  await t.pumpAndSettle();
  expect(field, findsOneWidget);
}

const repo = TranslationRepository();
const phrase = '가상 초안\n두 번째 문장';
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const source = String.fromEnvironment(
    'READER_APPROVAL_COPY',
    defaultValue: 'data/reshet_seed.db',
  );
  const stage = String.fromEnvironment('TRANSLATION_RESTART');
  late Directory dir;
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await DatabaseService.initialize();
    dir = stage.isEmpty
        ? await Directory.systemTemp.createTemp('r73-')
        : Directory('build/translation_restart').absolute;
    if (stage != 'restore') {
      await dir.create(recursive: true);
      await File(source).copy('${dir.path}/reshet_work.db');
    }
    DatabaseService.setDataRootOverrideForTest(dir.path);
    final db = await DatabaseService.openDatabaseFile();
    expect(
      await FileSystemEntity.identical(File(db.path).parent.path, dir.path),
      isTrue,
    );
  });
  tearDown(() async {
    final db = await DatabaseService.openDatabaseFile();
    expect(
      (await db.rawQuery('pragma integrity_check')).single.values.single,
      'ok',
    );
    expect(await db.rawQuery('pragma foreign_key_check'), isEmpty);
    await DatabaseService.closeDatabase();
    DatabaseService.setDataRootOverrideForTest(null);
    if (stage.isEmpty) await dir.delete(recursive: true);
  });
  if (stage.isNotEmpty) {
    testWidgets('별도 프로세스 초안 $stage', (t) async {
      await open(t);
      if (stage == 'save') {
        await start(t);
        input(t).value = const TextEditingValue(
          text: phrase,
          selection: TextSelection(baseOffset: 1, extentOffset: 4),
        );
        await t.pump(const Duration(seconds: 2));
        await until(t, find.text('자동 저장됨'));
      } else {
        await t.tap(find.byTooltip('내 번역'));
        await until(t, find.text(phrase));
        await t.tap(find.text(phrase));
        await until(t, field);
        expect(input(t).text, phrase);
        expect(
          input(t).selection,
          const TextSelection(baseOffset: 1, extentOffset: 4),
        );
      }
      await t.pumpWidget(const SizedBox.shrink());
    });
    return;
  }
  if (const bool.fromEnvironment('REAL_READER')) {
    testWidgets('v3 원문 고후 13장 판본 분할과 채택 범위 유지', (t) async {
      await t.binding.setSurfaceSize(const Size(1120, 720));
      addTearDown(() => t.binding.setSurfaceSize(null));
      final real = ScriptureRepository(
        Directory('build/reader_trial_v3/scripture'),
      );
      await t.pumpWidget(MaterialApp(home: ScriptureScreen(repository: real)));
      await until(t, find.byTooltip('자료 정보'));
      final reader = t
          .widget<TranslationWorkspace>(find.byType(TranslationWorkspace))
          .reader;
      await t.runAsync(() async {
        await reader.open(0, 'SBL', '2Cor');
        final start = reader.state.panes.first.book.find('13', '12');
        await reader.chooseRange(0, start, start, append: false);
        await reader.open(1, 'RP', '2CO');
      });
      await t.pumpAndSettle();
      expect(reader.state.panes.last.marks.length, 2);
      await start(t);
      await t.enterText(field, phrase);
      await t.pump(const Duration(seconds: 2));
      await until(t, find.text('자동 저장됨'));
      final saved = await t.runAsync(
        () async => repo.load((await repo.units()).single),
      );
      final r = saved!.text.ranges.single;
      expect((r.edition, r.chapter, r.verse), ('SBL', '13', '12'));
      await t.runAsync(
        () => reader.select(0, reader.state.panes.first.row, start: 5, end: 10),
      );
      await t.pumpAndSettle();
      expect(reader.state.panes.last.marks.length, 1);
      expect(input(t).text, phrase);
      await t.tap(find.byTooltip('채택 원문으로 이동'));
      await until(t, find.textContaining('채택 원전 · SBL'));
      expect(reader.state.panes.first.marks.single.start, 0);
      expect(reader.state.panes.last.marks.length, 2);
      await t.pumpWidget(const SizedBox.shrink());
    });
  }
  test('단일 절과 단어, 각주·빈 절 거부', () {
    final p = ReaderPane(book, 0);
    expect(translationSelection(p).single.start, isNull);
    final r = translationSelection(
      ReaderPane(book, 0, marks: const [(row: 0, start: 1, end: 2)]),
    ).single;
    expect((r.start, r.end), (1, 2));
    for (final i in [3, 4]) {
      expect(
        () => translationSelection(ReaderPane(book, i)),
        throwsA(isA<ReaderError>()),
      );
    }
  });
  testWidgets('장 경계·한글 조합과 자동 저장, 판본 변경 후 채택 원전 복귀', (t) async {
    final reader = await open(t);
    await reader.chooseRange(0, 0, 2, append: false);
    await t.pumpAndSettle();
    await start(t);
    await t.showKeyboard(field);
    const value = TextEditingValue(
      text: phrase,
      selection: TextSelection.collapsed(offset: 3),
      composing: TextRange(start: 2, end: 3),
    );
    t.testTextInput.updateEditingValue(value);
    await t.pump(const Duration(seconds: 2));
    await until(t, find.text('자동 저장됨'));
    expect(input(t).value, value);
    await reader.open(0, 'LXX');
    await t.pumpAndSettle();
    expect(find.textContaining('채택 원전 · OSHB'), findsOneWidget);
    expect(input(t).text, phrase);
    await t.tap(find.byTooltip('채택 원문으로 이동'));
    await t.pumpAndSettle();
    expect(reader.state.panes.first.book.edition, 'OSHB');
    expect(reader.state.panes.first.marks.length, 3);
    await t.tap(find.text('저장'));
    await until(t, find.text('직접 저장됨'));
    final saved = await t.runAsync(
      () async => repo.load((await repo.units()).single),
    );
    expect(saved!.text.ranges.map((r) => r.chapter), ['1', '1', '2']);
    expect(saved.text.body, phrase);
    expect(saved.head, 1);
    await t.tap(find.byTooltip('작성 닫기'));
    await until(t, field, gone: true);
    await t.tap(find.byTooltip('내 번역'));
    await until(t, find.text(phrase));
    await t.tap(find.text(phrase));
    await until(t, field);
    expect(input(t).selection.extentOffset, 3);
    await t.pumpWidget(const SizedBox.shrink());
  });
  testWidgets('저장 실패 시 닫기 차단, 재시도 후 자료 누락 상태에서도 복구', (t) async {
    final reader = await open(t);
    await reader.chooseRange(0, 0, 0, append: false);
    await reader.chooseRange(0, 2, 2, append: true);
    await t.pumpAndSettle();
    await start(t);
    final db = DatabaseService.currentWorkDatabase!;
    await t.runAsync(() async {
      await db.rawQuery('PRAGMA query_only=ON');
    });
    await t.enterText(field, phrase);
    await t.tap(find.byTooltip('작성 닫기'));
    await until(t, find.textContaining('저장 실패'));
    expect(input(t).text, phrase);
    await t.runAsync(() async {
      await db.rawQuery('PRAGMA query_only=OFF');
    });
    await t.tap(find.text('재시도'));
    await until(t, find.text('자동 저장됨'));
    await t.pumpWidget(const SizedBox.shrink());
    await t.runAsync(() async {
      await DatabaseService.closeDatabase();
      await DatabaseService.openDatabaseFile();
    });
    await open(t, missing: true, size: const Size(420, 610));
    await t.tap(find.byTooltip('내 번역'));
    await until(t, find.text(phrase));
    await t.tap(find.text(phrase));
    await until(t, field);
    expect(input(t).text, phrase);
    expect(find.textContaining('기존 범위와 번역'), findsOneWidget);
    final saved = await t.runAsync(
      () async => repo.load((await repo.units()).single),
    );
    expect(saved!.text.ranges.map((r) => r.chapter), ['1', '2']);
    await t.pumpWidget(const SizedBox.shrink());
  });
  testWidgets('한 절 두 문장과 버전이 바뀐 원문은 기존 참조 유지', (t) async {
    final reader = await open(t);
    await start(t);
    const sentences = '첫 번째 가상 문장입니다. 두 번째 가상 문장입니다.';
    await t.enterText(field, sentences);
    await t.tap(find.byTooltip('작성 닫기'));
    await until(t, field, gone: true);
    (reader.repo as Books).updated = true;
    await t.tap(find.byTooltip('내 번역'));
    await until(t, find.text(sentences));
    await t.tap(find.text(sentences));
    await until(t, field);
    expect(find.textContaining('기존 범위와 번역'), findsOneWidget);
    expect(input(t).text, sentences);
    await t.enterText(field, '$sentences 추가');
    await t.tap(find.byTooltip('작성 닫기'));
    await until(t, field, gone: true);
    final saved = await t.runAsync(
      () async => repo.load((await repo.units()).single),
    );
    expect(saved!.text.ranges.single.version, 'v1');
    expect(saved.text.body, '$sentences 추가');
    await t.pumpWidget(const SizedBox.shrink());
  });
  testWidgets('낮은 화면에서 단어 선택·작성 확대와 원문 전환', (t) async {
    final reader = await open(t, size: const Size(800, 600));
    await reader.select(0, 0, start: 1, end: 2);
    await t.pumpAndSettle();
    await start(t);
    expect(find.textContaining('[2–2]'), findsOneWidget);
    await t.tap(find.byTooltip('작성 영역 확대'));
    await t.pumpAndSettle();
    expect(find.byTooltip('자료 정보'), findsNothing);
    await t.tap(find.byTooltip('원문과 함께 보기'));
    await t.pumpAndSettle();
    expect(find.byTooltip('자료 정보'), findsOneWidget);
    await t.pumpWidget(const SizedBox.shrink());
  });
  testWidgets('자동 저장 전 뒤로 가면 즉시 저장하고 원문으로 복귀', (t) async {
    await open(t);
    await start(t);
    await t.enterText(field, '즉시 저장');
    await t.binding.handlePopRoute();
    await until(t, field, gone: true);
    final saved = await t.runAsync(
      () async => repo.load((await repo.units()).single),
    );
    expect(saved!.text.body, '즉시 저장');
    await t.pumpWidget(const SizedBox.shrink());
  });
}
