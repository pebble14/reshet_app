import 'package:sqflite_common/sqlite_api.dart';
import 'word_id_migration.dart';
import '../data/models/alignment.dart';

class AlignmentSchema {
  static const parent =
      'FOREIGN KEY(record,rev) REFERENCES ALIGNMENT_REVISION(record,rev)';
  static const columns = {
    'ALIGNMENT_META':
        'singleton INTEGER PRIMARY KEY CHECK(singleton=1), version INTEGER NOT NULL, set_id TEXT NOT NULL, generation INTEGER NOT NULL',
    'ALIGNMENT_RECORD':
        'id TEXT PRIMARY KEY NOT NULL, head INTEGER NOT NULL, applied INTEGER',
    'ALIGNMENT_REVISION':
        '''record TEXT NOT NULL REFERENCES ALIGNMENT_RECORD(id), rev INTEGER NOT NULL, action TEXT NOT NULL, kind TEXT NOT NULL, a TEXT NOT NULL, b TEXT NOT NULL, absence TEXT NOT NULL, reason TEXT NOT NULL, memo TEXT NOT NULL, changed TEXT NOT NULL, created TEXT NOT NULL, restored INTEGER, digest TEXT NOT NULL,
 PRIMARY KEY(record,rev), FOREIGN KEY(record,restored) REFERENCES ALIGNMENT_REVISION(record,rev)''',
    'ALIGNMENT_RANGE':
        '''record TEXT NOT NULL, rev INTEGER NOT NULL, side INTEGER NOT NULL, pos INTEGER NOT NULL, book TEXT NOT NULL, chapter TEXT NOT NULL, verse TEXT NOT NULL, occurrence INTEGER NOT NULL, version TEXT NOT NULL, parsing TEXT NOT NULL, first_token INTEGER NOT NULL, end_token INTEGER NOT NULL, units INTEGER NOT NULL, reference TEXT NOT NULL, fingerprint TEXT NOT NULL,
 PRIMARY KEY(record,rev,side,pos), $parent''',
    'ALIGNMENT_LINK':
        '''record TEXT NOT NULL, rev INTEGER NOT NULL, pos INTEGER NOT NULL, a INTEGER NOT NULL, b INTEGER NOT NULL,
 PRIMARY KEY(record,rev,pos), UNIQUE(record,rev,a,b), $parent''',
    'ALIGNMENT_OVERRIDE':
        '''record TEXT NOT NULL, rev INTEGER NOT NULL, pos INTEGER NOT NULL, rule TEXT NOT NULL,
 PRIMARY KEY(record,rev,pos), $parent''',
  };
  static String ddl(String name) => 'CREATE TABLE $name (${columns[name]})';
  static Future<List<Map<String, Object?>>> objects(
    DatabaseExecutor db,
  ) => db.rawQuery(
    "SELECT name,sql FROM sqlite_master WHERE upper(name) GLOB 'ALIGNMENT_*'",
  );
  static Future<void> rejectPrivate(DatabaseExecutor db) async {
    if ((await objects(db)).isNotEmpty) {
      throw StateError('개인 장절 대응 구조가 있는 DB는 seed로 사용할 수 없습니다.');
    }
  }

  static Future<AlignmentStamp?> inspect(DatabaseExecutor db) async {
    final rows = await objects(db);
    if (rows.isEmpty) return null;
    requireAlignment(
      rows.length == columns.length &&
          rows.every(
            (r) =>
                columns.containsKey(r['name']) &&
                r['sql'] == ddl(r['name'] as String),
          ),
      '장절 대응 저장 구조가 불완전하거나 호환되지 않습니다.',
    );
    final meta = (await db.query('ALIGNMENT_META')).single;
    requireAlignment(
      meta['version'] == 1 &&
          isWordUuid(meta['set_id'] as String) &&
          (meta['generation'] as int) > 0,
    );
    return (
      set: meta['set_id'] as String,
      generation: meta['generation'] as int,
    );
  }

  static Future<void> create(Transaction tx) async {
    for (final name in columns.keys) {
      await tx.execute(ddl(name));
    }
    await tx.rawInsert('INSERT INTO ALIGNMENT_META VALUES(1,1,?,0)', [
      generateWordUuid(),
    ]);
  }
}
