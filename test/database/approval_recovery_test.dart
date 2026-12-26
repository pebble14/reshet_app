import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:reshet_app/data/repositories/research_approval_repository.dart';
import 'package:reshet_app/data/repositories/word_repository.dart';
import 'package:reshet_app/database/approved_content_batch_service.dart';
import 'package:reshet_app/database/approved_content_sha256.dart';
import 'package:reshet_app/database/database_restore_service.dart';
import 'package:reshet_app/database/database_service.dart';
import 'package:reshet_app/database/word_id_migration.dart';
import 'package:reshet_app/domain/word/meaning_approval.dart';
import 'package:reshet_app/domain/word/relation_approval.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

class _Picker implements RestoreSourcePicker {
  final String path;
  const _Picker(this.path);
  @override
  Future<RestoreCandidate?> pick() async => RestoreCandidate(path: path);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const approvals = ResearchApprovalRepository();
  final words = WordRepository();
  late Directory temp;
  late Database db;
  late String life, soul;
  late File target;
  Future<void> reopen() async {
    await DatabaseService.closeDatabase();
    db = await DatabaseService.openDatabaseFile();
    expect(db.path, target.path);
  }

  Future<void> decide(MeaningAction action) async => approvals.decide(
    MeaningRequest((await approvals.read(soul))!, action, reason: '시험'),
  );
  group(
    '2-7 승인 복구와 배치 충돌',
    () {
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
        temp = await Directory.systemTemp.createTemp('reshet-recovery-');
        DatabaseService.setDataRootOverrideForTest(temp.path);
        target = await File(
          'data/reshet_work.db',
        ).copy(p.join(temp.path, 'reshet_work.db'));
        await reopen();
        life = (await words.searchStrongExactMap('H2416')).single.wordId;
        soul = (await words.searchStrongExactMap('H5315')).single.wordId;
      });
      tearDown(() async {
        await DatabaseService.closeDatabase();
        DatabaseService.setDataRootOverrideForTest(null);
        await temp.delete(recursive: true);
      });

      test('직접 승인과 취소 이력이 있는 정상 사본을 복원한다', () async {
        await decide(MeaningAction.approve);
        expect((await words.undoLastChange()).didUndo, isTrue);
        final event = (await approvals.read(soul))!.history.last.id;
        await DatabaseService.closeDatabase();
        final file = await target.copy(p.join(temp.path, 'valid.db'));
        await reopen();
        await decide(MeaningAction.hold);
        final result = await DatabaseRestoreService(
          sourcePicker: _Picker(file.path),
        ).restore(confirmation: () async => true);
        expect(result, isA<RestoreSucceeded>());
        await reopen();
        final restored = (await approvals.read(soul))!;
        expect(restored.history.last.id, event);
        expect(restored.status, MeaningStatus.pending);
      });

      for (final damage in [
        '승인 테이블 누락',
        '의미 한 행 누락',
        '관계 스냅샷 변조',
        '관계 기록 누락',
      ]) {
        test('$damage 시 복원 전에 거부하고 기존 보류를 유지한다', () async {
          final event = (await approvals.read(life))!.active!.id;
          final file = await File(
            'data/reshet_work.db',
          ).copy(p.join(temp.path, 'broken.db'));
          final broken = await databaseFactoryFfi.openDatabase(file.path);
          try {
            switch (damage) {
              case '승인 테이블 누락':
                await broken.execute('DROP TABLE RESEARCH_MEANING_SNAPSHOT');
              case '의미 한 행 누락':
                expect(
                  await broken.rawDelete(
                    'DELETE FROM RESEARCH_MEANING_SNAPSHOT WHERE decision_id=? AND seq=2',
                    [event],
                  ),
                  1,
                );
              case '관계 스냅샷 변조':
                expect(
                  await broken.rawUpdate(
                    "UPDATE RESEARCH_RELATION_SNAPSHOT SET note='변조' WHERE relation_id=5483",
                  ),
                  greaterThan(0),
                );
              case '관계 기록 누락':
                expect(
                  await broken.rawDelete(
                    'DELETE FROM RESEARCH_RELATION_SNAPSHOT WHERE relation_id=5483',
                  ),
                  greaterThan(0),
                );
            }
          } finally {
            await broken.close();
          }
          await decide(MeaningAction.hold);
          final previous = (await approvals.read(soul))!.active!.id;
          final result = await DatabaseRestoreService(
            sourcePicker: _Picker(file.path),
          ).restore(confirmation: () async => true);
          expect(
            result,
            isA<RestoreRejected>().having(
              (r) => r.reason,
              '거부 사유',
              RestoreRejectionReason.integrityInvalid,
            ),
          );
          await reopen();
          expect((await approvals.read(soul))!.active!.id, previous);
          expect((await approvals.read(life))!.active!.id, event);
        });
      }

