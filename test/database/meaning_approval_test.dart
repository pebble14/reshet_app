import 'package:reshet_app/ui/home_screen.dart';
import 'package:reshet_app/ui/word_detail_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:reshet_app/ui/approval_summary_screen.dart';
import 'dart:async';
import 'package:reshet_app/domain/word/approval_summary.dart';
import 'package:reshet_app/ui/approval_summary_controller.dart';
import 'package:reshet_app/ui/word_search_query.dart';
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
      test(
        '전체·등록·미등록 및 검색 상태가 일치하고 조회로 DB를 변경하지 않는다',
        () async {
          final before = await File(db.path).readAsBytes();
          final watch = Stopwatch()..start();
          final summary = (await approvals.summary())!;
          final initial = watch.elapsedMilliseconds;
          expect(summary.strong.length, 14298);
          expect(summary.other.length, 846);
          expect(summary.ambiguous, isEmpty);
          expect(summary.words(WordScope.hebrew).length, 8674);
          expect(summary.words(WordScope.greek).length, 5624);
          final missing = summary.words(WordScope.missing);
          expect(missing.length, 111);
          expect(missing.where((e) => e.notUsed).length, 101);
          expect(
            summary.strong
                .where((e) => e.status == MeaningStatus.approved)
                .length,
            1510,
          );
          expect(
            summary.strong
                .where((e) => e.status == MeaningStatus.pending)
                .length,
            12788,
          );
          final ids = summary.strong
              .where((e) => e.id != null)
              .map((e) => e.id!)
              .take(450)
              .toList();
          final states = (await approvals.statuses(ids))!;
          expect(states.length, 450);
          for (final e in summary.strong.where(
            (e) => states.containsKey(e.id),
          )) {
            expect(states[e.id], e.status);
          }
          expect(
            (await runWordSearchQuery(
              repository: words,
              query: 'H2416',
            )).single.approvalStatus,
            MeaningStatus.approved,
          );
          final ctl = ApprovalSummaryController('');
          addTearDown(ctl.dispose);
          await ctl.refresh();
          expect(ctl.error, isNull);
          expect(
            ctl.filtered(WordScope.strong, MeaningStatus.approved).length,
            1510,
          );
          await ctl.search('H1649');
          expect(ctl.filtered(WordScope.missing, null).single.strong, 'H1649');
          await ctl.search('하다');
          expect(ctl.error, isNull);
          expect(ctl.matches!.length, greaterThan(200));
          final matched = ctl.filtered(WordScope.strong, null);
          expect(matched.length, greaterThan(200));
          expect(
            ctl.filtered(WordScope.strong, MeaningStatus.pending),
            matched.where((e) => e.status == MeaningStatus.pending),
          );
          watch.reset();
          await ctl.refresh();
          expect(ctl.error, isNull);
          debugPrint(
            '2-6 전체 집계 ${initial}ms, 검색 포함 갱신 ${watch.elapsedMilliseconds}ms, 검색 결과 ${matched.length}개',
          );
          expect(await File(db.path).readAsBytes(), orderedEquals(before));
        },
        timeout: const Timeout(Duration(minutes: 2)),
      );

      test('의미 편집·보류·해제·취소 뒤 집계와 검색을 갱신한다', () async {
        final ctl = ApprovalSummaryController('H2416');
        addTearDown(ctl.dispose);
        await ctl.refresh();
        Future<void> check(MeaningStatus status) async {
          if (ctl.loading) {
            final done = Completer<void>();
            void changed() {
              if (!ctl.loading && !done.isCompleted) done.complete();
            }

            ctl.addListener(changed);
            await done.future.timeout(const Duration(seconds: 20));
            ctl.removeListener(changed);
          }
          expect(ctl.error, isNull);
          expect(ctl.filtered(WordScope.strong, null).single.status, status);
          expect((await approvals.statuses([life]))![life], status);
        }

        await check(MeaningStatus.approved);
        final original = (await get(life)).current.map((e) => e.text).toList();
        await edit(life, [...original, '시험']);
        await check(MeaningStatus.review);
        await undo();
        await check(MeaningStatus.approved);
        await approvals.decide(
          MeaningRequest(await get(life), MeaningAction.hold, reason: '시험'),
        );
        await check(MeaningStatus.held);
        await undo();
        await check(MeaningStatus.approved);
        await approvals.decide(
          MeaningRequest(await get(life), MeaningAction.revoke),
        );
        await check(MeaningStatus.pending);
      });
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

      testWidgets('번호 없는 어휘는 표기와 음역, 언어와 의미를 표시하고 UUID로 상세를 연다', (
        tester,
      ) async {
        await tester.binding.setSurfaceSize(const Size(800, 1250));
        addTearDown(() => tester.binding.setSurfaceSize(null));
        final id = await tester.runAsync(
          () async =>
              (await db.rawQuery(
                    "SELECT word_id FROM word_expression_set WHERE spelling=? AND is_representative=1",
                    ['μουσική'],
                  )).single['word_id']
                  as String,
        );
        await tester.pumpWidget(
          const MaterialApp(home: ApprovalSummaryScreen()),
        );
        await waitText(tester, '번호 없음·범위 밖 846');
        await tester.tap(find.text('번호 없음·범위 밖 846'));
        await tester.pumpAndSettle();
        final spelling = find.text('μουσική');
        expect(spelling, findsOneWidget);
        final row = find.ancestor(
          of: spelling,
          matching: find.byType(ListTile),
        );
        for (final value in [
          '음역  무시케',
          '언어  헬라어',
          '의미  음악 · 음악에 맞춘 서정시 · 예술',
        ]) {
          expect(
            find.descendant(
              of: row,
              matching: find.text(value, findRichText: true),
            ),
            findsOneWidget,
          );
        }
        expect(find.textContaining(id!, findRichText: true), findsNothing);
        await tester.tap(spelling);
        await waitText(tester, '그래프 보기');
        expect(
          tester.widget<WordDetailScreen>(find.byType(WordDetailScreen)).wordId,
          id,
        );
        await tester.pumpWidget(const SizedBox());
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 100)),
        );
        await tester.pump(const Duration(seconds: 11));
      });
      testWidgets('현황에서 미등록 목록과 일반 관계 승인 목록을 열고 돌아온다', (tester) async {
        await tester.binding.setSurfaceSize(const Size(1100, 1400));
        addTearDown(() => tester.binding.setSurfaceSize(null));
        await tester.pumpWidget(
          const MaterialApp(home: ApprovalSummaryScreen()),
        );
        await waitText(tester, '미등록 111');
        expect(find.text('승인 완료  1510'), findsOneWidget);
        await tester.tap(find.text('미등록 111'));
        await tester.pumpAndSettle();
        expect(find.text('111개'), findsOneWidget);
        expect(find.text('H1649'), findsOneWidget);
        await tester.tap(find.byType(BackButton));
        await tester.pumpAndSettle();
        await tester.tap(find.text('승인 완료  1459'));
        await waitText(tester, '1459건');
        await tester.tap(find.byType(ExpansionTile).first);
        await tester.pumpAndSettle();
        expect(find.text('승인 이력'), findsOneWidget);
        await tester.pumpWidget(const SizedBox());
      });
      testWidgets('UUID 작업 사본에서 홈 검색 상태와 필터를 확인하고 상세로 이동한다', (tester) async {
        SharedPreferences.setMockInitialValues({
          'first_run_brand_intro_seen': true,
        });
        await tester.binding.setSurfaceSize(const Size(800, 1600));
        addTearDown(() => tester.binding.setSurfaceSize(null));
        await tester.pumpWidget(const MaterialApp(home: HomeScreen()));
        await waitText(tester, '검색 (표기·음역·발음·의미·스트롱)');
        final field = find.widgetWithText(TextField, '검색 (표기·음역·발음·의미·스트롱)');
        await tester.enterText(field, 'H2416');
        await tester.testTextInput.receiveAction(TextInputAction.done);
        final label = find.textContaining('승인 완료');
        for (int step = 0; step < 60 && label.evaluate().isEmpty; step++) {
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 40)),
          );
          await tester.pump(const Duration(milliseconds: 100));
        }
        expect(label, findsOneWidget);
        await tester.tap(find.byTooltip('승인 상태별 검색'));
        await tester.pump();
        await waitText(tester, '1개');
        expect(find.text('승인 완료'), findsOneWidget);
        await tester.tap(find.widgetWithText(ListTile, 'H2416'));
        for (
          int step = 0;
          step < 60 && find.byType(WordDetailScreen).evaluate().isEmpty;
          step++
        ) {
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 40)),
          );
          await tester.pump(const Duration(milliseconds: 100));
        }
        await tester.pumpAndSettle();
        expect(
          tester.widget<WordDetailScreen>(find.byType(WordDetailScreen)).wordId,
          life,
        );
        await waitText(tester, '연결 관계 5건');
        await tester.pumpWidget(const SizedBox());
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 100)),
        );
        await tester.pump(const Duration(seconds: 11));
      });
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
