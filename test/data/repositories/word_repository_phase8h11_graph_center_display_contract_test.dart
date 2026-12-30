import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:reshet_app/data/repositories/word_repository.dart';
import 'package:reshet_app/database/database_service.dart';
import 'package:reshet_app/domain/graph/graph_center_word_display_item.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late String repoRootPath;
  late String sourceWorkDbPath;
  Directory? isolatedRoot;

  setUpAll(() async {
    repoRootPath = Directory.current.path;
    sourceWorkDbPath = p.join(repoRootPath, 'data', 'reshet_work.db');

    expect(
      File(sourceWorkDbPath).existsSync(),
      isTrue,
      reason:
          'Phase 8-H-11 graph center display contract test needs the seed work DB.',
    );

    await DatabaseService.closeDatabase();
    await DatabaseService.initialize();
  });

  setUp(() async {
    await DatabaseService.closeDatabase();
    isolatedRoot = await _createIsolatedWorkspace(
      repoRootPath,
      sourceWorkDbPath,
    );
    DatabaseService.setDataRootOverrideForTest(
      p.join(isolatedRoot!.path, 'data'),
    );
  });

  tearDown(() async {
    await DatabaseService.closeDatabase();
    DatabaseService.setDataRootOverrideForTest(null);

    if (isolatedRoot != null && isolatedRoot!.existsSync()) {
      await isolatedRoot!.delete(recursive: true);
    }
  });

  group('Phase 8-H-11 graph center display contract first slice', () {
    test(
      'projects center node full display into the minimal typed contract',
      () async {
        final repository = WordRepository();
        final db = await DatabaseService.openDatabaseFile();
        const wordId = '70000002-0000-4000-8000-000000000001';

        await _insertWord(
          db,
          id: wordId,
          language: ' test-language ',
          strongNumber: 'h00042',
          meaning1: ' stale legacy center meaning ',
          canonicalMeaning1: ' canonical center meaning ',
          expressionRows: const [
            {
              'seq': 1,
              'is_representative': 1,
              'spelling': 'representative-center-spelling',
              'transliteration': 'representative-center-translit',
              'pronunciation': 'representative-center-pron',
            },
          ],
        );

        final item = await repository
            .getGraphCenterWordDisplayItemByIdForGraphCenterSingleWord(wordId);

        expect(item, isA<GraphCenterWordDisplayItem>());
        expect(item!.wordId, wordId);
        expect(item.language, 'test-language');
        expect(item.displayStrongNumber, 'H42');
        expect(item.representativeSpelling, 'representative-center-spelling');
        expect(
          item.representativeTransliteration,
          'representative-center-translit',
        );
        expect(item.representativePronunciation, 'representative-center-pron');
        expect(item.primaryMeaning, 'canonical center meaning');
      },
    );

    test(
      'falls back to the first normalized expression only when representative row is absent',
      () async {
        final repository = WordRepository();
        final db = await DatabaseService.openDatabaseFile();
        const wordId = '70000002-0000-4000-8000-000000000002';

        await _insertWord(
          db,
          id: wordId,
          meaning1: 'fallback meaning',
          expressionRows: const [
            {
              'seq': 2,
              'is_representative': 0,
              'spelling': 'second-normalized-spelling',
              'transliteration': 'second-normalized-translit',
              'pronunciation': 'second-normalized-pron',
            },
            {
              'seq': 1,
              'is_representative': 0,
              'spelling': 'first-normalized-spelling',
              'transliteration': 'first-normalized-translit',
              'pronunciation': 'first-normalized-pron',
            },
          ],
        );

        final item = await repository
            .getGraphCenterWordDisplayItemByIdForGraphCenterSingleWord(wordId);

        expect(item, isNotNull);
        expect(item!.representativeSpelling, 'first-normalized-spelling');
        expect(item.representativeTransliteration, 'first-normalized-translit');
        expect(item.representativePronunciation, 'first-normalized-pron');
        expect(item.primaryMeaning, 'fallback meaning');
      },
    );
  });
}

Future<Directory> _createIsolatedWorkspace(
  String repoRootPath,
  String sourceWorkDbPath,
) async {
  final tmpRoot = Directory(
    p.join(repoRootPath, '.tmp_phase8h11_graph_center_display_contract_tests'),
  );
  if (!tmpRoot.existsSync()) {
    await tmpRoot.create(recursive: true);
  }

  final isolatedRoot = Directory(
    p.join(tmpRoot.path, 'case_${DateTime.now().microsecondsSinceEpoch}'),
  );
  await isolatedRoot.create(recursive: true);

  final dataDir = Directory(p.join(isolatedRoot.path, 'data'));
  await dataDir.create(recursive: true);

  await File(sourceWorkDbPath).copy(p.join(dataDir.path, 'reshet_seed.db'));
  await File(sourceWorkDbPath).copy(p.join(dataDir.path, 'reshet_work.db'));

  return isolatedRoot;
}

Future<void> _insertWord(
  dynamic db, {
  required String id,
  String language = 'test',
  String? strongNumber,
  required String meaning1,
  String? canonicalMeaning1,
  required List<Map<String, Object?>> expressionRows,
}) async {
  await db.insert('WORD_TABLE', {
    'id': id,
    '\uC5B8\uC5B4': language,
    '\uC2A4\uD2B8\uB871\uB118\uBC84': strongNumber,
  });

  for (final row in expressionRows) {
    await db.insert('word_expression_set', {'word_id': id, ...row});
  }
  await db.insert('word_meaning_set', {
    'word_id': id,
    'seq': 1,
    'meaning': canonicalMeaning1 ?? meaning1,
  });
  if (canonicalMeaning1 != null) {
    await db.insert('word_meaning_set', {
      'word_id': id,
      'seq': 2,
      'meaning': meaning1,
    });
  }
}
