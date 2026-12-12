import 'dart:convert';
import 'dart:math';

import 'package:sqflite_common/sqlite_api.dart';

final _uuidV4 = RegExp(
  r'^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$',
);

bool isWordUuid(String value) => _uuidV4.hasMatch(value);

/// A release can reuse existing identities only after its complete digest matches.
class ReleaseWordIdCatalog {
  static const assetPath = 'assets/migrations/legacy_seed_word_ids.json';
  static final _sha256 = RegExp(r'^[0-9a-f]{64}$');
  final Map<String, Map<String, String>> _byDigest;

  ReleaseWordIdCatalog._(this._byDigest);

  factory ReleaseWordIdCatalog.fromJson(String raw) {
    final payload = jsonDecode(raw) as Map<String, Object?>;
    final byDigest = <String, Map<String, String>>{};
    for (final entry in (payload['releases'] as List)) {
      final release = entry as Map<String, Object?>;
      final name = release['release'] as String;
      final sha256 = release['sha256'] as String;
      final ids = (release['word_ids'] as Map).cast<String, String>();
      if (name.trim().isEmpty ||
          !_sha256.hasMatch(sha256) ||
          byDigest.containsKey(sha256) ||
          ids.isEmpty ||
          ids.keys.any((id) => id.trim().isEmpty) ||
          !ids.values.every(isWordUuid) ||
          ids.values.toSet().length != ids.length) {
        throw FormatException('검증된 배포본 ID 대응표가 유효하지 않습니다.');
      }
      byDigest[sha256] = Map.unmodifiable(ids);
    }
    return ReleaseWordIdCatalog._(Map.unmodifiable(byDigest));
  }

  bool get isEmpty => _byDigest.isEmpty;

  Map<String, String> forDigest(String digest) => _byDigest[digest] ?? const {};
}

Future<bool> hasWordUuidMigration(DatabaseExecutor db) async {
  final rows = await db.rawQuery(
    "SELECT 1 FROM sqlite_master WHERE type='table' AND name='LEGACY_WORD_ID_MAP'",
  );
  return rows.isNotEmpty;
}

String generateWordUuid() {
  final random = Random.secure();
  final bytes = List.generate(16, (_) => random.nextInt(256));
  bytes[6] = (bytes[6] & 0x0f) | 0x40;
  bytes[8] = (bytes[8] & 0x3f) | 0x80;
  final hex = bytes
      .map((byte) => byte.toRadixString(16).padLeft(2, '0'))
      .join();
  return '${hex.substring(0, 8)}-${hex.substring(8, 12)}-'
      '${hex.substring(12, 16)}-${hex.substring(16, 20)}-${hex.substring(20)}';
}

typedef WordIdMigrationResult = ({
  int words,
  int historyRewritten,
  int historyBlocked,
});

class _WordLifetime {
  final int? firstHistoryId;
  int? lastHistoryId;
  String? uuid;

  _WordLifetime(this.firstHistoryId);

  bool contains(int historyId) =>
      (firstHistoryId == null || firstHistoryId! <= historyId) &&
      (lastHistoryId == null || lastHistoryId! >= historyId);
}

