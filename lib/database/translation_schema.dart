import 'package:sqflite_common/sqlite_api.dart';
import 'word_id_migration.dart';

class TranslationSchema {
  // 파일 교체 중 같은 프로세스의 지연 저장이 이전 DB에 기록되는 것을 막는다.
  static bool _replacing = false;
  static void checkWritable() {
    if (_replacing) throw StateError('DB 교체 중입니다. 완료 후 번역을 다시 확인하세요.');
  }

  static Future<T> duringReplacement<T>(Future<T> Function() run) async {
    checkWritable();
    _replacing = true;
    try {
      return await run();
    } finally {
      _replacing = false;
    }
  }

  static const definitions = {
    'TRANSLATION_META':
        'singleton INTEGER PRIMARY KEY CHECK(singleton=1), version INTEGER NOT NULL, set_id TEXT NOT NULL, generation INTEGER NOT NULL CHECK(generation>=0)',
    'TRANSLATION_UNIT':
        'id TEXT PRIMARY KEY NOT NULL, book TEXT NOT NULL, head INTEGER NOT NULL DEFAULT 0, confirmed INTEGER, generation INTEGER NOT NULL, created TEXT NOT NULL, updated TEXT NOT NULL',
    'TRANSLATION_REVISION':
        '''unit TEXT NOT NULL REFERENCES TRANSLATION_UNIT(id), seq INTEGER NOT NULL CHECK(seq>0),
 id TEXT NOT NULL UNIQUE, status TEXT NOT NULL CHECK(status IN ('draft','review','confirmed')),
 body TEXT NOT NULL, reason TEXT NOT NULL, question TEXT NOT NULL, saved TEXT NOT NULL, restored_from INTEGER, range_count INTEGER NOT NULL, evidence_count INTEGER NOT NULL,
 PRIMARY KEY(unit,seq), FOREIGN KEY(unit,restored_from) REFERENCES TRANSLATION_REVISION(unit,seq)''',
    'TRANSLATION_RANGE':
        '''unit TEXT NOT NULL, rev INTEGER NOT NULL, position INTEGER NOT NULL, edition TEXT NOT NULL, book TEXT NOT NULL, chapter TEXT NOT NULL, verse TEXT NOT NULL, payload TEXT NOT NULL,
 PRIMARY KEY(unit,rev,position), FOREIGN KEY(unit,rev) REFERENCES TRANSLATION_REVISION(unit,seq)''',
    'TRANSLATION_EVIDENCE':
        '''unit TEXT NOT NULL, rev INTEGER NOT NULL, position INTEGER NOT NULL, word_id TEXT, payload TEXT NOT NULL,
 PRIMARY KEY(unit,rev,position), FOREIGN KEY(unit,rev) REFERENCES TRANSLATION_REVISION(unit,seq)''',
    'TRANSLATION_DRAFT':
        '''unit TEXT PRIMARY KEY NOT NULL REFERENCES TRANSLATION_UNIT(id), base INTEGER NOT NULL, generation INTEGER NOT NULL, payload TEXT NOT NULL, cursor INTEGER NOT NULL, anchor INTEGER NOT NULL, saved TEXT NOT NULL''',
  };
  static Future<List<Map<String, Object?>>> objects(
    DatabaseExecutor db,
  ) => db.rawQuery(
    "SELECT name,sql FROM sqlite_master WHERE upper(name) GLOB 'TRANSLATION_*'",
  );
  static Future<void> rejectPrivate(DatabaseExecutor db) async {
    if ((await objects(db)).isNotEmpty) {
      throw StateError('개인 번역 구조가 있는 DB는 seed로 사용할 수 없습니다.');
    }
  }

  static String ddl(String name) => 'CREATE TABLE $name (${definitions[name]})';
  static Future<bool> exists(DatabaseExecutor db) async {
    final rows = await objects(db);
    if (rows.isEmpty) return false;
    if (rows.length != definitions.length ||
        rows.any(
          (r) =>
              !definitions.containsKey(r['name']) ||
              r['sql'] != ddl(r['name'] as String),
        )) {
      throw StateError('번역 저장 구조가 불완전하거나 호환되지 않습니다.');
    }
    final meta = (await db.query('TRANSLATION_META')).single;
    if (meta['version'] != 1 || !isWordUuid(meta['set_id'] as String)) {
      throw StateError('번역 형식 또는 자료 식별자 오류');
    }
    return true;
  }

  static Future<void> ensure(Transaction tx) async {
    if (await exists(tx)) return;
    for (final name in definitions.keys) {
      await tx.execute(ddl(name));
    }
    await tx.execute(
      'CREATE INDEX idx_tr_unit_book ON TRANSLATION_UNIT(book,updated)',
    );
    await tx.execute(
      'CREATE INDEX idx_tr_address ON TRANSLATION_RANGE(edition,book,chapter,verse)',
    );
    await tx.execute(
      'CREATE INDEX idx_tr_word ON TRANSLATION_EVIDENCE(word_id)',
    );
    await tx.rawInsert('INSERT INTO TRANSLATION_META VALUES(1,1,?,0)', [
      generateWordUuid(),
    ]);
  }
}
