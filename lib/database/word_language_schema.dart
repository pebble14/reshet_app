import 'package:sqflite_common/sqlite_api.dart';

/// Preserve existing language labels until an explicit assignment is made.
Future<void> ensureWordLanguageSchema(Database database) async {
  await database.transaction((txn) async {
    await txn.execute('''
      CREATE TABLE IF NOT EXISTS USER_LANGUAGE (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        name TEXT NOT NULL CHECK (length(trim(name)) > 0),
        source TEXT NOT NULL,
        unverified_tag TEXT NOT NULL DEFAULT '',
        UNIQUE (name, source, unverified_tag)
      )
    ''');
    final columns = {
      for (final column in await txn.rawQuery('PRAGMA table_info(WORD_TABLE)'))
        column['name'],
    };
    if (!columns.contains('language_tag')) {
      await txn.execute('ALTER TABLE WORD_TABLE ADD COLUMN language_tag TEXT');
    }
    if (!columns.contains('user_language_id')) {
      await txn.execute('''
        ALTER TABLE WORD_TABLE ADD COLUMN user_language_id INTEGER
          REFERENCES USER_LANGUAGE(id)
          CHECK (language_tag IS NULL OR user_language_id IS NULL)
      ''');
    }
    await txn.execute('''
      CREATE INDEX IF NOT EXISTS idx_word_language_tag
      ON WORD_TABLE(language_tag) WHERE language_tag IS NOT NULL
    ''');
    await txn.execute('''
      CREATE INDEX IF NOT EXISTS idx_word_user_language
      ON WORD_TABLE(user_language_id) WHERE user_language_id IS NOT NULL
    ''');
    if ((await txn.rawQuery('''
      SELECT 1
      FROM WORD_TABLE w LEFT JOIN USER_LANGUAGE u ON u.id = w.user_language_id
      WHERE w.user_language_id IS NOT NULL
        AND (w.language_tag IS NOT NULL OR u.id IS NULL)
      LIMIT 1
    ''')).isNotEmpty) {
      throw StateError('저장된 단어에 충돌하거나 누락된 언어 참조가 있습니다.');
    }
  });
}