/// Migrate the app-owned database snapshot in a single transaction.
/// Only mappings already verified against this input may be supplied.
Future<WordIdMigrationResult> migrateLegacyWordIds(
  Database database, {
  Map<String, String> verifiedReleaseIds = const {},
  String Function() generate = generateWordUuid,
}) {
  return database.transaction((tx) async {
    final wordRows = await tx.query('WORD_TABLE', columns: ['id']);
    final legacyIds = wordRows.map((row) => row['id'] as String).toSet();
    if (await hasWordUuidMigration(tx)) {
      if (!legacyIds.every(_uuidV4.hasMatch)) {
        throw StateError('이관 기록과 단어 PK가 일치하지 않습니다.');
      }
      await _ensureUuidConstraints(tx);
      return (words: 0, historyRewritten: 0, historyBlocked: 0);
    }
    if (legacyIds.any(_uuidV4.hasMatch)) {
      throw StateError('이관 기록이 없는 UUID 또는 혼합 DB입니다.');
    }
    if (verifiedReleaseIds.keys.any((id) => !legacyIds.contains(id)) ||
        !verifiedReleaseIds.values.every(_uuidV4.hasMatch) ||
        verifiedReleaseIds.values.toSet().length != verifiedReleaseIds.length) {
      throw StateError('검증된 배포 UUID 대응이 유효하지 않습니다.');
    }

    await tx.execute('PRAGMA defer_foreign_keys = ON');
    await tx.execute('''
      CREATE TABLE LEGACY_WORD_ID_MAP (
        word_uuid TEXT NOT NULL PRIMARY KEY,
        legacy_word_id TEXT NOT NULL,
        first_history_id INTEGER,
        last_history_id INTEGER,
        was_live INTEGER NOT NULL CHECK (was_live IN (0, 1)),
        reused_release_uuid INTEGER NOT NULL CHECK (reused_release_uuid IN (0, 1))
      )
    ''');
    await tx.execute('''
      CREATE UNIQUE INDEX idx_legacy_word_id_map_live
      ON LEGACY_WORD_ID_MAP(legacy_word_id) WHERE was_live = 1
    ''');
    await tx.execute(
      'ALTER TABLE CHANGE_HISTORY ADD COLUMN undo_block_reason TEXT',
    );

    final history = await tx.query('CHANGE_HISTORY', orderBy: 'id');
    final wordEvents = <String, List<Map<String, Object?>>>{};
    for (final row in history) {
      if (row['entity_type'] == 'word' && row['undone_at'] == null) {
        (wordEvents[row['entity_id'] as String] ??= []).add(row);
      }
    }

    final reserved = verifiedReleaseIds.values.toSet();
    String allocate() {
      for (var attempt = 0; attempt < 8; attempt++) {
        final id = generate();
        if (!_uuidV4.hasMatch(id)) {
          throw StateError('생성된 단어 ID가 UUIDv4 형식이 아닙니다.');
        }
        if (reserved.add(id)) return id;
      }
      throw StateError('단어 UUID 충돌을 해결할 수 없습니다.');
    }

    final byLegacyId = <String, List<_WordLifetime>>{};
    final liveIds = <String, String>{};
    final batch = tx.batch();
    for (final legacy in {...legacyIds, ...wordEvents.keys}) {
      final events = wordEvents[legacy] ?? const [];
      final isLive = legacyIds.contains(legacy);
      final lifetimes = _deriveLifetimes(events, isLive);
      if (lifetimes != null) {
        byLegacyId[legacy] = lifetimes;
      }
      final mapEntries =
          lifetimes ?? (isLive ? [_WordLifetime(null)] : <_WordLifetime>[]);
      for (final lifetime in mapEntries) {
        final live = isLive && lifetime.lastHistoryId == null;
        final reused = live ? verifiedReleaseIds[legacy] : null;
        final uuid = reused ?? allocate();
        lifetime.uuid = uuid;
        if (live) liveIds[legacy] = uuid;
        batch.insert('LEGACY_WORD_ID_MAP', {
          'word_uuid': uuid,
          'legacy_word_id': legacy,
          'first_history_id': lifetime.firstHistoryId,
          'last_history_id': lifetime.lastHistoryId,
          'was_live': live ? 1 : 0,
          'reused_release_uuid': reused == null ? 0 : 1,
        });
      }
    }

    for (final entry in liveIds.entries) {
      batch.update(
        'WORD_TABLE',
        {'id': entry.value},
        where: 'id = ?',
        whereArgs: [entry.key],
      );
      for (final table in ['word_expression_set', 'word_meaning_set']) {
        batch.update(
          table,
          {'word_id': entry.value},
          where: 'word_id = ?',
          whereArgs: [entry.key],
        );
      }
    }
    for (final row in await tx.query('WORD_RELATION')) {
      final remapped = _relationReferences(row, (id) => liveIds[id]);
      if (remapped == null) throw StateError('관계 끝점의 단어 UUID가 없습니다.');
      batch.update(
        'WORD_RELATION',
        remapped,
        where: 'id = ?',
        whereArgs: [row['id']],
      );
    }

    var rewritten = 0;
    var blocked = 0;
    for (final row in history) {
      final historyId = row['id'] as int;
      String? resolve(String legacy) {
        final intervals = byLegacyId[legacy];
        if (intervals == null) return null;
        for (final interval in intervals) {
          if (interval.contains(historyId)) return interval.uuid;
        }
        return null;
      }

      if (row['undone_at'] != null) continue;
      final converted = _historyReferences(row, resolve);
      if (converted == null) {
        blocked++;
        batch.update(
          'CHANGE_HISTORY',
          {'undo_block_reason': '기존 이력에서 단어의 생성·삭제 당시 참조를 확정할 수 없습니다.'},
          where: 'id = ?',
          whereArgs: [historyId],
        );
      } else {
        rewritten++;
        batch.update(
          'CHANGE_HISTORY',
          converted,
          where: 'id = ?',
          whereArgs: [historyId],
        );
      }
    }

    await batch.commit(noResult: true);
    await _ensureUuidConstraints(tx);
    if ((await tx.rawQuery('PRAGMA foreign_key_check')).isNotEmpty) {
      throw StateError('단어 UUID 이관 이후 외래 키 오류가 있습니다.');
    }
    return (
      words: liveIds.length,
      historyRewritten: rewritten,
      historyBlocked: blocked,
    );
  });
}

