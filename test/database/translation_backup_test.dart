import 'dart:io';
import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:file_selector/file_selector.dart';
import 'package:reshet_app/data/models/translation.dart';
import 'package:reshet_app/data/repositories/translation_repository.dart';
import 'package:reshet_app/database/database_service.dart';
import 'package:reshet_app/database/database_backup_service.dart';
import 'package:reshet_app/database/database_restore_service.dart';
import 'package:reshet_app/database/approved_content_sha256.dart';
import 'package:reshet_app/database/translation_schema.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'translation_storage_test.dart' show Picker, sample;

const repo = TranslationRepository();
const source = String.fromEnvironment(
  'READER_APPROVAL_COPY',
  defaultValue: 'data/reshet_seed.db',
);
Future<Map<String, String>> fingerprint(Database db) async {
  final result = <String, String>{};
  for (final table in [
    ...TranslationSchema.definitions.keys,
    if (source != 'data/reshet_seed.db') ...[
      'RESEARCH_SOURCE',
      'RESEARCH_SUBJECT',
      'RESEARCH_DECISION',
      'RESEARCH_MEANING_SNAPSHOT',
      'RESEARCH_RELATION_SNAPSHOT',
    ],
  ]) {
    final rows = (await db.query(table)).map(jsonEncode).toList()..sort();
    result[table] = ApprovedContentSha256.bytes(utf8.encode(jsonEncode(rows)));
  }
  return result;
}

FileSelectorBackupDestinationWriter writer(String? path) =>
    FileSelectorBackupDestinationWriter(
      saveLocationGetter:
          ({required acceptedTypeGroups, required suggestedName}) async =>
              path == null ? null : FileSaveLocation(path),
    );
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory root, data;
  late Database db;
  late String id;
  setUpAll(DatabaseService.initialize);
  Future<void> prepare(String sub, String original) async {
    await DatabaseService.closeDatabase();
    data = await Directory('${root.path}/$sub').create();
    final work = await File(original).copy('${data.path}/reshet_work.db');
    DatabaseService.setDataRootOverrideForTest(data.path);
    db = await DatabaseService.openDatabaseFile();
    expect(await FileSystemEntity.identical(db.path, work.path), true);
  }

  setUp(() async {
    root = await Directory.systemTemp.createTemp('reshet76-');
    await prepare('a', source);
    id = repo.newUnit();
    await repo.save(id, 0, sample('검토 문장'), TranslationStatus.review);
    await repo.save(id, 1, sample('확정 문장'), TranslationStatus.confirmed);
    await repo.autosave(id, 2, sample('수정 초안'), cursor: 3, anchor: 1);
  });
  tearDown(() async {
    await DatabaseService.closeDatabase();
    DatabaseService.setDataRootOverrideForTest(null);
    await root.delete(recursive: true);
  });
  Future<BackupResult> backup(String? path) =>
      DatabaseBackupService(destinationWriter: writer(path)).createBackup();
  Future<RestoreResult> restore(File file, String? keep) =>
      DatabaseRestoreService(
        sourcePicker: Picker(file.path),
        userBackupWriter: writer(keep),
      ).restore(confirmation: () async => true);
  test('일반 백업 → 새 폴더 복원 → 이력·승인 자료 대조와 편집 재개', () async {
    final file = File('${root.path}/전체 백업.db');
    final before = await fingerprint(db);
    expect(await backup(file.path), isA<BackupSucceeded>());
    final hash = await ApprovedContentSha256.file(file);
    await prepare('b', 'data/reshet_seed.db');
    expect(await repo.units(), isEmpty);
    expect(await restore(file, null), isA<RestoreSucceeded>());
    db = await DatabaseService.openDatabaseFile();
    expect(await fingerprint(db), before);
    expect(await db.rawQuery('pragma foreign_key_check'), isEmpty);
    expect(
      (await db.rawQuery('pragma integrity_check')).single.values.single,
      'ok',
    );
    final state = (await repo.load(id))!;
    expect(
      (state.confirmed, state.text.body, state.cursor, state.anchor),
      (2, '수정 초안', 3, 1),
    );
    final unit = (await repo.exportUnits()).single;
    expect(unit.confirmed!.text.body, '확정 문장');
    expect(unit.current.text.question, '질문');
    expect(unit.current.text.evidence.single.reason, '선택 이유');
    expect((await repo.history(id)).last.status, TranslationStatus.review);
    final next = await repo.save(
      id,
      state.generation,
      sample('재개'),
      TranslationStatus.review,
    );
    expect((next.head, next.confirmed), (3, 2));
    expect(await ApprovedContentSha256.file(file), hash);
  });
  test('일반 백업에서 작업·seed·데이터 폴더·기존 파일 거부 및 취소', () async {
    final seed = await File(
      'data/reshet_seed.db',
    ).copy('${data.path}/reshet_seed.db');
    final out = await File('${root.path}/기존.db').writeAsString('existing');
    final before = await fingerprint(db);
    for (final target in [File(db.path), seed, out]) {
      final hash = await ApprovedContentSha256.file(target);
      expect(await backup(target.path), isA<BackupFailed>());
      expect(await ApprovedContentSha256.file(target), hash);
    }
    expect(await backup('${data.path}/new.db'), isA<BackupFailed>());
    expect(await backup(null), isA<BackupCancelled>());
    expect(await fingerprint(db), before);
  });
  test('손상된 번역 근거와 보존본 취소·저장 실패 시 작업본 유지', () async {
    final file = File('${root.path}/손상.db');
    expect(await backup(file.path), isA<BackupSucceeded>());
    final broken = await databaseFactoryFfi.openDatabase(file.path);
    await broken.delete('TRANSLATION_EVIDENCE');
    await broken.close();
    final before = await fingerprint(db);
    expect(await restore(file, null), isA<RestoreRejected>());
    final old = await File(source).copy('${root.path}/old.db');
    expect(await restore(old, null), isA<RestoreCancelled>());
    expect(await restore(old, db.path), isA<RestoreFailed>());
    expect(await fingerprint(await DatabaseService.openDatabaseFile()), before);
  });
}
