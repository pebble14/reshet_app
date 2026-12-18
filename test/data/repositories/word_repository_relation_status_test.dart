import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:reshet_app/data/models/relation_status_lookup.dart';
import 'package:reshet_app/data/repositories/word_repository.dart';
import 'package:reshet_app/database/database_service.dart';
import 'package:reshet_app/database/word_id_migration.dart';
import 'package:reshet_app/domain/word/word_language.dart';
import 'package:reshet_app/domain/word/word_write_models.dart';

import '../../support/database_test_isolation_guard.dart';

const _wordIdA = 'T_STATUS_A';
const _wordIdB = 'T_STATUS_B';
const _wordIdC = 'T_STATUS_C';
const _wordIdD = 'T_STATUS_D';
const _wordIdE = 'T_STATUS_E';
const _wordIdF = 'T_STATUS_F';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late String sourceWorkDbPath;
  late String sourceSeedDbPath;
  Directory? isolatedRoot;

  setUpAll(() async {
    final repoRootPath = Directory.current.path;
    sourceWorkDbPath = p.join(repoRootPath, 'data', 'reshet_work.db');
    sourceSeedDbPath = p.join(repoRootPath, 'data', 'reshet_seed.db');

    expect(File(sourceWorkDbPath).existsSync(), isTrue);
    expect(File(sourceSeedDbPath).existsSync(), isTrue);

    await DatabaseService.closeDatabase();
    DatabaseService.setDataRootOverrideForTest(null);
    await DatabaseService.initialize();
  });

  setUp(() async {
    await DatabaseService.closeDatabase();
    isolatedRoot = await _createIsolatedWorkspace(sourceSeedDbPath);
    final isolatedDataRootPath = p.join(isolatedRoot!.path, 'data');
    ensureSystemTempDatabaseTargets(
      dataRootPath: isolatedDataRootPath,
      actualWorkDbPath: sourceWorkDbPath,
      actualSeedDbPath: sourceSeedDbPath,
    );
    DatabaseService.setDataRootOverrideForTest(isolatedDataRootPath);

    final db = await DatabaseService.openDatabaseFile();
    for (final wordId in const [
      _wordIdA,
      _wordIdB,
      _wordIdC,
      _wordIdD,
      _wordIdE,
      _wordIdF,
    ]) {
      await _insertWord(db, wordId);
    }
  });

  tearDown(() async {
    await DatabaseService.closeDatabase();
    DatabaseService.setDataRootOverrideForTest(null);

    if (isolatedRoot != null && isolatedRoot!.existsSync()) {
      await isolatedRoot!.delete(recursive: true);
    }
  });

  test('같은 단어 쌍의 일반 관계와 Strong 참조를 두 그래프 조회에서 구분한다', () async {
    final repo = WordRepository();
    final expected = <int, String>{};
    for (final type in ['related', 'strong_reference']) {
      final id = await repo.createRelation(
        wordId1: _wordIdA,
        wordId2: _wordIdB,
        relationType: type,
        categoryCode: null,
        statusCode: type == 'related' ? 'asserted' : 'unknown',
        directionCode: 'unknown',
        source: null,
        description: null,
        note: null,
      );
      expected[id] = type;
    }
    expect(expected, hasLength(2));
    for (final edges in [
      await repo.getRelationEdges(_wordIdA),
      await repo.getRelationEdgesWithinWordIdsForGraph([_wordIdA, _wordIdB]),
    ]) {
      expect(edges, hasLength(2));
      expect({for (final e in edges) e.relationId: e.relationType}, expected);
    }
  });

  test('Strong 참조의 상태·방향·근거를 보존하고 수정과 삭제를 되돌린다', () async {
    final repo = WordRepository();
    final db = await DatabaseService.openDatabaseFile();
    const source = 'Strong H0403 (H3559 참조)';
    const description = 'from 3559 (compare 3651);';
    Future<int> create(String status) => repo.createRelation(
      wordId1: _wordIdB,
      wordId2: _wordIdA,
      relationType: 'strong_reference',
      categoryCode: null,
      statusCode: status,
      directionCode: 'w1_to_w2',
      source: source,
      description: description,
      note: null,
    );
    await expectLater(create('asserted'), throwsStateError);
    final id = await create('unknown');
    Future<Map<String, Object?>> read() async => (await db.query(
      'WORD_RELATION',
      where: 'id = ?',
      whereArgs: [id],
    )).single;
    final initial = await read();
    expect(initial['category_code'], 'unspecified');
    expect(initial['direction_code'], 'w2_to_w1');
    expect(initial['status_code'], 'unknown');
    expect(initial['source'], source);
    expect(initial['description'], description);
    expect(initial['note'], isNull);
    Future<void> change(String type) => repo.updateRelation(
      relationId: id,
      relationType: type,
      categoryCode: null,
      statusCode: 'asserted',
      directionCode: 'w2_to_w1',
      source: source,
      description: description,
      note: '연구 메모',
    );
    await expectLater(change('strong_reference'), throwsStateError);
    expect(await read(), initial);
    expect(await _relationHistoryRows(id), hasLength(1));
    await change('related');
    expect((await read())['relation_type'], 'related');
    expect((await read())['description'], description);
    await repo.undoLastChange();
    expect(await read(), initial);
    await repo.deleteRelation(id);
    expect(
      await db.query('WORD_RELATION', where: 'id = ?', whereArgs: [id]),
      isEmpty,
    );
    await repo.undoLastChange();
    expect(await read(), initial);
  });

  test('Undo가 차단 이력을 건너뛰어 예전 단어를 되돌리지 않는다', () async {
    final db = await DatabaseService.openDatabaseFile();
    await db.execute(
      'ALTER TABLE CHANGE_HISTORY ADD COLUMN undo_block_reason TEXT',
    );
    for (final entry in [
      ('older', _wordIdA, null),
      ('blocked', _wordIdB, '이력이 모호합니다.'),
    ]) {
      await db.insert('CHANGE_HISTORY', {
        'group_id': entry.$1,
        'action_type': 'create',
        'entity_type': 'word',
        'entity_id': entry.$2,
        'after_json': jsonEncode({'id': entry.$2}),
        'created_at': '2099-01-01T00:00:00',
        'undo_block_reason': entry.$3,
      });
    }

    final repository = WordRepository();
    await expectLater(
      repository.undoLastChange(),
      throwsA(
        isA<StateError>().having(
          (e) => e.message,
          'message',
          contains('이력이 모호합니다.'),
        ),
      ),
    );
    expect(
      await db.query(
        'WORD_TABLE',
        columns: ['id'],
        where: 'id = ?',
        whereArgs: [_wordIdA],
      ),
      hasLength(1),
    );
    expect(
      await db.query(
        'CHANGE_HISTORY',
        columns: ['id'],
        where: 'group_id = ? AND undone_at IS NULL',
        whereArgs: ['blocked'],
      ),
      hasLength(1),
    );
    await db.delete(
      'CHANGE_HISTORY',
      where: 'group_id = ?',
      whereArgs: ['blocked'],
    );
    expect((await repository.undoLastChange()).didUndo, isTrue);
    expect(
      await db.query(
        'WORD_TABLE',
        columns: ['id'],
        where: 'id = ?',
        whereArgs: [_wordIdA],
      ),
      isEmpty,
    );
  });

  test('표준 태그와 사용자 언어를 저장하고 다시 열어 식별한다', () async {
    final repository = WordRepository();
    const wordId = 'TEST_LANGUAGE_WORD';
    CanonicalWordWritePayload payload(WordLanguage language) =>
        CanonicalWordWritePayload(
          language: language.name,
          languageIdentity: language,
          strongNumber: null,
          expressionSets: const [],
          note: null,
        );

    await repository.createWord(
      id: wordId,
      payload: payload(const WordLanguage.standard('유가리틱어', 'uga')),
    );
    final seed = await repository.getWordEditSeedForDetailEdit(wordId);
    expect(seed?.language, '우가리트어');
    expect(seed?.languageIdentity?.tag, 'uga');
    expect(
      (await repository.searchWordsMap('우가릿어')).map((item) => item.wordId),
      contains(wordId),
    );
    final label = await repository.getWordLabelDisplayItemsByIdsForGraphBatch([
      wordId,
    ]);
    expect(label.single.languageKey, 'iana:uga');

    await repository.updateWord(
      id: wordId,
      payload: payload(
        const WordLanguage.custom(
          '시험 언어',
          source: '시험 출처',
          unverifiedTag: 'x-trial',
        ),
      ),
    );
    await DatabaseService.closeDatabase();
    final reopened = await repository.getWordEditSeedForDetailEdit(wordId);
    final custom = (await repository.listUserLanguages()).single;
    expect(reopened?.languageIdentity?.userId, custom.userId);
    expect(custom.unverifiedTag, 'x-trial');
    expect(custom.source, '시험 출처');
    expect((await repository.undoLastChange()).didUndo, isTrue);
    final restored = await repository.getWordEditSeedForDetailEdit(wordId);
    expect(restored?.languageIdentity?.tag, 'uga');
    expect(restored?.languageIdentity?.userId, isNull);
  });

  test('앱에서 이관된 DB를 열고 UUID만 발급하며 충돌을 건너뛴다', () async {
    final repository = WordRepository();
    final relationId = await repository.createRelation(
      wordId1: _wordIdA,
      wordId2: _wordIdB,
      categoryCode: null,
      relationType: null,
      statusCode: 'asserted',
      directionCode: 'w1_to_w2',
      note: null,
      source: null,
    );
    await repository.deleteWord(_wordIdA);
    await DatabaseService.closeDatabase();
    DatabaseService.configureWordUuidMigration(enabled: true);
    addTearDown(() async {
      await DatabaseService.closeDatabase();
      DatabaseService.configureWordUuidMigration(enabled: false);
    });
    final db = await DatabaseService.openDatabaseFile();
    final mappings = await db.query(
      'LEGACY_WORD_ID_MAP',
      where: 'legacy_word_id IN (?, ?)',
      whereArgs: [_wordIdA, _wordIdB],
    );
    final byOldId = {
      for (final m in mappings) m['legacy_word_id']: m['word_uuid'] as String,
    };
    final a = byOldId[_wordIdA]!;
    final b = byOldId[_wordIdB]!;
    expect(isWordUuid(a), isTrue);
    expect(isWordUuid(b), isTrue);
    expect((await repository.undoLastChange()).didUndo, isTrue);
    final relations = await db.query(
      'WORD_RELATION',
      where: 'id = ?',
      whereArgs: [relationId],
    );
    expect(relations.single['word_id_1'], a.compareTo(b) < 0 ? a : b);
    expect(relations.single['word_id_2'], a.compareTo(b) < 0 ? b : a);
    expect(
      relations.single['direction_code'],
      a.compareTo(b) < 0 ? 'w1_to_w2' : 'w2_to_w1',
    );

    final sourceId = (await repository.searchStrongExactMap(
      'H0001',
    )).first.wordId;
    expect(isWordUuid(sourceId), isTrue);
    const fresh = 'fccccccc-cccc-4ccc-accc-cccccccccccc';
    final candidates = [sourceId, fresh].iterator;
    final allocating = WordRepository(
      uuidGenerator: () {
        candidates.moveNext();
        return candidates.current;
      },
    );
    final payload = CanonicalWordWritePayload(
      language: '시험 언어',
      strongNumber: 'H99999',
      expressionSets: const [],
      note: null,
    );
    expect(await allocating.createWordWithGeneratedId(payload), fresh);
    await repository.deleteWord(fresh);
    await expectLater(
      WordRepository(
        uuidGenerator: () => fresh,
      ).createWordWithGeneratedId(payload),
      throwsStateError,
    );
    await expectLater(
      db.insert('WORD_TABLE', {'id': 'H9999_9999', '언어': '시험 언어'}),
      throwsA(anything),
    );
    expect(await db.rawQuery('PRAGMA foreign_key_check'), isEmpty);
  });

  group('관계 상태 repository 계약', () {
    test('lookup을 정렬된 typed 값으로 반환하고 edge 표시 정보를 보존한다', () async {
      final repository = WordRepository();
      final statuses = await repository.getRelationStatuses();

      expect(statuses.map((status) => status.code), const [
        'asserted',
        'hypothesized',
        'disputed',
        'uncertain',
        'rejected',
        'unknown',
        'inferred',
      ]);
      expect(statuses.map((status) => status.sortOrder), [1, 2, 3, 4, 5, 6, 7]);
      expect(statuses.last.displayLabel, '기존 데이터 기반');
      expect(
        RelationStatusLookup.fromMap(const {
          'code': 'fallback-code',
          'label': '   ',
          'sort_order': 9,
        }).displayLabel,
        'fallback-code',
      );

      final db = await DatabaseService.openDatabaseFile();
      final relationId = await _insertRelation(
        db,
        wordId1: _wordIdA,
        wordId2: _wordIdB,
        statusCode: 'inferred',
      );

      final centerEdges = await repository.getRelationEdges(_wordIdA);
      final visibleEdges = await repository
          .getRelationEdgesWithinWordIdsForGraph([_wordIdA, _wordIdB]);

      for (final edge in [centerEdges.single, visibleEdges.single]) {
        expect(edge.relationId, relationId);
        expect(edge.statusCode, 'inferred');
        expect(edge.statusLabel, '기존 데이터 기반');
        expect(edge.statusDescription, contains('독립적으로 확정·검증되었음을 뜻하지 않는다'));
      }
    });

    test(
      '상태 create/update를 history에 보존하고 status-only update를 undo한다',
      () async {
        final repository = WordRepository();
        final relationId = await repository.createRelation(
          wordId1: _wordIdA,
          wordId2: _wordIdB,
          categoryCode: null,
          relationType: null,
          statusCode: ' hypothesized ',
          directionCode: 'unknown',
          note: null,
          source: null,
        );

        expect(await _relationStatusCode(relationId), 'hypothesized');
        var historyRows = await _relationHistoryRows(relationId);
        expect(historyRows, hasLength(1));
        expect(
          _decodeHistoryPayload(
            historyRows.single,
            'after_json',
          )['status_code'],
          'hypothesized',
        );

        await repository.updateRelation(
          relationId: relationId,
          categoryCode: null,
          relationType: null,
          statusCode: 'asserted',
          directionCode: 'unknown',
          note: null,
          source: null,
        );

        expect(await _relationStatusCode(relationId), 'asserted');
        historyRows = await _relationHistoryRows(relationId);
        expect(historyRows, hasLength(2));
        final updateHistory = historyRows.last;
        expect(updateHistory['action_type'], 'update');
        expect(
          _decodeHistoryPayload(updateHistory, 'before_json')['status_code'],
          'hypothesized',
        );
        expect(
          _decodeHistoryPayload(updateHistory, 'after_json')['status_code'],
          'asserted',
        );

        final undoResult = await repository.undoLastChange();
        expect(undoResult.didUndo, isTrue);
        expect(await _relationStatusCode(relationId), 'hypothesized');
        historyRows = await _relationHistoryRows(relationId);
        expect(historyRows.last['undone_at'], isNotNull);
      },
    );

    test('빈 값과 미정의 상태는 relation과 history를 변경하지 않는다', () async {
      final repository = WordRepository();
      final relationId = await repository.createRelation(
        wordId1: _wordIdA,
        wordId2: _wordIdB,
        categoryCode: null,
        relationType: null,
        statusCode: 'asserted',
        directionCode: 'unknown',
        note: null,
        source: null,
      );
      final historyCountBefore = await _relationHistoryCount();
      final relationCountBefore = await _relationCount();

      for (final invalidStatusCode in const ['   ', 'not-defined']) {
        await expectLater(
          repository.updateRelation(
            relationId: relationId,
            categoryCode: null,
            relationType: null,
            statusCode: invalidStatusCode,
            directionCode: 'unknown',
            note: null,
            source: null,
          ),
          throwsA(isA<ArgumentError>()),
        );
      }

      await expectLater(
        repository.createRelation(
          wordId1: _wordIdC,
          wordId2: _wordIdD,
          categoryCode: null,
          relationType: null,
          statusCode: ' ',
          directionCode: 'unknown',
          note: null,
          source: null,
        ),
        throwsA(isA<ArgumentError>()),
      );
      await expectLater(
        repository.createRelation(
          wordId1: _wordIdE,
          wordId2: _wordIdF,
          categoryCode: null,
          relationType: null,
          statusCode: 'not-defined',
          directionCode: 'unknown',
          note: null,
          source: null,
        ),
        throwsA(isA<ArgumentError>()),
      );

      expect(await _relationStatusCode(relationId), 'asserted');
      expect(await _relationCount(), relationCountBefore);
      expect(await _relationHistoryCount(), historyCountBefore);
    });
  });
}