      for (final mode in ['직접 승인', '판단 보류', '비생성', '삭제 승인', '보류 중 승인 명세']) {
        test(
          'v6 $mode 충돌은 최신 해시에서도 거부한다',
          () async {
            final before = await db.rawQuery(
              'SELECT seq,meaning FROM word_meaning_set WHERE word_id=? ORDER BY seq',
              [soul],
            );
            final original = (await db.rawQuery(
              'SELECT word_id_1,word_id_2,category_code,relation_type,status_code,direction_code,description,relation_group_id,note,source FROM WORD_RELATION WHERE id=5483',
            )).single;
            final version = await db.getVersion();
            final candidate = RelationValue(
              a: life,
              b: soul,
              direction: 'w1_to_w2',
              type: 'literal_translation',
              category: 'translation',
              status: 'hypothesized',
            ).normalized;
            switch (mode) {
              case '삭제 승인':
                await words.deleteRelation(
                  5483,
                  expected: (await approvals.relation(5483))!,
                  deletionReason: '시험',
                );
              case '비생성':
                await approvals.decideRelation(
                  RelationRequest(
                    (await approvals.candidate(candidate))!,
                    RelationAction.reject,
                    reason: '시험',
                  ),
                );
              case '직접 승인':
                await decide(MeaningAction.approve);
              default:
                await decide(MeaningAction.hold);
            }
            await DatabaseService.closeDatabase();
            final hash = await ApprovedContentSha256.file(target);
            final file = File(p.join(temp.path, 'check.json'));
            final obj = {
              'format_version': 6,
              'batch_id': 'RESHET-TEST-APPROVED-CONTENT-SLICE',
              'provenance': {
                'document_id': 'test',
                'document_sha256': '1' * 64,
              },
              'target': {
                'expected_work_sha256': hash,
                'expected_user_version': version,
              },
              'meaning_replacements': [
                if (mode == '직접 승인' || mode == '판단 보류')
                  {
                    'word_id': soul,
                    'before': before,
                    'after': [
                      {'seq': 1, 'meaning': '시험'},
                    ],
                  },
              ],
              'meaning_approvals': [
                if (mode == '보류 중 승인 명세') {'word_id': soul, 'meanings': before},
              ],
              'word_note_replacements': [],
              'supersedes': [],
              'relation_deletions': [],
              'relation_replacements': [],
              'relation_creates': [
                if (mode == '삭제 승인') original,
                if (mode == '비생성') {...candidate.fields, 'source': 'trial'},
              ],
            };
            await file.writeAsString(jsonEncode(obj));
            await expectLater(
              ApprovedContentBatchRunner(
                projectRoot: Directory.current,
              ).dryRun(manifestFile: file, databaseFile: target),
              throwsA(
                isA<ApprovedContentValidationException>().having(
                  (e) => e.message,
                  '충돌 대상',
                  allOf(contains('승인 충돌'), contains('H5315')),
                ),
              ),
            );
            expect(await ApprovedContentSha256.file(target), hash);
            if (mode == '보류 중 승인 명세') return;
            final request = ApprovedContentBatchManifest.parse(
              await file.readAsBytes(),
            ).writeRequest;
            await reopen();
            await expectLater(
              words.applyApprovedContentBatch(request, database: db),
              throwsA(
                isA<StateError>().having(
                  (e) => e.message,
                  '쓰기 차단',
                  contains('승인 충돌'),
                ),
              ),
            );
            await DatabaseService.closeDatabase();
            expect(await ApprovedContentSha256.file(target), hash);
            if (mode == '직접 승인' || mode == '판단 보류' || mode == '비생성') {
              await reopen();
              if (mode == '직접 승인') {
                expect((await words.undoLastChange()).didUndo, isTrue);
              } else if (mode == '판단 보류') {
                await decide(MeaningAction.resume);
              } else {
                await approvals.decideRelation(
                  RelationRequest(
                    (await approvals.candidate(candidate))!,
                    RelationAction.resume,
                  ),
                );
              }
              await words.validateApprovedContentBatchPreconditions(
                request: request,
                database: db,
              );
            }
          },
          timeout: const Timeout(Duration(minutes: 2)),
        );
      }
    },
    skip: const bool.fromEnvironment('RESHET_APPROVAL_TRIAL')
        ? false
        : '2-3 격리 사본에서만 실행',
  );
}
