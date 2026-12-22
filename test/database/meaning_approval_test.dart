import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:reshet_app/database/database_service.dart';
import 'package:reshet_app/database/meaning_approval_store.dart';
import 'package:reshet_app/database/word_id_migration.dart';
import 'package:reshet_app/data/repositories/research_approval_repository.dart';
import 'package:reshet_app/data/repositories/word_repository.dart';
import 'package:reshet_app/domain/word/meaning_approval.dart';
import 'package:reshet_app/domain/word/word_write_models.dart';
import 'package:reshet_app/domain/word/word_write_service.dart';
import 'package:reshet_app/ui/word_info_panel.dart';
import 'package:reshet_app/ui/word_edit_screen.dart';
import 'package:sqflite_common/sqlite_api.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const approvals = ResearchApprovalRepository();
  final words = WordRepository();
  late Directory temp;
  late String life, soul;
  late Database db;
  Future<MeaningApproval> get(String id) async => (await approvals.read(id))!;
  Future<void> reopen() async {
    await DatabaseService.closeDatabase();
    db = await DatabaseService.openDatabaseFile();
    expect(p.dirname(db.path), temp.path);
  }

  Future<void> edit(
    String id,
    List<String> meanings, {
    MeaningRequest? approval,
    String? note,
  }) async {
    final seed = (await words.getWordEditSeedForDetailEdit(id))!;
    await WordWriteService(repository: words).execute(
      UpdateWordCommand(
        wordId: id,
        approval: approval,
        payload: CanonicalWordWritePayload(
          language: seed.language,
          languageIdentity: seed.languageIdentity,
          strongNumber: seed.strongNumber,
          meanings: meanings,
          note: note ?? seed.note,
          expressionSets: [
            for (final e in seed.expressionReadResult.sets)
              CanonicalExpressionWriteSet(
                spelling: e.spelling,
                transliteration: e.transliteration,
                pronunciation: e.pronunciation,
                pronunciationNotation: e.pronunciationNotation,
                pronunciationNotationName: e.pronunciationNotationName,
                seq: e.seq,
                isRepresentative: e.isRepresentative,
              ),
          ],
        ),
      ),
    );
  }

  Future<void> undo() async =>
      expect((await words.undoLastChange()).didUndo, true);
  setUpAll(() async {
    await DatabaseService.initialize();
    DatabaseService.configureWordUuidMigration(
      enabled: true,
      releaseWordIds: ReleaseWordIdCatalog.fromJson(
        await rootBundle.loadString(ReleaseWordIdCatalog.assetPath),
      ),
    );
  });
  setUp(() async {
    temp = await Directory.systemTemp.createTemp('reshet-approval-');
    DatabaseService.setDataRootOverrideForTest(temp.path);
  });
  tearDown(() async {
    await DatabaseService.closeDatabase();
    DatabaseService.setDataRootOverrideForTest(null);
    await temp.delete(recursive: true);
  });
  test('기존 seed에는 승인 테이블이 생기지 않는다', () async {
    await File('data/reshet_seed.db').copy(p.join(temp.path, 'reshet_work.db'));
    await reopen();
    expect(await approvals.read('none'), isNull);
    expect(
      await db.rawQuery(
        "SELECT * FROM sqlite_master WHERE name LIKE 'RESEARCH_%'",
      ),
      isEmpty,
    );
  });
  group(
    '2-3 승인 이전 사본',
    () {
      setUp(() async {
        await File(
          'data/reshet_work.db',
        ).copy(p.join(temp.path, 'reshet_work.db'));
        await reopen();
        life = (await words.searchStrongExactMap('H2416')).single.wordId;
        soul = (await words.searchStrongExactMap('H5315')).single.wordId;
      });
      tearDown(() async {
        expect(
          (await db.rawQuery('pragma integrity_check')).single.values.single,
          'ok',
        );
        expect(await db.rawQuery('pragma foreign_key_check'), isEmpty);
      });
      test(
        '이전된 1510개 의미 승인을 실제 조회 경로로 판독한다',
        () async {
          final ids = await db.query(
            'RESEARCH_SUBJECT',
            columns: ['word_id'],
            where: "subject_type='meaning'",
          );
          expect(ids.length, 1510);
          var total = 0;
          await db.transaction((txn) async {
            for (final row in ids) {
              final state = await MeaningApprovalStore.read(
                txn,
                row['word_id'] as String,
              );
              expect(
                state.status,
                MeaningStatus.approved,
                reason: state.strong,
              );
              total += state.current.length;
            }
          }, exclusive: false);
          expect(total, 1839);
        },
        timeout: const Timeout(Duration(minutes: 2)),
      );
      test('이전한 승인과 과거 보류 및 관계의 독립성', () async {
        expect((await get(life)).status, MeaningStatus.approved);
        expect((await get(life)).current.length, 5);
        expect((await get(soul)).status, MeaningStatus.pending);
        expect((await words.undoLastChange()).didUndo, false);
        final held = (await words.searchStrongExactMap('H1833')).single.wordId;
        expect((await get(held)).history.length, 4);
        expect((await get(held)).status, MeaningStatus.approved);
        expect(
          (await db.rawQuery(
            "SELECT count(*) FROM RESEARCH_SUBJECT WHERE subject_type='meaning'",
          )).single.values.single,
          1510,
        );
      });
      test('직접 승인, 중복 방지, 명시적 해제 및 연속 취소, 재실행', () async {
        final initial = await get(soul);
        await approvals.decide(
          MeaningRequest(initial, MeaningAction.approve, reason: '시험'),
        );
        await reopen();
        final approved = await get(soul);
        expect(approved.status, MeaningStatus.approved);
        expect(approved.active!.reason, '시험');
        for (final stale in [initial, approved]) {
          await expectLater(
            approvals.decide(MeaningRequest(stale, MeaningAction.approve)),
            throwsStateError,
          );
        }
        await approvals.decide(MeaningRequest(approved, MeaningAction.revoke));
        expect((await get(soul)).status, MeaningStatus.pending);
        await undo();
        expect((await get(soul)).status, MeaningStatus.approved);
        await undo();
        await reopen();
        expect((await get(soul)).status, MeaningStatus.pending);
        expect((await get(soul)).history.length, 4);
        expect((await words.undoLastChange()).didUndo, false);
        expect(
          (await db.rawQuery(
            "SELECT count(*) FROM RESEARCH_RELATION_SNAPSHOT",
          )).single.values.single,
          1482,
        );
      });
      test('보류 사유 필수, 재개는 미승인, 보류에서 승인 및 취소', () async {
        final start = await get(life);
        await expectLater(
          approvals.decide(
            MeaningRequest(start, MeaningAction.hold, reason: '  '),
          ),
          throwsStateError,
        );
        await approvals.decide(
          MeaningRequest(start, MeaningAction.hold, reason: '근거', reopen: '조건'),
        );
        final held = await get(life);
        expect(held.status, MeaningStatus.held);
        expect(held.active!.reopen, '조건');
        await approvals.decide(MeaningRequest(held, MeaningAction.resume));
        expect((await get(life)).status, MeaningStatus.pending);
        await undo();
        await approvals.decide(
          MeaningRequest(await get(life), MeaningAction.approve),
        );
        expect((await get(life)).status, MeaningStatus.approved);
        await undo();
        expect((await get(life)).status, MeaningStatus.held);
        await undo();
        expect((await get(life)).status, MeaningStatus.approved);
      });
      test('비고·행 ID와 의미 순서 변경 분리, 복귀', () async {
        final start = await get(life);
        final values = start.current.map((v) => v.text).toList();
        await edit(life, values, note: '테스트');
        expect((await get(life)).status, MeaningStatus.approved);
        await edit(life, values.reversed.toList());
        expect((await get(life)).status, MeaningStatus.review);
        await expectLater(
          approvals.decide(MeaningRequest(start, MeaningAction.revoke)),
          throwsStateError,
        );
        await edit(life, values);
        expect((await get(life)).status, MeaningStatus.approved);
      });
      test('다른 대상 및 빈 의미 승인 실패는 전체 롤백', () async {
        final old = await get(life);
        await expectLater(
          edit(soul, [
            '변경',
          ], approval: MeaningRequest(old, MeaningAction.approve)),
          throwsStateError,
        );
        await expectLater(
          edit(life, [], approval: MeaningRequest(old, MeaningAction.approve)),
          throwsStateError,
        );
        expect((await get(life)).matches(old), true);
        expect((await words.undoLastChange()).didUndo, false);
      });
      test('편집과 승인 묶음, 직접 판단과 일반 편집의 취소 순서', () async {
        final old = await get(life);
        await edit(life, [
          '새 의미',
        ], approval: MeaningRequest(old, MeaningAction.approve));
        await reopen();
        expect((await get(life)).status, MeaningStatus.approved);
        await edit(life, ['일반 수정']);
        expect((await get(life)).status, MeaningStatus.review);
        await undo();
        expect((await get(life)).current.single.text, '새 의미');
        await undo();
        await reopen();
        final restored = await get(life);
        expect(restored.current, old.current);
        expect(restored.active?.id, old.active?.id);
        expect(restored.status, MeaningStatus.approved);
      });
      test('손상된 대상의 승인 기록은 차단', () async {
        final initial = await get(life);
        await db.delete(
          'RESEARCH_MEANING_SNAPSHOT',
          where: 'decision_id=? AND seq=2',
          whereArgs: [initial.active!.id],
        );
        await expectLater(approvals.read(life), throwsStateError);
        await expectLater(
          approvals.decide(MeaningRequest(initial, MeaningAction.revoke)),
          throwsStateError,
        );
      });
      Future<void> waitText(WidgetTester tester, String text) async {
        for (int i = 0; i < 60; i++) {
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 40)),
          );
          await tester.pump(const Duration(milliseconds: 100));
          if (find.text(text).evaluate().isNotEmpty) {
            await tester.pump(const Duration(milliseconds: 300));
            return;
          }
        }
        fail('표시 누락: $text');
      }

      testWidgets('상세에서 미승인 의미 확인 및 승인, 이력 조회', (tester) async {
        await tester.binding.setSurfaceSize(const Size(1000, 1600));
        addTearDown(() => tester.binding.setSurfaceSize(null));
        final item = await tester.runAsync(
          () => words.getWordDetailLikeDisplayItemByIdForDetailScreen(soul),
        );
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: WordInfoPanel(
                wordId: soul,
                displayItem: item!,
                onEdit: () {},
              ),
            ),
          ),
        );
        await waitText(tester, '미승인');
        await tester.tap(find.text('현재 의미 승인'));
        await tester.pumpAndSettle();
        await tester.tap(find.widgetWithText(FilledButton, '승인'));
        await waitText(tester, '승인 완료');
        await tester.tap(find.text('승인 이력'));
        await tester.pumpAndSettle();
        expect(find.textContaining('앱 직접 판단'), findsWidgets);
        await tester.pumpWidget(const SizedBox());
      });
      testWidgets('재검토 화면에 의미 순서 비교와 보류 사유 검증을 표시한다', (tester) async {
        await tester.binding.setSurfaceSize(const Size(1100, 1800));
        addTearDown(() => tester.binding.setSurfaceSize(null));
        final item = await tester.runAsync(() async {
          final initial = await get(life);
          await edit(
            life,
            initial.current.reversed.map((v) => v.text).toList(),
          );
          return words.getWordDetailLikeDisplayItemByIdForDetailScreen(life);
        });
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: WordInfoPanel(
                wordId: life,
                displayItem: item!,
                onEdit: () {},
              ),
            ),
          ),
        );
        await waitText(tester, '재검토 필요');
        await tester.tap(find.text('변경 내용 비교'));
        await tester.pumpAndSettle();
        expect(find.text('순서 변경'), findsNWidgets(4));
        await tester.tap(find.text('닫기'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('승인 관리 ▾'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('판단 보류'));
        await tester.pumpAndSettle();
        await tester.tap(find.widgetWithText(FilledButton, '판단 보류'));
        await tester.pumpAndSettle();
        expect(find.text('보류 사유를 입력하세요.'), findsOneWidget);
        await tester.enterText(find.byType(TextFormField).first, '시험 사유');
        await tester.tap(find.widgetWithText(FilledButton, '판단 보류'));
        await waitText(tester, '연구 재개');
        expect(find.textContaining('시험 사유'), findsOneWidget);
        await tester.pumpWidget(const SizedBox());
      });
      testWidgets('편집 화면에 일반 저장과 승인 저장을 구분해 표시', (tester) async {
        await tester.binding.setSurfaceSize(const Size(1200, 2200));
        addTearDown(() => tester.binding.setSurfaceSize(null));
        final seed = await tester.runAsync(
          () => words.getWordEditSeedForDetailEdit(life),
        );
        await tester.pumpWidget(
          MaterialApp(home: WordEditScreen.fromSeed(seed: seed!)),
        );
        await waitText(tester, '저장 후 승인');
        expect(find.text('저장'), findsOneWidget);
        await tester.pumpWidget(const SizedBox());
      });
    },
    skip: const bool.fromEnvironment('RESHET_APPROVAL_TRIAL')
        ? false
        : '2-3 이전 사본에서만 실행',
  );
}