Future<Directory> _createIsolatedWorkspace(String sourceSeedDbPath) async {
  final isolatedRoot = await Directory.systemTemp.createTemp(
    'reshet_relation_status_repository_',
  );
  final isolatedDataDir = Directory(p.join(isolatedRoot.path, 'data'));
  await isolatedDataDir.create(recursive: true);
  await File(
    sourceSeedDbPath,
  ).copy(p.join(isolatedDataDir.path, 'reshet_seed.db'));
  await File(
    sourceSeedDbPath,
  ).copy(p.join(isolatedDataDir.path, 'reshet_work.db'));
  return isolatedRoot;
}

Future<void> _insertWord(dynamic db, String wordId) async {
  await db.insert('WORD_TABLE', {
    'id': wordId,
    '\uC5B8\uC5B4': '테스트 언어',
    '\uC2A4\uD2B8\uB871\uB118\uBC84': '',
  });
  await db.insert('word_expression_set', {
    'word_id': wordId,
    'seq': 1,
    'is_representative': 1,
    'spelling': wordId,
    'transliteration': '$wordId-transliteration',
  });
  await db.insert('word_meaning_set', {
    'word_id': wordId,
    'seq': 1,
    'meaning': '$wordId-meaning',
  });
}

Future<int> _insertRelation(
  dynamic db, {
  required String wordId1,
  required String wordId2,
  required String statusCode,
}) async {
  return await db.insert('WORD_RELATION', {
    'word_id_1': wordId1,
    'word_id_2': wordId2,
    'status_code': statusCode,
    'direction_code': 'unknown',
    'updated_at': DateTime.now().toIso8601String(),
  });
}

