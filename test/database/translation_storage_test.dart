import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'package:flutter_test/flutter_test.dart';
import 'package:reshet_app/data/models/translation.dart';
import 'package:reshet_app/data/repositories/translation_repository.dart';
import 'package:reshet_app/database/database_service.dart';
import 'package:reshet_app/database/database_restore_service.dart';
import 'package:reshet_app/database/database_backup_service.dart';
import 'package:reshet_app/database/database_snapshot_service.dart';
import 'package:reshet_app/database/translation_schema.dart';
import 'package:reshet_app/database/translation_store.dart';
import 'package:reshet_app/database/seed_release_service.dart';
import 'package:reshet_app/database/approved_content_sha256.dart';
import 'package:reshet_app/ui/translation_controller.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

class Picker implements RestoreSourcePicker {
  final String path;
  Picker(this.path);
  @override
  Future<RestoreCandidate?> pick() async => RestoreCandidate(path: path);
}

class Writer implements BackupDestinationWriter {
  final File out;
  Writer(this.out);
  bool cancel = false, broken = false;
  @override
  Future<String?> save({
    required String fileName,
    required Uint8List bytes,
    required String sourceFilePath,
  }) async {
    if (cancel) return null;
    await out.writeAsBytes(broken ? [1] : bytes, flush: true);
    return out.path;
  }
}

