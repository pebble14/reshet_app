import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:reshet_app/database/word_id_migration.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

const _low = '00000000-0000-4000-8000-000000000001';
const _high = 'ffffffff-ffff-4fff-bfff-ffffffffffff';

void main() {
  late Database db;

  setUp(() async {
    sqfliteFfiInit();
    db = await databaseFactoryFfi.openDatabase(inMemoryDatabasePath);
    await db.execute('PRAGMA foreign_keys=ON');
    await db.execute('CREATE TABLE WORD_TABLE(id TEXT NOT NULL PRIMARY KEY)');
    for (final table in ['word_expression_set', 'word_meaning_set']) {
      await db.execute(
        'CREATE TABLE $table(word_id TEXT REFERENCES WORD_TABLE(id))',
      );
    }
    await db.execute('''
      CREATE TABLE WORD_RELATION (
        id INTEGER PRIMARY KEY,
        word_id_1 TEXT NOT NULL REFERENCES WORD_TABLE(id),
        word_id_2 TEXT NOT NULL REFERENCES WORD_TABLE(id),
        direction_code TEXT NOT NULL,
        CHECK(word_id_1 < word_id_2)
      )
    ''');
    await db.execute('''
      CREATE TABLE CHANGE_HISTORY (
        id INTEGER PRIMARY KEY,
        action_type TEXT NOT NULL,
        entity_type TEXT NOT NULL,
        entity_id TEXT NOT NULL,
        before_json TEXT,
        after_json TEXT,
        undone_at TEXT
      )
    ''');
    await db.insert('WORD_TABLE', {'id': 'H0001_0000'});
    await db.insert('WORD_TABLE', {'id': 'H0002_0000'});
  });

  tearDown(() => db.close());

  test(
    'retries a generated collision and preserves semantic edge directions',
    () async {
      final first = {'word_id_1': 'H0001_0000', 'word_id_2': 'H0002_0000'};
      for (final direction in ['w1_to_w2', 'unknown']) {
        await db.insert('WORD_RELATION', {
          ...first,
          'direction_code': direction,
        });
      }
      await db.insert('word_expression_set', {'word_id': 'H0001_0000'});
      final values = <String>[_high, _low].iterator;
      final result = await migrateLegacyWordIds(
        db,
        verifiedReleaseIds: {'H0001_0000': _high},
        generate: () {
          expect(values.moveNext(), isTrue);
          return values.current;
        },
      );
      expect(result.words, 2);
      final edges = await db.query('WORD_RELATION', orderBy: 'id');
      expect(edges.first['word_id_1'], _low);
      expect(edges.first['word_id_2'], _high);
      expect(edges.map((edge) => edge['direction_code']), [
        'w2_to_w1',
        'unknown',
      ]);
      expect((await db.query('word_expression_set')).single['word_id'], _high);
      expect(await db.rawQuery('PRAGMA foreign_key_check'), isEmpty);
      expect((await migrateLegacyWordIds(db)).words, 0);
    },
  );

  test(
    'preserves separate lifetimes and keeps ambiguous snapshots intact',
    () async {
      final first = jsonEncode({'id': 'H0001_0000', '표기1': '이전 단어'});
      final second = jsonEncode({'id': 'H0001_0000', '표기1': '현재 단어'});
      final invalid = jsonEncode({'id': 'no_matching_snapshot'});
      for (final entry in [
        ('create', null, first),
        ('delete', first, null),
        ('create', null, second),
        ('update', invalid, invalid),
      ]) {
        await db.insert('CHANGE_HISTORY', {
          'entity_type': 'word',
          'entity_id': 'H0001_0000',
          'action_type': entry.$1,
          'before_json': entry.$2,
          'after_json': entry.$3,
        });
      }
      final result = await migrateLegacyWordIds(db);
      expect(result.historyRewritten, 3);
      expect(result.historyBlocked, 1);
      final rows = await db.query('CHANGE_HISTORY', orderBy: 'id');
      expect(rows[0]['entity_id'], rows[1]['entity_id']);
      expect(rows[0]['entity_id'], isNot(rows[2]['entity_id']));
      expect(rows[3]['after_json'], invalid);
      expect(rows[3]['undo_block_reason'], isNotNull);
    },
  );

  test(
    'refuses duplicate verified IDs and rolls back exhausted generation',
    () async {
      await expectLater(
        migrateLegacyWordIds(
          db,
          verifiedReleaseIds: {'H0001_0000': _low, 'H0002_0000': _low},
        ),
        throwsStateError,
      );
      await expectLater(
        migrateLegacyWordIds(db, generate: () => _low),
        throwsStateError,
      );
      expect(
        (await db.query('WORD_TABLE', orderBy: 'id')).map((r) => r['id']),
        ['H0001_0000', 'H0002_0000'],
      );
      expect(
        await db.rawQuery(
          "SELECT 1 FROM sqlite_master WHERE name='LEGACY_WORD_ID_MAP'",
        ),
        isEmpty,
      );
    },
  );
}
