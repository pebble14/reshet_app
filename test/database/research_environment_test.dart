import 'dart:convert';
import 'dart:io';
import 'package:reshet_app/database/database_backup_service.dart';
import 'package:reshet_app/database/database_restore_service.dart';
import 'translation_backup_test.dart' show writer;
import 'translation_storage_test.dart' show Picker;

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:reshet_app/data/repositories/research_approval_repository.dart';
import 'package:reshet_app/data/repositories/word_repository.dart';
import 'package:reshet_app/database/approval_summary_store.dart';
import 'package:reshet_app/database/database_service.dart';
import 'package:reshet_app/database/research_path_guard.dart';
import 'package:reshet_app/domain/word/meaning_approval.dart';
import 'package:reshet_app/domain/word/relation_approval.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('개인 폴더, 파일 별칭과 신규 하위 경로는 개발 경로로 거부', () async {
    final dir = Directory.systemTemp.createTempSync('reshet_path_');
    addTearDown(() => dir.deleteSync(recursive: true));
    final root = p.join(dir.path, 'private');
    final db = File(p.join(root, 'Portable', 'user_data', 'reshet_work.db'))
      ..createSync(recursive: true);
    void check(String name) => ResearchPathGuard.check(name, root: root);
    expect(() => check(db.path), throwsStateError);
    expect(() => check(p.join(root, 'Backups', 'new.db')), throwsStateError);
    check(p.join(dir.path, 'private2', 'data', 'reshet_work.db'));
    if (Platform.isWindows) {
      final alias = p.join(dir.path, 'alias.db');
      final result = await Process.run('fsutil', [
        'hardlink',
        'create',
        alias,
        db.path,
      ]);
      expect(result.exitCode, 0);
      expect(() => check(alias), throwsStateError);
    }
  });

  test(
    '전환 후보의 첫 개방과 별도 포터블 경로 복구',
    () async {
      await DatabaseService.initialize();
      final dir = Directory.systemTemp.createTempSync('m8_recovery_');
      addTearDown(() async {
        await DatabaseService.closeDatabase();
        DatabaseService.setDataRootOverrideForTest(null);
        await dir.delete(recursive: true);
      });
      Future<void> prepare(String name, String input) async {
        await DatabaseService.closeDatabase();
        final path = p.join(dir.path, name, 'Portable', 'user_data');
        Directory(path).createSync(recursive: true);
        await File(input).copy(p.join(path, 'reshet_work.db'));
        DatabaseService.setDataRootOverrideForTest(path);
        final db = await DatabaseService.openDatabaseFile();
        expect(p.dirname(db.path), path);
      }

      Future<Map<String, String>> snapshot() async {
        final db = await DatabaseService.openDatabaseFile();
        expect(
          (await db.rawQuery('pragma integrity_check')).single.values.single,
          'ok',
        );
        expect(await db.rawQuery('pragma foreign_key_check'), isEmpty);
        final tables = await db.rawQuery(
          "select name from sqlite_master where type='table'",
        );
        return {
          for (final row in tables)
            row['name'] as String: jsonEncode(
              (await db.query(row['name'] as String)).map(jsonEncode).toList()
                ..sort(),
            ),
        };
      }

      await prepare('first', 'data/reshet_work.db');
      final before = await snapshot();
      final backup = p.join(dir.path, 'candidate.db');
      expect(
        await DatabaseBackupService(
          destinationWriter: writer(backup),
        ).createBackup(),
        isA<BackupSucceeded>(),
      );
      await prepare('second', 'data/reshet_seed.db');
      final result = await DatabaseRestoreService(
        sourcePicker: Picker(backup),
        userBackupWriter: writer(p.join(dir.path, 'before.db')),
      ).restore(confirmation: () async => true);
      expect(result, isA<RestoreSucceeded>());
      await DatabaseService.closeDatabase();
      final after = await snapshot();
      expect(after.keys.toSet(), before.keys.toSet());
      for (final key in before.keys) {
        expect(before[key] == after[key], true, reason: key);
      }
    },
    timeout: const Timeout(Duration(minutes: 2)),
    skip: !const bool.fromEnvironment('RESHET_APPROVAL_TRIAL'),
  );

  test(
    '독립 사본에서 Dart와 Python의 전체 단어·관계 판단 대조',
    () async {
      await DatabaseService.initialize();
      final dir = await Directory.systemTemp.createTemp('reshet_compare_');
      final file = await File(
        'data/reshet_work.db',
      ).copy(p.join(dir.path, 'reshet_work.db'));
      DatabaseService.setDataRootOverrideForTest(dir.path);
      addTearDown(() async {
        await DatabaseService.closeDatabase();
        DatabaseService.setDataRootOverrideForTest(null);
        await dir.delete(recursive: true);
      });
      var db = await DatabaseService.openDatabaseFile();
      const repo = ResearchApprovalRepository();
      final words = WordRepository();
      final id = (await words.searchStrongExactMap('H2416')).single.wordId;
      final other = (await words.searchStrongExactMap('H5315')).single.wordId;
      const labels = {
        '승인 완료': 'approved',
        '미승인': 'pending',
        '판단 보류': 'hold',
        '재검토 필요': 'review',
        '비생성 결정': 'rejected',
        '삭제 승인': 'deleted',
      };
      Future<void> compare() async {
        final all = await ApprovalSummaryStore.words(db);
        final edges = await ApprovalSummaryStore.relations(db);
        final expected = {
          'words': {
            for (final w in all)
              w.id!: w.status == MeaningStatus.held ? 'hold' : w.status.name,
          },
          'edges': {for (final r in edges) r.value.key: labels[r.label]!},
        };
        await DatabaseService.closeDatabase();
        final path = p.join(dir.path, 'expected.json');
        await File(path).writeAsString(jsonEncode(expected));
        final result = await Process.run(
          'python',
          [
            '-B',
            '-X',
            'utf8',
            '-c',
            r'''
from pathlib import Path
import json,sys
from research_approval_state import load
state=load(Path(sys.argv[1]))
expected=json.loads(Path(sys.argv[2]).read_bytes())
for typ,actual in [('words',state.words), ('edges',{k:v for k,v in state.relations.items() if v not in ('absent','candidate')})]:
    diff=[k for k in set(actual)|set(expected[typ]) if actual.get(k)!=expected[typ].get(k)]
    if diff: raise ValueError((typ,len(diff),diff[:2]))
''',
            file.path,
            path,
          ],
          workingDirectory: 'tool/data_provenance',
          stderrEncoding: utf8,
        );
        expect(result.exitCode, 0, reason: result.stderr.toString());
        db = await DatabaseService.openDatabaseFile();
      }

      Future<void> decide(MeaningAction action) async => repo.decide(
        MeaningRequest((await repo.read(id))!, action, reason: '격리 시험'),
      );
      await compare();
      await decide(MeaningAction.revoke);
      await compare();
      await decide(MeaningAction.hold);
      final missing = RelationValue(
        a: id,
        b: other,
        direction: 'w1_to_w2',
        type: 'literal_translation',
        category: 'translation',
        status: 'hypothesized',
      ).normalized;
      await repo.decideRelation(
        RelationRequest(
          (await repo.candidate(missing))!,
          RelationAction.reject,
          reason: '격리 시험',
        ),
      );
      await compare();
      await decide(MeaningAction.resume);
      await compare();
      await decide(MeaningAction.approve);
      await words.deleteRelation(
        5483,
        expected: (await repo.relation(5483))!,
        deletionReason: '격리 시험',
      );
      await compare();
      expect((await words.undoLastChange()).didUndo, true);
      expect((await words.undoLastChange()).didUndo, true);
      await compare();
      await db.rawUpdate(
        "UPDATE word_meaning_set SET meaning=meaning||' ' WHERE word_id=?",
        [other],
      );
      await compare();
    },
    timeout: const Timeout(Duration(minutes: 3)),
    skip: !const bool.fromEnvironment('RESHET_APPROVAL_TRIAL'),
  );
}