Future<String?> _relationStatusCode(int relationId) async {
  final db = await DatabaseService.openDatabaseFile();
  final rows = await db.query(
    'WORD_RELATION',
    columns: ['status_code'],
    where: 'id = ?',
    whereArgs: [relationId],
    limit: 1,
  );
  return rows.single['status_code'] as String?;
}

Future<List<Map<String, Object?>>> _relationHistoryRows(int relationId) async {
  final db = await DatabaseService.openDatabaseFile();
  return await db.query(
    'CHANGE_HISTORY',
    where: 'entity_type = ? AND entity_id = ?',
    whereArgs: ['relation', relationId.toString()],
    orderBy: 'id ASC',
  );
}

Map<String, dynamic> _decodeHistoryPayload(
  Map<String, Object?> historyRow,
  String column,
) {
  return Map<String, dynamic>.from(
    jsonDecode(historyRow[column]! as String) as Map,
  );
}

Future<int> _relationCount() async {
  final db = await DatabaseService.openDatabaseFile();
  final rows = await db.rawQuery('SELECT COUNT(*) AS count FROM WORD_RELATION');
  return rows.single['count']! as int;
}

Future<int> _relationHistoryCount() async {
  final db = await DatabaseService.openDatabaseFile();
  final rows = await db.rawQuery(
    "SELECT COUNT(*) AS count FROM CHANGE_HISTORY WHERE entity_type = 'relation'",
  );
  return rows.single['count']! as int;
}
