import 'dart:io';
import 'package:reshet_app/database/database_service.dart';
import 'package:reshet_app/ui/scripture_screen.dart';
import 'package:reshet_app/ui/readability_controller.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'translation_workspace_test.dart'
    show Books, field, phrase, input, until;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:reshet_app/ui/safety_dialog.dart';
import 'package:reshet_app/ui/readability.dart';
import 'package:reshet_app/ui/translation_notice.dart';
import 'package:reshet_app/domain/word/word_detail_like_display_item.dart';
import 'package:reshet_app/data/repositories/scripture_repository.dart';
import '../../tool/readability_safety_trial.dart' show TrialPreview;

void main() {
  const word = WordDetailLikeDisplayItem(
    spellings: ['시험 단어'],
    language: '한국어',
    meanings: ['첫 의미', '두 번째 의미'],
  );
  const relation = RelationDeletion('가 → 나 · 가상 유형', canApprove: true);
  void size(WidgetTester t, Size size) {
    t.view.physicalSize = size;
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
  }

  Future<void> tap(WidgetTester t, Finder f) async {
    await t.ensureVisible(f);
    await t.pumpAndSettle();
    await t.tap(f);
    await t.pumpAndSettle();
  }

  Future<void> open(
    WidgetTester t,
    Widget dialog, {
    bool dark = false,
    double scale = 1,
    ValueChanged<bool?>? result,
  }) async {
    await t.pumpWidget(
      MaterialApp(
        theme: Readability.theme(
          ColorScheme.fromSeed(
            seedColor: Colors.blueGrey,
            brightness: dark ? Brightness.dark : Brightness.light,
          ),
          const ReadingSizes(general: 150),
        ),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(textScaler: TextScaler.linear(scale)),
          child: child!,
        ),
        home: Scaffold(
          body: Builder(
            builder: (ctx) => TextButton(
              onPressed: () async {
                final selected = await showDialog<bool>(
                  context: ctx,
                  builder: (_) => dialog,
                );
                result?.call(selected);
              },
              child: const Text('열기'),
            ),
          ),
        ),
      ),
    );
    await tap(t, find.text('열기'));
  }

  for (final dims in [
    const Size(1366, 768),
    const Size(800, 480),
    const Size(390, 844),
    const Size(360, 640),
  ]) {
    for (final dark in [false, true]) {
      testWidgets('경고 5종 150% · $dims dark=$dark', (t) async {
        size(t, dims);
        for (final dialog in const <Widget>[
          DataConfirmation(DataAction.backup),
          DataConfirmation(DataAction.restore),
          DataConfirmation(DataAction.replace),
          WordDeletion(word, 7),
          relation,
        ]) {
          bool? result = true;
          await open(
            t,
            dialog,
            dark: dark,
            scale: dark ? 1.5 : 1,
            result: (v) => result = v,
          );
          expect(find.byType(AlertDialog), findsOneWidget);
          expect(find.byType(FilledButton).hitTestable(), findsOneWidget);
          expect(t.takeException(), isNull);
          await tap(t, find.byType(TextButton).last);
          expect(result, isNull);
          expect(find.byType(AlertDialog), findsNothing);
        }
      });
    }
  }
  testWidgets('확인 창 기본 키는 취소이며 관계 승인으로도 넘어가지 않는다', (t) async {
    for (final dialog in const <Widget>[
      WordDeletion(word, 0),
      relation,
      DataConfirmation(DataAction.replace),
      DataConfirmation(DataAction.restore),
    ]) {
      bool? result = true;
      await open(t, dialog, result: (v) => result = v);
      await t.sendKeyEvent(LogicalKeyboardKey.enter);
      await t.pumpAndSettle();
      expect(result, isNull);
      expect(find.byType(AlertDialog), findsNothing);
    }
  });
  testWidgets('Strong 없는 단어 식별과 연결 개수 0·7, 실행 버튼', (t) async {
    for (final count in [0, 7]) {
      bool? value;
      await open(t, WordDeletion(word, count), result: (v) => value = v);
      expect(find.textContaining('시험 단어 · 한국어'), findsOneWidget);
      expect(find.text('첫 의미 · 두 번째 의미'), findsOneWidget);
      expect(find.text('함께 삭제되는 관계 $count개'), findsOneWidget);
      await tap(t, find.byType(FilledButton));
      expect(value, true);
    }
  });
  test('저장된 방향을 보존하고 미정 상태를 구분한다', () {
    for (final (code, label) in [
      ('w1_to_w2', '가 → 나'),
      ('w2_to_w1', '나 → 가'),
      ('undirected', '가 ↔ 나 (방향 없음)'),
      ('unknown', '가 · 나 (방향 미정)'),
      (null, '가 · 나 (방향 확인 필요)'),
    ]) {
      expect(savedPair('가', '나', code, '유형'), '$label · 유형');
    }
  });
  testWidgets('관계 삭제 방식 선택 및 승인 불가 상태', (t) async {
    for (final approval in [false, true]) {
      bool? result;
      await open(t, relation, result: (v) => result = v);
      expect(find.textContaining('변경 이력'), findsOneWidget);
      await tap(
        t,
        approval ? find.text('삭제 승인 및 기록') : find.byType(FilledButton),
      );
      expect(result, !approval);
    }
    await open(t, const RelationDeletion('단어 쌍', canApprove: false));
    expect(find.text('삭제 승인 및 기록'), findsNothing);
    await t.sendKeyEvent(LogicalKeyboardKey.escape);
    await t.pumpAndSettle();
    expect(find.byType(AlertDialog), findsNothing);
  });
  testWidgets('복구 중단 경고는 시간 경과·바깥 클릭·뒤로 가기 후에도 남는다', (t) async {
    size(t, const Size(800, 600));
    await t.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (ctx) => TextButton(
              onPressed: () => showSafetyError(
                ctx,
                title: '원본 복구 실패',
                message: recoveryStopMessage,
                critical: true,
                code: 'restore / rollback',
              ),
              child: const Text('열기'),
            ),
          ),
        ),
      ),
    );
    await tap(t, find.text('열기'));
    await t.pump(const Duration(minutes: 1));
    await t.tapAt(const Offset(2, 2));
    await t.binding.handlePopRoute();
    await t.pumpAndSettle();
    expect(find.text(recoveryStopMessage), findsOneWidget);
    expect(find.text('restore / rollback'), findsNothing);
    await tap(t, find.text('기술 정보'));
    expect(find.text('restore / rollback'), findsOneWidget);
    await tap(t, find.text('확인'));
    expect(find.byType(AlertDialog), findsNothing);
  });
  test('누락·판본 변경·읽기 실패 구분 및 경로 비노출', () {
    expect(sourceNotice(const ReaderError('파일 미설치')), contains('자료가 없습니다'));
    expect(
      sourceNotice(const ReaderError('판본 또는 위치 변경')),
      contains('범위가 다릅니다'),
    );
    final error = sourceNotice(Exception('PRIVATE_PATH'));
    expect(error, contains('읽을 수 없습니다'));
    expect(error, isNot(contains('PRIVATE_PATH')));
    expect(error, contains('기존 범위와 번역을 유지합니다'));
  });
  testWidgets('사용자 시험 모의 화면 · 저장 실패와 복구 안내, 두 테마', (t) async {
    size(t, const Size(800, 600));
    await t.pumpWidget(const TrialPreview());
    await t.pumpAndSettle();
    await tap(t, find.text('다크'));
    await tap(t, find.text('150%'));
    await tap(t, find.text('1. 데이터 백업'));
    await tap(t, find.text('취소'));
    await t.scrollUntilVisible(find.text('재시도'), 250);
    await tap(t, find.text('번역문 복사'));
    expect(find.textContaining('클립보드를 변경하지'), findsOneWidget);
    await tap(t, find.text('재시도'));
    expect(find.textContaining('실제 저장은'), findsOneWidget);
    await t.scrollUntilVisible(find.text('복사 실패 상황 보기'), -180);
    await tap(t, find.text('복사 실패 상황 보기'));
    await tap(t, find.text('번역문 복사'));
    expect(find.textContaining('복사 실패 ·'), findsOneWidget);
    await tap(t, find.text('재시도'));
    expect(find.textContaining('실제 저장은'), findsOneWidget);
    await t.scrollUntilVisible(find.text('7. 화면 갱신 실패 예시'), 250);
    await tap(t, find.text('7. 화면 갱신 실패 예시'));
    expect(find.text(refreshMessage), findsOneWidget);
    await tap(t, find.text('확인'));
    expect(t.takeException(), isNull);
  });
  group('저장 장애 격리 사본', () {
    setUp(() async {
      SharedPreferences.setMockInitialValues({});
      await DatabaseService.initialize();
      final root = await Directory.systemTemp.createTemp('r2-draft-');
      await File('data/reshet_seed.db').copy('${root.path}/reshet_work.db');
      DatabaseService.setDataRootOverrideForTest(root.path);
      addTearDown(() async {
        await DatabaseService.closeDatabase();
        DatabaseService.setDataRootOverrideForTest(null);
        await root.delete(recursive: true);
      });
      final db = await DatabaseService.openDatabaseFile();
      expect(
        await FileSystemEntity.identical(root.path, File(db.path).parent.path),
        isTrue,
      );
    });
    testWidgets('좁은 창 150% · 격리 초안 실패 후 복사, 선택 범위 유지와 재시도', (t) async {
      final db = DatabaseService.currentWorkDatabase!;
      String? copied;
      bool failCopy = true;
      final messenger = t.binding.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
        if (call.method == 'Clipboard.setData') {
          if (failCopy) throw PlatformException(code: 'clipboard_unavailable');
          copied = call.arguments['text'] as String;
        }
        return null;
      });
      addTearDown(
        () => messenger.setMockMethodCallHandler(SystemChannels.platform, null),
      );
      size(t, const Size(480, 680));
      final c = ReadabilityController(const ReadingSizes(general: 150));
      addTearDown(c.dispose);
      await t.pumpWidget(
        Readability(
          controller: c,
          child: MaterialApp(
            theme: Readability.theme(
              ColorScheme.fromSeed(seedColor: Colors.blueGrey),
              c.sizes,
            ),
            home: ScriptureScreen(repository: Books()),
          ),
        ),
      );
      await t.pumpAndSettle();
      await tap(t, find.byTooltip('번역 시작'));
      await tap(t, find.text('작성하기'));
      const entry = TextEditingValue(
        text: phrase,
        selection: TextSelection(baseOffset: 1, extentOffset: 4),
      );
      await t.runAsync(() => db.rawQuery('PRAGMA query_only=ON'));
      try {
        input(t).value = entry;
        await t.pump(const Duration(seconds: 2));
        await until(t, find.text('저장 실패 · 입력 유지'));
        expect(input(t).value, entry);
        final retry = find.text('재시도');
        await t.ensureVisible(retry);
        await t.pumpAndSettle();
        final button = t.getRect(retry);
        void checkReady() {
          expect(find.byType(SnackBar), findsNothing);
          expect(t.getRect(retry), button);
          expect(retry.hitTestable(), findsOneWidget);
          expect(input(t).value, entry);
          expect(find.text('저장 실패 · 입력 유지'), findsOneWidget);
        }

        await tap(t, find.text('번역문 복사'));
        expect(copied, isNull);
        expect(find.textContaining('복사 실패 ·'), findsOneWidget);
        checkReady();
        failCopy = false;
        await tap(t, find.text('번역문 복사'));
        expect(copied, phrase);
        expect(find.text('번역문을 복사했습니다.'), findsOneWidget);
        expect(find.textContaining('복사 실패 ·'), findsNothing);
        checkReady();
        expect(find.byType(TranslationNotice), findsOneWidget);
      } finally {
        await t.runAsync(() => db.rawQuery('PRAGMA query_only=OFF'));
      }
      await tap(t, find.text('재시도'));
      await until(t, find.text('자동 저장됨'));
      expect(find.byType(TranslationNotice), findsNothing);
      expect(field, findsOneWidget);
      expect(input(t).text, phrase);
      await t.pumpWidget(const SizedBox.shrink());
    });
  });
}
