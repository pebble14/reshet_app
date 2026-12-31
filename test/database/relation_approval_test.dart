import 'package:reshet_app/domain/word/approval_summary.dart';
import 'package:reshet_app/ui/relation_presentation.dart';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:reshet_app/database/database_service.dart';
import 'package:reshet_app/database/relation_approval_store.dart';
import 'package:reshet_app/database/word_id_migration.dart';
import 'package:reshet_app/data/repositories/research_approval_repository.dart';
import 'package:reshet_app/data/repositories/word_repository.dart';
import 'package:reshet_app/domain/word/relation_approval.dart';
import 'package:reshet_app/ui/relation_approval_section.dart';
import 'package:sqflite_common/sqlite_api.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const approvals = ResearchApprovalRepository();
  final words = WordRepository();
  late Directory temp;
  late String life, soul;
  late Database db;
  Future<void> reopen() async {
    await DatabaseService.closeDatabase();
    db = await DatabaseService.openDatabaseFile();
    expect(p.dirname(db.path), temp.path);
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
    expect(await approvals.relation(1), isNull);
    expect(await approvals.summary(), isNull);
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

      Future<RelationApproval> live([int id = 5483]) async =>
          (await approvals.relation(id))!;
      Future<void> act(
        RelationApproval state,
        RelationAction action, [
        String? reason,
      ]) => approvals.decideRelation(
        RelationRequest(state, action, reason: reason, reopen: '추가 근거'),
      );
      Future<void> change(
        RelationApproval state,
        String? note, {
        bool approve = false,
      }) {
        final v = state.value;
        return words.updateRelation(
          relationId: v.id!,
          expected: state,
          approve: approve,
          categoryCode: v.category,
          relationType: v.type,
          directionCode: v.direction,
          statusCode: v.status!,
          description: v.description,
          relationGroupId: v.group,
          note: note,
          source: v.source,
        );
      }

      RelationValue draft() => RelationValue(
        a: life,
        b: soul,
        direction: 'w1_to_w2',
        type: 'literal_translation',
        category: 'translation',
        status: 'hypothesized',
      );
      Future<RelationApproval> candidate() async =>
          (await approvals.candidate(draft()))!;
      Future<int> create(RelationApproval state, {bool approve = true}) =>
          words.createRelation(
            wordId1: life,
            wordId2: soul,
            directionCode: 'w1_to_w2',
            categoryCode: 'translation',
            relationType: 'literal_translation',
            statusCode: 'hypothesized',
            note: null,
            source: null,
            expected: state,
            approve: approve,
          );

      test('번호 없는 846개와 관계 1235건의 양 끝을 대조하고 승인의 Strong은 그대로 둔다', () async {
        final data = (await approvals.summary())!;
        final expected = await db.rawQuery('''
          SELECT w.id,e.spelling FROM WORD_TABLE w JOIN word_expression_set e
          ON w.id=e.word_id AND e.is_representative=1 WHERE w.스트롱넘버 IS NULL
        ''');
        expect(expected.length, 846);
        final titles = {for (final w in data.other) w.id!: w.title};
        for (final r in expected) {
          expect(titles[r['id']], startsWith(r['spelling'] as String));
        }
        final affected = data.current.where(
          (r) => titles.containsKey(r.value.a) || titles.containsKey(r.value.b),
        );
        expect(affected.length, 1235);
        for (final r in affected) {
          for (final id in [r.value.a, r.value.b]) {
            expect(
              r.endpoint(id),
              titles[id] ?? (id == r.value.a ? r.strongA : r.strongB),
            );
          }
        }
        final names = await RelationPresentation.korean(words);
        final pair = await live(8);
        expect(pair.strongA, isNull);
        expect(pair.strongB, 'G0005');
        expect(names.direction(pair, pair.value), 'אַבָּא · 아빠 → G5');
        final both = await live(48);
        expect(both.strongA, isNull);
        expect(both.strongB, isNull);
        expect(names.pair(both), contains('angel'));
        expect(names.pair(both), contains('ángĕlus · 앙겔루스'));
        final connected = (await approvals.connected(
          both.value.a,
        ))!.singleWhere((r) => r.value.id == 48);
        expect(names.pair(connected), names.pair(both));
        expect(connected.matches(both), isTrue);
        await act(both, RelationAction.approve);
        final saved = await live(48);
        expect(saved.approved, isTrue);
        expect(saved.strongA, isNull);
        expect(saved.strongB, isNull);
        expect(names.pair(saved), names.pair(both));
        await undo();
        expect((await live(48)).label, both.label);
      });
      test('일반·임시 참조 분모와 연결 목록, 변경·취소 후 집계', () async {
        final summary = (await approvals.summary())!;
        expect(summary.current.length, 14320);
        final general = summary.current.where(RelationScope.general.includes);
        final refs = summary.current.where(RelationScope.reference.includes);
        expect(general.length, 8665);
        expect(refs.length, 5655);
        expect(general.where((e) => e.approved).length, 1459);
        expect(refs.where((e) => e.approved).length, 1);
        expect(summary.deleted.length, 19);
        expect(summary.ordinary.length, 72);
        expect(summary.candidates, isEmpty);
        expect(
          (await approvals.connected(soul))!.map((r) => r.value.id),
          summary.current
              .where((e) => [e.value.a, e.value.b].contains(soul))
              .map((e) => e.value.id),
        );
        final row = await live();
        await change(row, '시험');
        expect(
          (await approvals.summary())!.current
              .singleWhere((r) => r.value.id == 5483)
              .label,
          '재검토 필요',
        );
        await undo();
        expect(
          (await approvals.summary())!.current.where((e) => e.approved).length,
          1460,
        );
      });
      test('삭제 승인과 일반 삭제, 비생성 및 후보 보류를 중복 집계하지 않는다', () async {
        Future<void> counts(
          int liveCount,
          int deleted,
          int ordinary, [
          String? candidateLabel,
        ]) async {
          final data = (await approvals.summary())!;
          expect(
            [data.current.length, data.deleted.length, data.ordinary.length],
            [liveCount, deleted, ordinary],
          );
          expect(data.candidates.map((e) => e.label), [?candidateLabel]);
        }

        await words.deleteRelation(
          5483,
          expected: await live(),
          deletionReason: '시험',
        );
        await counts(14319, 20, 72);
        await undo();
        await counts(14320, 19, 72);
        await words.deleteRelation(5483);
        await counts(14319, 19, 73);
        await undo();
        await act(await candidate(), RelationAction.reject, '시험');
        await counts(14320, 19, 72, '비생성 결정');
        await undo();
        await act(await candidate(), RelationAction.hold, '시험');
        await counts(14320, 19, 72, '판단 보류');
        await act(await candidate(), RelationAction.resume);
        await counts(14320, 19, 72);
      });
      test('이전 관계와 삭제 스냅샷을 모두 대조한다', () async {
        final ids = await db.query(
          'RESEARCH_SUBJECT',
          where: "subject_type='relation'",
        );
        expect(ids.length, 1479);
        int count = 0, deleted = 0, total = 0;
        await db.transaction((txn) async {
          for (final row in ids) {
            final id = row['relation_id'] as int;
            final r = await txn.query(
              'WORD_RELATION',
              where: 'id=?',
              whereArgs: [id],
            );
            if (r.isEmpty) {
              final snap = (await txn.query(
                'RESEARCH_RELATION_SNAPSHOT',
                where: 'relation_id=? AND relation_exists=0',
                whereArgs: [id],
              )).single;
              final state = await RelationApprovalStore.read(
                txn,
                RelationApprovalStore.fromRow(snap, snapshot: true),
                missing: true,
              );
              expect(state.label, '삭제 승인');
              deleted++;
              total += state.history.length;
            } else {
              final state = await RelationApprovalStore.current(txn, id);
              expect(state.label, '승인 완료', reason: '$id');
              count++;
              total += state.history.length;
            }
          }
        });
        expect([count, deleted, total], [1460, 19, 1482]);
      });
      test('직접 판단, 보류, 재개, 재실행, 오래된 요청 거부', () async {
        final old = await live(14525);
        expect(old.value.status, 'hypothesized');
        await act(old, RelationAction.revoke);
        await expectLater(
          act(old, RelationAction.hold, '시험'),
          throwsStateError,
        );
        await expectLater(
          act(await live(14525), RelationAction.hold, ' '),
          throwsStateError,
        );
        await act(await live(14525), RelationAction.hold, '보류');
        await reopen();
        expect((await live(14525)).active!.reopen, '추가 근거');
        await act(await live(14525), RelationAction.resume);
        expect((await live(14525)).label, '미승인');
        await act(await live(14525), RelationAction.approve);
        expect((await live(14525)).value.status, 'hypothesized');
        await undo();
        expect((await live(14525)).label, '미승인');
      });
      test('일반 수정, 원상 복구, 저장 후 승인과 묶음 취소', () async {
        final old = await live();
        await change(old, '변경');
        expect((await live()).label, '재검토 필요');
        await change(await live(), old.value.note);
        expect((await live()).label, '승인 완료');
        await change(await live(), '수정 승인', approve: true);
        expect((await live()).label, '승인 완료');
        await undo();
        expect((await live()).value.same(old.value), isTrue);
        expect((await live()).active!.id, old.active!.id);
      });
      test('삭제 사유와 승인 이력 보존, 복구, 일반 삭제 구분', () async {
        final old = await live();
        await expectLater(
          words.deleteRelation(5483, expected: old, deletionReason: ' '),
          throwsStateError,
        );
        await words.deleteRelation(5483, expected: old, deletionReason: '시험');
        Future<String> label() async => (await approvals.relations(
          soul,
        ))!.singleWhere((s) => s.value.id == 5483).label;
        expect(await label(), '삭제 승인');
        await undo();
        expect(await label(), '승인 완료');
        await words.deleteRelation(5483);
        expect(await label(), '관계 없음 · 과거 이력');
        await undo();
        expect((await live()).value.same(old.value), isTrue);
      });
      test('선 없는 비생성·보류, 역순, 중복·충돌, 재개 후 생성 승인과 취소', () async {
        final first = await candidate();
        await expectLater(act(first, RelationAction.reject), throwsStateError);
        await act(first, RelationAction.reject, '비생성');
        expect((await candidate()).label, '비생성 결정');
        await expectLater(create(await candidate()), throwsStateError);
        await undo();
        await act(await candidate(), RelationAction.hold, '보류');
        await expectLater(create(first), throwsStateError);
        await act(await candidate(), RelationAction.resume);
        final state = await candidate();
        final id = await create(state);
        final saved = await live(id);
        expect(
          saved.value.direction,
          life.compareTo(soul) < 0 ? 'w1_to_w2' : 'w2_to_w1',
        );
        expect(saved.label, '승인 완료');
        expect(saved.value.status, 'hypothesized');
        await expectLater(create(state), throwsException);
        await expectLater(
          act(state, RelationAction.reject, '중복'),
          throwsStateError,
        );
        await undo();
        expect(
          await db.query('WORD_RELATION', where: 'id=?', whereArgs: [id]),
          isEmpty,
        );
        await undo();
        expect((await candidate()).label, '판단 보류');
      });
      test('판단이 실패하면 수정과 변경 이력도 원복한다', () async {
        final old = await live();
        final last = (await db.rawQuery(
          'SELECT max(id) FROM CHANGE_HISTORY',
        )).single;
        await expectLater(
          change(old, old.value.note, approve: true),
          throwsStateError,
        );
        expect((await live()).matches(old), isTrue);
        expect(
          (await db.rawQuery('SELECT max(id) FROM CHANGE_HISTORY')).single,
          last,
        );
      });
      testWidgets('상태와 사유 입력 확인', (tester) async {
        final state = await tester.runAsync(() => live());
        final names = await tester.runAsync(
          () => RelationPresentation.korean(words),
        );
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: RelationApprovalSection(
                state: state!,
                names: names!,
                onChanged: () {},
              ),
            ),
          ),
        );
        expect(find.text('연구 승인 · 승인 완료'), findsOneWidget);
        await tester.tap(find.text('판단 보류'));
        await tester.pumpAndSettle();
        expect(
          tester.widget<FilledButton>(find.byType(FilledButton)).onPressed,
          isNull,
        );
        await tester.enterText(find.byType(TextField).first, '시험');
        await tester.pump();
        expect(
          tester.widget<FilledButton>(find.byType(FilledButton)).onPressed,
          isNotNull,
        );
      });
    },
    skip: const bool.fromEnvironment('RESHET_APPROVAL_TRIAL')
        ? false
        : '2-3 이전 사본에서만 실행',
  );
}
