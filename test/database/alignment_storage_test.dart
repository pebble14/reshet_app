import 'dart:convert';
import 'dart:io';
import 'package:reshet_app/data/models/translation.dart';
import 'package:reshet_app/data/repositories/translation_repository.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:reshet_app/data/models/alignment.dart';
import 'package:reshet_app/data/repositories/alignment_repository.dart';
import 'package:reshet_app/data/repositories/scripture_repository.dart';
import 'package:reshet_app/database/alignment_schema.dart';
import 'package:reshet_app/database/alignment_store.dart';
import 'package:reshet_app/database/approved_content_sha256.dart';
import 'package:reshet_app/database/database_backup_service.dart';
import 'package:reshet_app/database/database_restore_service.dart';
import 'package:reshet_app/database/database_service.dart';
import 'package:reshet_app/database/seed_release_service.dart';
import 'package:reshet_app/database/translation_schema.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'translation_backup_test.dart' show writer;
import 'translation_storage_test.dart' show Picker, sample;

class _Books extends ScriptureRepository {
  _Books() : super(Directory('unused'));
  bool missing = false;
  String version = 'v1', token = '가';
  @override
  String editionStamp(String edition) => version;
  @override
  Future<ReadingBook> load(String edition, [String? book]) async {
    if (missing) throw const ReaderError('미설치');
    return ReadingBook(edition, 'DEMO', version, 'src', [
      Passage('1', 'd', 1, [token, '나', '다'], ['ref'], []),
      const Passage('1', 'd', 2, ['라', '마'], [], []),
      const Passage('2', '3', 1, [], [], ['주석']),
    ]);
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory root;
  late File old, work;
  late Database db;
  late _Books books;
  late AlignmentRepository repo;
  late AlignmentSpan a, b, c, d;
  const empty = AlignmentIndex.empty();
  const confirm = AlignmentAction.confirm;
  const draft = AlignmentAction.draft;
  const prefer = AlignmentAction.prefer;
  const pair = (left: 0, right: 0);
  const rule = (
    a: (ref: 'A.DEMO.1.d', start: 0, end: 2),
    b: (ref: 'B.DEMO.1.d', start: 0, end: 2),
    proof: '가상 기본',
  );
  AlignmentData data({
    List<AlignmentSpan>? left,
    List<AlignmentSpan>? right,
    List<AlignmentEdge> edges = const [pair],
    AlignmentKind kind = AlignmentKind.full,
    String reason = '가상 근거',
  }) => AlignmentData(
    leftEdition: 'A',
    rightEdition: 'B',
    kind: kind,
    left: left ?? [a],
    right: right ?? [b],
    edges: edges,
    reason: reason,
    memo: '기록',
    absenceVersion: kind == AlignmentKind.absent ? 'v1' : '',
  );
  setUpAll(DatabaseService.initialize);
  setUp(() async {
    root = await Directory.systemTemp.createTemp('reshet-q3-');
    final folder = await Directory('${root.path}/data').create();
    DatabaseService.setDataRootOverrideForTest(folder.path);
    work = await File(
      'data/reshet_seed.db',
    ).copy('${folder.path}/reshet_work.db');
    old = await work.copy('${root.path}/old.db');
    db = await DatabaseService.openDatabaseFile();
    expect(await FileSystemEntity.identical(db.path, work.path), true);
    books = _Books();
    repo = AlignmentRepository(books, rules: const []);
    final l = await books.load('A'), r = await books.load('B');
    a = captureSpan(l, 0, 0, 2);
    b = captureSpan(r, 0, 0, 2);
    c = captureSpan(l, 1, 0, 2);
    d = captureSpan(r, 1, 0, 1);
  });
  tearDown(() async {
    await DatabaseService.closeDatabase();
    DatabaseService.setDataRootOverrideForTest(null);
    await root.delete(recursive: true);
  });
  Future<RestoreResult> restore(File f, String? keep) => DatabaseRestoreService(
    sourcePicker: Picker(f.path),
    userBackupWriter: writer(keep),
  ).restore(confirmation: () async => true);
  test('조회 무생성 · 최초 저장 실패 전부 취소 · 세대 및 전역 버전', () async {
    final version = await db.getVersion();
    expect((await repo.load()).records, isEmpty);
    expect(await AlignmentSchema.inspect(db), isNull);
    await expectLater(
      repo.save(empty, null, data(reason: ' '), confirm),
      throwsStateError,
    );
    await expectLater(
      repo.save(empty, null, data(), AlignmentAction.delete),
      throwsStateError,
    );
    expect(await AlignmentSchema.objects(db), isEmpty);
    await repo.save(empty, null, data(), draft);
    expect((await AlignmentSchema.objects(db)).length, 6);
    expect(await db.getVersion(), version);
    expect((await repo.load()).active, isEmpty);
    expect(await db.rawQuery('PRAGMA foreign_key_check'), isEmpty);
  });
  test('반복 표제 · 다대다 양방향 연결 순서 · 연결하지 않은 조합 제외', () async {
    final item = data(
      left: [a, c],
      right: [b, d],
      edges: [(left: 1, right: 0), pair, (left: 0, right: 1)],
      kind: AlignmentKind.partial,
    );
    await repo.save(empty, null, item, confirm);
    await DatabaseService.closeDatabase();
    final index = await repo.load();
    expect((await repo.lookup(index, b, 'A')).single.hits.map((h) => h.to), [
      c,
      a,
    ]);
    expect((await repo.lookup(index, a, 'B')).single.hits.map((h) => h.to), [
      b,
      d,
    ]);
    expect((await repo.lookup(index, c, 'B')).single.hits.single.to, b);
    expect(await repo.lookup(index, d, 'C'), isEmpty);
    expect((await repo.resolve(c)).occurrence, 2);
  });
  test('빈 절 · 잘못된 범위 · 중복 연결 · 빠진 연결 · 동일 판본 거부', () async {
    final book = await books.load('A');
    expect(() => captureSpan(book, 2, 0, 1), throwsStateError);
    expect(() => captureSpan(book, 0, 2, 4), throwsStateError);
    for (final v in [
      data(left: [a, a]),
      data(left: [a, c]),
      data(right: [a]),
      data(edges: [pair, pair]),
      data(edges: [(left: 1, right: 0)]),
      data(kind: AlignmentKind.absent),
    ]) {
      expect(v.check, throwsStateError);
    }
  });
  test('대응 없음은 한 방향이며 대상 판본 변경 시 재검토', () async {
    final missing = data(right: [], edges: [], kind: AlignmentKind.absent);
    await repo.save(empty, null, missing, confirm);
    final index = await repo.load();
    final match = (await repo.lookup(index, a, 'B')).single;
    expect(match.review, false);
    expect(match.hits, isEmpty);
    expect(await repo.lookup(index, b, 'A'), isEmpty);
    books.version = 'v2';
    expect((await repo.lookup(index, a, 'B')).single.review, true);
  });
  test('기본 대응 동일 판정 · 부분 충돌 명시 확인과 기존 유지 · 규칙 변경', () async {
    repo = AlignmentRepository(books, rules: const [rule]);
    expect(repo.basic(data()).single.same, true);
    final item = data(right: [d]);
    final key = repo.basic(item).single.key;
    await expectLater(
      repo.save(empty, null, data(), prefer, change: '동일', acknowledged: [key]),
      throwsStateError,
    );
    await expectLater(repo.save(empty, null, item, confirm), throwsStateError);
    await expectLater(
      repo.save(empty, null, item, prefer, change: '누락'),
      throwsStateError,
    );
    final id = await repo.save(
      empty,
      null,
      item,
      AlignmentAction.keep,
      change: '유지',
      acknowledged: [key],
    );
    expect((await repo.load()).active, isEmpty);
    await repo.save(
      await repo.load(),
      id,
      item,
      prefer,
      change: '우선',
      acknowledged: [key],
    );
    final index = await repo.load();
    expect(index.active.single.decisions, [key]);
    expect((await repo.lookup(index, d, 'A')).single.hits.single.to, a);
    final changed = AlignmentRepository(books, rules: const []);
    expect((await changed.lookup(index, a, 'B')).single.review, true);
  });
  test('다른 확정본과 상대 쪽만 겹쳐도 차단 · 인접 허용 · 역방향 중복 제외', () async {
    final id = await repo.save(empty, null, data(), confirm);
    final index = await repo.load();
    final reversed = AlignmentData(
      leftEdition: 'B',
      rightEdition: 'A',
      kind: AlignmentKind.full,
      left: [b],
      right: [a],
      edges: [pair],
      reason: '역방향',
    );
    await expectLater(
      repo.save(index, null, reversed, draft),
      throwsStateError,
    );
    final overlap = data(left: [c]);
    expect(index.conflicts(overlap, null).single.id, id);
    await expectLater(
      repo.save(index, null, overlap, confirm),
      throwsStateError,
    );
    final next = captureSpan(await books.load('A'), 0, 2, 3);
    await repo.save(index, null, data(left: [next], right: [d]), confirm);
    expect((await repo.load()).active.length, 2);
  });
  test('변경 중 보류는 확정본 유지 · 중단 · 삭제 · 복구는 새 초안', () async {
    final id = await repo.save(empty, null, data(), confirm);
    final second = data(right: [d]);
    await repo.save(await repo.load(), id, second, AlignmentAction.hold);
    expect((await repo.load()).active.single.number, 1);
    await repo.save(await repo.load(), id, second, confirm, change: '편집');
    expect((await repo.load()).active.single.number, 3);
    await repo.historyAction(
      await repo.load(),
      id,
      AlignmentAction.disable,
      '중단',
    );
    expect((await repo.load()).active, isEmpty);
    await repo.historyAction(
      await repo.load(),
      id,
      AlignmentAction.delete,
      '삭제',
    );
    await expectLater(
      repo.save(await repo.load(), id, data(), draft),
      throwsStateError,
    );
    await repo.historyAction(
      await repo.load(),
      id,
      AlignmentAction.restore,
      '복구',
      revision: 1,
    );
    final index = await repo.load();
    expect(index.active, isEmpty);
    expect(index.records.single.revisions.length, 6);
    expect(index.records.single.last.restoredFrom, 1);
    expect(index.records.single.last.data.right.single, b);
  });
  test('원문 변경 또는 미설치 시 확정 거부 · 이력 보존', () async {
    await repo.save(empty, null, data(), confirm);
    final index = await repo.load();
    books.token = '변경';
    expect((await repo.lookup(index, a, 'B')).single.hits, isEmpty);
    books.missing = true;
    expect((await repo.lookup(index, b, 'A')).single.review, true);
    await expectLater(
      repo.save(index, null, data(left: [c], right: [d]), confirm),
      throwsStateError,
    );
    expect((await repo.load()).active.single.data.left.single, a);
  });
  test('교체 중·오래된 목록의 저장 차단 및 쓰기 중단 시 원복', () async {
    final id = await repo.save(empty, null, data(), draft);
    await expectLater(
      repo.save(empty, null, data(right: [d]), draft),
      throwsStateError,
    );
    final index = await repo.load();
    await TranslationSchema.duringReplacement(() async {
      await expectLater(repo.save(index, id, data(), draft), throwsStateError);
    });
    await db.execute(
      "CREATE TRIGGER fail_link BEFORE INSERT ON ALIGNMENT_LINK BEGIN SELECT RAISE(ABORT, 'stop'); END",
    );
    await expectLater(
      repo.save(index, id, data(), confirm, change: '중단'),
      throwsA(isA<DatabaseException>()),
    );
    expect((await repo.load()).stamp, index.stamp);
    await AlignmentStore.validate(db);
  });
  test('삭제 이력도 seed 혼입 및 직접 초기화 차단', () async {
    await File('data/reshet_seed.db').copy('${root.path}/data/reshet_seed.db');
    final id = await repo.save(empty, null, data(), draft);
    await repo.historyAction(
      await repo.load(),
      id,
      AlignmentAction.delete,
      '삭제',
    );
    await expectLater(AlignmentSchema.rejectPrivate(db), throwsStateError);
    await expectLater(
      DatabaseService.resetToSeed(backup: false),
      throwsStateError,
    );
    expect(
      (await repo.load()).records.single.last.action,
      AlignmentAction.delete,
    );
    await DatabaseService.closeDatabase();
    await expectLater(
      SeedReleaseService(root.path).prepare(),
      throwsA(predicate((e) => e.toString().contains('장절 대응'))),
    );
  });
  test('후보 생성 후 개인 대응 추가 시 승격 거절 · 시험 seed 불변', () async {
    await DatabaseService.closeDatabase();
    final seed = await File(
      'data/reshet_seed.db',
    ).copy('${root.path}/data/reshet_seed.db');
    await seed.copy(work.path);
    final service = SeedReleaseService(root.path);
    final report = await service.prepare();
    final before = await ApprovedContentSha256.file(seed);
    await repo.save(empty, null, data(), draft);
    await DatabaseService.closeDatabase();
    final hash = await ApprovedContentSha256.file(report);
    await expectLater(
      service.promote(report, expectedReportSha256: hash),
      throwsA(predicate((e) => e.toString().contains('장절 대응'))),
    );
    expect(await ApprovedContentSha256.file(seed), before);
  });
  test('번역 없는 대응 단독 백업 · 복원 취소 · 보존본 재복원', () async {
    final id = await repo.save(empty, null, data(), confirm);
    final out = File('${root.path}/saved.db');
    final keep = File('${root.path}/keep.db');
    expect(
      await DatabaseBackupService(
        destinationWriter: writer(out.path),
      ).createBackup(),
      isA<BackupSucceeded>(),
    );
    await repo.historyAction(
      await repo.load(),
      id,
      AlignmentAction.disable,
      '중단',
    );
    expect(await restore(old, null), isA<RestoreCancelled>());
    expect((await repo.load()).records.single.last.number, 2);
    expect(await restore(old, keep.path), isA<RestoreSucceeded>());
    expect((await repo.load()).records, isEmpty);
    expect(await restore(out, null), isA<RestoreSucceeded>());
    expect((await repo.load()).active.single.id, id);
    expect(
      await restore(keep, '${root.path}/keep2.db'),
      isA<RestoreSucceeded>(),
    );
    expect(
      (await repo.load()).records.single.last.action,
      AlignmentAction.disable,
    );
  });
  test('손상된 개정이 있는 복원본 거절 · 현재본 유지', () async {
    await repo.save(empty, null, data(), confirm);
    final out = File('${root.path}/broken.db');
    expect(
      await DatabaseBackupService(
        destinationWriter: writer(out.path),
      ).createBackup(),
      isA<BackupSucceeded>(),
    );
    final broken = await databaseFactoryFfi.openDatabase(out.path);
    try {
      await broken.execute("UPDATE ALIGNMENT_REVISION SET memo='tampered'");
    } finally {
      await broken.close();
    }
    expect(await restore(out, null), isA<RestoreRejected>());
    expect((await repo.load()).active.single.data.memo, '기록');
  });
  test('구조 일부 소실 · 연결 누락 거부', () async {
    await repo.save(empty, null, data(), confirm);
    await db.delete('ALIGNMENT_LINK');
    await expectLater(AlignmentStore.validate(db), throwsStateError);
    await db.execute('DROP TABLE ALIGNMENT_LINK');
    await expectLater(AlignmentSchema.inspect(db), throwsStateError);
    await expectLater(AlignmentSchema.rejectPrivate(db), throwsStateError);
  });
  test('가상 번역 확정본·자동 저장과 장절 대응 동시 보존', () async {
    const tr = TranslationRepository();
    final id = tr.newUnit();
    await tr.save(id, 0, sample('확정 문단'), TranslationStatus.confirmed);
    await tr.autosave(id, 1, sample('수정 초안'), cursor: 3, anchor: 1);
    Future<String> snapshot(Database conn) async => jsonEncode({
      for (final name in TranslationSchema.definitions.keys)
        name: await conn.query(name, orderBy: 'rowid'),
    });
    final before = await snapshot(db);
    await repo.save(empty, null, data(), confirm);
    expect(await snapshot(db), before);
    final out = File('${root.path}/combined.db');
    expect(
      await DatabaseBackupService(
        destinationWriter: writer(out.path),
      ).createBackup(),
      isA<BackupSucceeded>(),
    );
    expect(
      await restore(out, '${root.path}/preserve.db'),
      isA<RestoreSucceeded>(),
    );
    expect(await snapshot(await DatabaseService.openDatabaseFile()), before);
    expect((await repo.load()).active.single.data.reason, '가상 근거');
    expect((await tr.load(id))!.pending, true);
  });
}