TranslationText sample(String body) => TranslationText(
  body: body,
  reason: '시험',
  question: '질문',
  ranges: [
    for (final n in [1, 2, 4])
      (
        edition: 'SIM',
        version: 'v1',
        parsing: 'p',
        book: 'B',
        chapter: '$n',
        verse: '1',
        occurrence: 0,
        start: 0,
        end: 2,
        reading: '기록형',
        reference: 'SIM-$n',
        citation: false,
      ),
  ],
  evidence: [
    (
      kind: 'variant',
      range: 0,
      wordId: null,
      strong: null,
      source: 'SIM',
      version: 'v1',
      location: '절 단위',
      reading: '낭독형',
      form: '',
      reason: '선택 이유',
    ),
  ],
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const repo = TranslationRepository();
  late Directory root;
  late File work, old;
  late Database db;
  late String id;
  const approval = String.fromEnvironment('READER_APPROVAL_COPY');
  setUpAll(DatabaseService.initialize);
  setUp(() async {
    root = await Directory.systemTemp.createTemp('reshet-translation-');
    final data = await Directory('${root.path}/data').create();
    DatabaseService.setDataRootOverrideForTest(data.path);
    work = await File(
      approval.isEmpty ? 'data/reshet_seed.db' : approval,
    ).copy('${data.path}/reshet_work.db');
    old = await work.copy('${root.path}/before.db');
    db = await DatabaseService.openDatabaseFile();
    expect(await FileSystemEntity.identical(db.path, work.path), true);
    id = repo.newUnit();
  });
  tearDown(() async {
    await DatabaseService.closeDatabase();
    DatabaseService.setDataRootOverrideForTest(null);
    await root.delete(recursive: true);
  });
  Future<TranslationState> save() =>
      repo.save(id, 0, sample('시험 문단\n두 번째 줄'), TranslationStatus.confirmed);
  test('읽기 무변경, 개정·근거·질문·확정본과 초안 보존', () async {
    expect(await repo.load(id), isNull);
    expect(await TranslationSchema.exists(db), false);
    final first = await save();
    expect(first.confirmed, 1);
    expect(await repo.units('B'), [id]);
    await repo.autosave(id, 1, sample('수정 초안'), cursor: 3, anchor: 1);
    await DatabaseService.closeDatabase();
    final draft = (await repo.load(id))!;
    expect(draft.pending, true);
    expect((draft.cursor, draft.anchor, draft.confirmed), (3, 1, 1));
    expect(draft.text.evidence.single.reading, '낭독형');
    expect(draft.text.ranges.map((r) => r.chapter), ['1', '2', '4']);
    expect(draft.text.question, '질문');
    await expectLater(repo.restore(draft, 1), throwsStateError);
    final second = await repo.save(id, 2, draft.text, TranslationStatus.review);
    expect(second.confirmed, 1);
    final third = await repo.save(
      id,
      3,
      draft.text,
      TranslationStatus.confirmed,
    );
    expect(third.confirmed, 3);
    final restored = await repo.restore(third, 1);
    expect(
      (restored.text.body, restored.confirmed, restored.head),
      (first.text.body, 3, 4),
    );
    final log = await repo.history(id);
    expect(log.first.restoredFrom, 1);
    expect(log.map((r) => r.id).toSet().length, 4);
    await TranslationStore.validate(await DatabaseService.openDatabaseFile());
  });
  test('실패 원자성 및 오래된 저장 거부', () async {
    await save();
    await expectLater(save(), throwsStateError);
    await db.execute(
      "CREATE TRIGGER fail_evidence BEFORE INSERT ON TRANSLATION_EVIDENCE BEGIN SELECT RAISE(ABORT,'test'); END",
    );
    await expectLater(
      repo.save(id, 1, sample('실패'), TranslationStatus.review),
      throwsA(isA<DatabaseException>()),
    );
    expect((await repo.load(id))!.generation, 1);
    expect((await repo.history(id)).length, 1);
  });
  test('실제 SQLite 저장 한도에서 기존 초안 유지', () async {
    await repo.autosave(id, 0, sample('보존'), cursor: 0, anchor: 0);
    final count = (await db.rawQuery('PRAGMA page_count')).single.values.single;
    await db.rawQuery('PRAGMA max_page_count=$count');
    await expectLater(
      repo.autosave(id, 1, sample('X' * 8000000), cursor: 1, anchor: 0),
      throwsA(
        predicate(
          (e) =>
              e.toString().contains('full') ||
              e.toString().contains('SQLITE_FULL'),
        ),
      ),
    );
    await DatabaseService.closeDatabase();
    expect((await repo.load(id))!.text.body, '보존');
  });
  test('자동 저장·실패 시 입력 유지와 재시도', () async {
    final c = TranslationController(
      repo,
      delay: const Duration(milliseconds: 10),
    );
    addTearDown(c.dispose);
    c.edit(sample('가'), cursor: 1, anchor: 1);
    c.edit(sample('가나'), cursor: 2, anchor: 2);
    for (int i = 0; i < 100 && c.status != DraftSaveStatus.saved; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 20));
    }
    expect(c.status, DraftSaveStatus.saved);
    expect((await repo.load(c.unit))!.generation, 1);
    await db.execute(
      "CREATE TRIGGER fail_draft BEFORE INSERT ON TRANSLATION_DRAFT BEGIN SELECT RAISE(ABORT,'test'); END",
    );
    c.edit(sample('최신'), cursor: 1, anchor: 1);
    expect(await c.flush(), false);
    expect(c.text!.body, '최신');
    expect((await repo.load(c.unit))!.text.body, '가나');
    await db.execute('DROP TRIGGER fail_draft');
    expect(await c.flush(), true);
    expect(await c.flush(commit: TranslationStatus.confirmed), true);
    expect((await repo.load(c.unit))!.confirmed, 1);
  });
  test('6개 테이블 및 부분 구조 seed 준비 차단', () async {
    await save();
    await DatabaseService.closeDatabase();
    await File('data/reshet_seed.db').copy('${root.path}/data/reshet_seed.db');
    final service = SeedReleaseService(root.path);
    final before = await ApprovedContentSha256.file(work);
    await expectLater(
      service.prepare(),
      throwsA(predicate((e) => e.toString().contains('개인 번역'))),
    );
    expect(await ApprovedContentSha256.file(work), before);
    db = await DatabaseService.openDatabaseFile();
    await db.execute('DROP TABLE TRANSLATION_DRAFT');
    await expectLater(TranslationSchema.rejectPrivate(db), throwsStateError);
    await expectLater(TranslationStore.validate(db), throwsStateError);
  });
  test('교체 중 저장 차단과 이전 파일 이동 직후 재시작', () async {
    await save();
    await TranslationSchema.duringReplacement(() async {
      await expectLater(
        repo.autosave(id, 1, sample('늦은 저장'), cursor: 0, anchor: 0),
        throwsStateError,
      );
    });
    await DatabaseService.closeDatabase();
    await work.rename('${work.parent.path}/.reshet_restore_123.previous.db');
    expect((await repo.load(id))!.confirmed, 1);
  });
  test('개인 번역이 추가된 뒤 이전 후보 승격 차단', () async {
    await DatabaseService.closeDatabase();
    final seed = await File(
      'data/reshet_seed.db',
    ).copy('${root.path}/data/reshet_seed.db');
    await seed.copy(work.path);
    db = await DatabaseService.openDatabaseFile();
    await DatabaseService.closeDatabase();
    final service = SeedReleaseService(root.path);
    final report = await service.prepare();
    final before = await ApprovedContentSha256.file(seed);
    await save();
    await DatabaseService.closeDatabase();
    final hash = await ApprovedContentSha256.file(report);
    await expectLater(
      service.promote(report, expectedReportSha256: hash),
      throwsA(predicate((e) => e.toString().contains('개인 번역'))),
    );
    expect(await ApprovedContentSha256.file(seed), before);
  });
  Future<List<String>> researchHashes(Database conn) async {
    final result = <String>[];
    for (final name in [
      'RESEARCH_SOURCE',
      'RESEARCH_SUBJECT',
      'RESEARCH_DECISION',
      'RESEARCH_MEANING_SNAPSHOT',
      'RESEARCH_RELATION_SNAPSHOT',
    ]) {
      final rows = (await conn.query(name)).map(jsonEncode).toList()..sort();
      result.add(ApprovedContentSha256.bytes(utf8.encode(jsonEncode(rows))));
    }
    return result;
  }

  test('구형 복원 전 취소·불량 보존본·정상 보존본과 재복원', () async {
    final before = approval.isNotEmpty ? await researchHashes(db) : null;
    await save();
    await expectLater(
      DatabaseService.resetToSeed(backup: false),
      throwsStateError,
    );
    final out = File('${root.path}/preserved.db');
    final writer = Writer(out)..cancel = true;
    Future<RestoreResult> run(File f) => DatabaseRestoreService(
      sourcePicker: Picker(f.path),
      userBackupWriter: writer,
    ).restore(confirmation: () async => true);
    expect(await run(old), isA<RestoreCancelled>());
    expect((await repo.load(id))!.confirmed, 1);
    writer
      ..cancel = false
      ..broken = true;
    expect(await run(old), isA<RestoreFailed>());
    expect((await repo.load(id))!.confirmed, 1);
    writer.broken = false;
    expect(await run(old), isA<RestoreSucceeded>());
    expect(await repo.load(id), isNull);
    expect(await run(out), isA<RestoreSucceeded>());
    expect((await repo.load(id))!.confirmed, 1);
    final live = await DatabaseService.openDatabaseFile();
    if (approval.isNotEmpty) {
      expect(await researchHashes(live), before);
      expect(
        (await live.rawQuery(
          'SELECT count(*) n FROM RESEARCH_DECISION',
        )).single['n'],
        4451,
      );
    }
    expect(await live.rawQuery('pragma foreign_key_check'), isEmpty);
  });
  test('미지원 버전, 근거 누락, 잘못된 개정 참조·범위·초안 거부', () async {
    await save();
    await repo.autosave(id, 1, sample('임시'), cursor: 1, anchor: 1);
    final snapshot = await const DatabaseSnapshotService().create(
      sourceDatabase: db,
    );
    addTearDown(snapshot.cleanup);
    for (final sql in [
      'UPDATE TRANSLATION_META SET version=99',
      'DELETE FROM TRANSLATION_EVIDENCE',
      'UPDATE TRANSLATION_UNIT SET confirmed=null',
      'UPDATE TRANSLATION_RANGE SET position=9 WHERE position=0',
      'UPDATE TRANSLATION_DRAFT SET cursor=999',
    ]) {
      final bad = await snapshot.file.copy('${root.path}/bad.db');
      final b = await databaseFactory.openDatabase(bad.path);
      await b.execute(sql);
      await b.close();
      await expectLater(
        const DatabaseRestoreSchemaValidator().validateFile(bad.path),
        throwsA(isA<DatabaseValidationException>()),
      );
    }
  });
}