Future<void> _ensureUuidConstraints(Transaction tx) async {
  await tx.execute('''
    CREATE INDEX IF NOT EXISTS idx_change_history_word_uuid
    ON CHANGE_HISTORY(entity_id) WHERE entity_type = 'word'
  ''');
  for (final event in ['INSERT', 'UPDATE OF id']) {
    final name = event == 'INSERT' ? 'insert' : 'update';
    await tx.execute('''
      CREATE TRIGGER IF NOT EXISTS validate_word_uuid_$name
      BEFORE $event ON WORD_TABLE
      WHEN NEW.id IS NULL OR length(NEW.id) <> 36
        OR substr(NEW.id, 9, 1) <> '-'
        OR substr(NEW.id, 14, 1) <> '-'
        OR substr(NEW.id, 19, 1) <> '-'
        OR substr(NEW.id, 24, 1) <> '-'
        OR length(replace(NEW.id, '-', '')) <> 32
        OR replace(NEW.id, '-', '') GLOB '*[^0-9a-f]*'
        OR substr(NEW.id, 15, 1) <> '4'
        OR substr(NEW.id, 20, 1) NOT IN ('8', '9', 'a', 'b')
      BEGIN
        SELECT RAISE(ABORT, 'word ID must be a UUIDv4');
      END
    ''');
  }
}

List<_WordLifetime>? _deriveLifetimes(
  List<Map<String, Object?>> events,
  bool isLive,
) {
  if (events.isEmpty) return isLive ? [_WordLifetime(null)] : [];
  final intervals = <_WordLifetime>[];
  _WordLifetime? active;
  if (events.first['action_type'] != 'create') {
    active = _WordLifetime(null);
    intervals.add(active);
  }
  for (final event in events) {
    final id = event['id'] as int;
    switch (event['action_type']) {
      case 'create':
        if (active != null) return null;
        active = _WordLifetime(id);
        intervals.add(active);
      case 'update':
        if (active == null) return null;
      case 'delete':
        if (active == null) return null;
        active.lastHistoryId = id;
        active = null;
      default:
        return null;
    }
  }
  return (active != null) == isLive ? intervals : null;
}

Map<String, Object?>? _relationReferences(
  Map<String, Object?> row,
  String? Function(String) resolve,
) {
  final oldFirst = row['word_id_1'];
  final oldSecond = row['word_id_2'];
  if (oldFirst is! String || oldSecond is! String) return null;
  final first = resolve(oldFirst);
  final second = resolve(oldSecond);
  if (first == null || second == null || first == second) return null;
  final reverse = first.compareTo(second) > 0;
  final direction = row['direction_code'];
  return {
    'word_id_1': reverse ? second : first,
    'word_id_2': reverse ? first : second,
    if (row.containsKey('direction_code'))
      'direction_code': switch ((reverse, direction)) {
        (true, 'w1_to_w2') => 'w2_to_w1',
        (true, 'w2_to_w1') => 'w1_to_w2',
        _ => direction,
      },
  };
}

Map<String, Object?>? _historyReferences(
  Map<String, Object?> row,
  String? Function(String) resolve,
) {
  final word = row['entity_type'] == 'word';
  if (!word && row['entity_type'] != 'relation') return null;
  final legacy = row['entity_id'] as String;
  final wordUuid = word ? resolve(legacy) : null;
  if (word && wordUuid == null) return null;
  final action = row['action_type'];
  if ((action != 'create' && action != 'update' && action != 'delete') ||
      (action != 'create' && row['before_json'] == null) ||
      (action != 'delete' && row['after_json'] == null)) {
    return null;
  }
  final result = <String, Object?>{if (word) 'entity_id': wordUuid};
  try {
    for (final key in ['before_json', 'after_json']) {
      final raw = row[key];
      if (raw == null) continue;
      final decoded = jsonDecode(raw as String);
      if (decoded is! Map<String, dynamic>) return null;
      if (word) {
        if (decoded['id'] != legacy) return null;
        decoded['id'] = wordUuid;
        for (final field in [
          '_normalized_expression_rows',
          '_normalized_meaning_rows',
        ]) {
          final rows = decoded[field];
          if (rows is! List) continue;
          for (final entry in rows) {
            if (entry is! Map<String, dynamic>) return null;
            if (!entry.containsKey('word_id')) continue;
            if (entry['word_id'] != legacy) return null;
            entry['word_id'] = wordUuid;
          }
        }
      } else {
        if (decoded['id'].toString() != legacy) return null;
        final refs = _relationReferences(decoded, resolve);
        if (refs == null) return null;
        decoded.addAll(refs);
      }
      result[key] = jsonEncode(decoded);
    }
  } on FormatException {
    return null;
  }
  if (!result.containsKey('before_json') && !result.containsKey('after_json')) {
    return null;
  }
  return result;
}
