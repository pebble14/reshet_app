import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:reshet_app/data/models/translation.dart';
import 'package:reshet_app/data/repositories/occurrence_repository.dart';
import 'package:reshet_app/data/repositories/scripture_repository.dart';
import 'package:reshet_app/database/approved_content_sha256.dart';
import 'package:reshet_app/database/database_backup_service.dart';
import 'package:reshet_app/database/database_restore_service.dart';
import 'package:reshet_app/database/database_service.dart';
import 'package:reshet_app/database/translation_schema.dart';

import 'translation_backup_test.dart' show repo, writer;
import 'translation_storage_test.dart' show Picker;

// 8-5 시험 완료 사본만 입력으로 사용한다. DB 교체는 새 임시 폴더에 한정한다.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const source = String.fromEnvironment('PORTABLE_TRIAL');
  test(
    'A 복원 취소·B 보존·A와 B 왕복·독립 폴더 복원 후 작업 재개',
    () async {
      expect(Directory(source).isAbsolute, isTrue);
      expect(File('$source/reshet.portable').existsSync(), isTrue);
      final input = File('$source/user_data/reshet_work.db');
      for (final suffix in ['-wal', '-shm', '-journal']) {
        expect(File('${input.path}$suffix').existsSync(), isFalse);
      }
      final original = await ApprovedContentSha256.file(input);
      await DatabaseService.initialize();
      final root = await Directory.systemTemp.createTemp('reshet86-');
      addTearDown(() async {
        await DatabaseService.closeDatabase();
        DatabaseService.setDataRootOverrideForTest(null);
        await root.delete(recursive: true);
      });
      Future<void> open(String name, File initial) async {
        await DatabaseService.closeDatabase();
        final data = await Directory(
          '${root.path}/$name/user_data',
        ).create(recursive: true);
        final work = await initial.copy('${data.path}/reshet_work.db');
        DatabaseService.setDataRootOverrideForTest(data.path);
        final db = await DatabaseService.openDatabaseFile();
        expect(await FileSystemEntity.identical(db.path, work.path), isTrue);
      }

      Future<Map<String, String>> snapshot() async {
        final db = await DatabaseService.openDatabaseFile();
        expect(
          (await db.rawQuery('PRAGMA integrity_check')).single.values.single,
          'ok',
        );
        expect(await db.rawQuery('PRAGMA foreign_key_check'), isEmpty);
        final result = <String, String>{};
        for (final table in [
          'WORD_TABLE',
          'WORD_RELATION',
          'word_expression_set',
          'word_meaning_set',
          'CHANGE_HISTORY',
          'RESEARCH_SOURCE',
          'RESEARCH_SUBJECT',
          'RESEARCH_DECISION',
          'RESEARCH_MEANING_SNAPSHOT',
          'RESEARCH_RELATION_SNAPSHOT',
          ...TranslationSchema.definitions.keys,
        ]) {
          final rows = (await db.query(table)).map(jsonEncode).toList()..sort();
          result[table] = ApprovedContentSha256.bytes(
            utf8.encode(jsonEncode(rows)),
          );
        }
        return result;
      }

      Future<RestoreResult> restore(File from, File? keep) =>
          DatabaseRestoreService(
            sourcePicker: Picker(from.path),
            userBackupWriter: writer(keep?.path),
          ).restore(confirmation: () async => true);
      await open('작업', input);
      final id = (await repo.units()).single;
      final start = (await repo.load(id))!;
      expect(
        (start.head, start.confirmed, start.text.evidence.length),
        (13, 10, 3),
      );
      final a = File('${root.path}/A.db');
      final b = File('${root.path}/B.db');
      final before = await snapshot();
      expect(
        await DatabaseBackupService(
          destinationWriter: writer(a.path),
        ).createBackup(),
        isA<BackupSucceeded>(),
      );
      final hashA = await ApprovedContentSha256.file(a);
      final text = start.text;
      final changed = TranslationText(
        body: '${text.body}\n8-6 보존 확인',
        ranges: text.ranges,
        evidence: text.evidence,
        reason: text.reason,
        question: text.question,
      );
      await repo.save(id, start.generation, changed, TranslationStatus.draft);
      final after = await snapshot();
      for (final key in before.keys.where(
        (k) => !TranslationSchema.definitions.containsKey(k),
      )) {
        expect(after[key], before[key], reason: key);
      }
      expect(after, isNot(before));
      expect(await restore(a, null), isA<RestoreCancelled>());
      expect(await snapshot(), after);
      expect(await restore(a, b), isA<RestoreSucceeded>());
      final hashB = await ApprovedContentSha256.file(b);
      expect(await snapshot(), before);
      expect(
        await restore(b, File('${root.path}/A-보존.db')),
        isA<RestoreSucceeded>(),
      );
      expect(await snapshot(), after);
      await open('이전 환경', File('data/reshet_seed.db'));
      expect(await repo.units(), isEmpty);
      expect(await restore(b, null), isA<RestoreSucceeded>());
      expect(await snapshot(), after);
      final current = (await repo.load(id))!;
      expect(current.text.body, changed.body);
      expect(current.confirmed, start.confirmed);
      await repo.save(
        id,
        current.generation,
        changed,
        TranslationStatus.review,
      );
      await DatabaseService.closeDatabase();
      final resumed = (await repo.load(id))!;
      expect(
        (resumed.status, resumed.head, resumed.text.body),
        (TranslationStatus.review, current.head + 1, changed.body),
      );
      expect(await ApprovedContentSha256.file(a), hashA);
      expect(await ApprovedContentSha256.file(b), hashB);
      expect(await ApprovedContentSha256.file(input), original);
      final folder = Directory('$source/scripture');
      final books = ScriptureRepository(folder);
      await books.open();
      expect((await books.load('RP', 'MAT')).rows, isNotEmpty);
      final index = OccurrenceRepository(folder);
      await index.open();
      addTearDown(index.close);
      final page = await index.page('G5590', (
        profile: 'TAGNT',
        book: null,
        form: null,
      ));
      expect((page.hits, page.verses), (103, 93));
      await index.contextFor('G5590', page.rows.first);
    },
    timeout: const Timeout(Duration(minutes: 3)),
  );
}
