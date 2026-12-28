import 'package:sqflite_common/sqlite_api.dart';
import '../data/models/translation.dart';
import '../data/models/translation_export.dart';
import '../data/models/translation_progress.dart';
import 'translation_schema.dart';
import 'word_id_migration.dart';

class TranslationStore {
  final Database db;
  const TranslationStore(this.db);
  static void _check(bool ok) {
    if (!ok) throw StateError('번역 개정, 범위 또는 근거의 일관성이 맞지 않습니다.');
  }

  static void _checkText(TranslationText text, String book) {
    _check(
      text.book == book &&
          text.evidence.every((e) => e.wordId == null || isWordUuid(e.wordId!)),
    );
  }

  static void _checkSelection(TranslationText text, int cursor, int anchor) {
    _check(
      cursor >= 0 &&
          anchor >= 0 &&
          cursor <= text.body.length &&
          anchor <= text.body.length,
    );
  }

  Future<TranslationState> write(
    String unit,
    int generation,
    TranslationText text, {
    TranslationStatus? status,
    int cursor = 0,
    int anchor = 0,
    int? restore,
  }) => db.transaction((tx) async {
    TranslationSchema.checkWritable();
    await TranslationSchema.ensure(tx);
    _check(isWordUuid(unit));
    final now = DateTime.now().toUtc().toIso8601String();
    final rows = await tx.query(
      'TRANSLATION_UNIT',
      where: 'id=?',
      whereArgs: [unit],
    );
    if ((rows.isEmpty ? 0 : rows.single['generation']) != generation) {
      throw StateError('다른 저장이 먼저 완료됐습니다. 최신 내용을 다시 확인하세요.');
    }
    if (rows.isEmpty) {
      await tx.rawInsert(
        'INSERT INTO TRANSLATION_UNIT(id,book,generation,created,updated) VALUES(?,?,0,?,?)',
        [unit, text.book, now, now],
      );
    }
    final book = rows.isEmpty ? text.book : rows.single['book'] as String;
    int head = rows.isEmpty ? 0 : rows.single['head'] as int;
    int? confirmed = rows.isEmpty ? null : rows.single['confirmed'] as int?;
    if (restore != null) {
      _check(
        status == TranslationStatus.draft && restore > 0 && restore <= head,
      );
      if ((await tx.query(
        'TRANSLATION_DRAFT',
        where: 'unit=?',
        whereArgs: [unit],
      )).isNotEmpty) {
        throw StateError('현재 초안을 먼저 직접 저장하세요.');
      }
      text = (await _revision(tx, unit, restore)).text;
    }
    _checkText(text, book);
    if (status == null) {
      _checkSelection(text, cursor, anchor);
      await tx.rawInsert(
        'INSERT OR REPLACE INTO TRANSLATION_DRAFT VALUES(?,?,?,?,?,?,?)',
        [
          unit,
          head,
          generation + 1,
          TranslationCodec.draft(text),
          cursor,
          anchor,
          now,
        ],
      );
    } else {
      if (status != TranslationStatus.draft && text.body.trim().isEmpty) {
        throw ArgumentError('빈 번역은 검토하거나 확정할 수 없습니다.');
      }
      head++;
      if (status == TranslationStatus.confirmed) confirmed = head;
      await tx.rawInsert(
        'INSERT INTO TRANSLATION_REVISION VALUES(?,?,?,?,?,?,?,?,?,?,?)',
        [
          unit,
          head,
          generateWordUuid(),
          status.name,
          text.body,
          text.reason,
          text.question,
          now,
          restore,
          text.ranges.length,
          text.evidence.length,
        ],
      );
      for (final (i, r) in text.ranges.indexed) {
        await tx.rawInsert(
          'INSERT INTO TRANSLATION_RANGE VALUES(?,?,?,?,?,?,?,?)',
          [
            unit,
            head,
            i,
            r.edition,
            r.book,
            r.chapter,
            r.verse,
            TranslationCodec.range(r),
          ],
        );
      }
      for (final (i, e) in text.evidence.indexed) {
        await tx.rawInsert(
          'INSERT INTO TRANSLATION_EVIDENCE VALUES(?,?,?,?,?)',
          [unit, head, i, e.wordId, TranslationCodec.evidence(e)],
        );
      }
      await tx.delete('TRANSLATION_DRAFT', where: 'unit=?', whereArgs: [unit]);
    }
    await tx.rawUpdate(
      'UPDATE TRANSLATION_UNIT SET head=?, confirmed=?, generation=generation+1, updated=? WHERE id=?',
      [head, confirmed, now, unit],
    );
    await tx.execute('UPDATE TRANSLATION_META SET generation=generation+1');
    return _read(tx, unit);
  });

  static Future<TranslationRevision> _revision(
    DatabaseExecutor db,
    String unit,
    int seq,
  ) async {
    final args = [unit, seq];
    final row = (await db.query(
      'TRANSLATION_REVISION',
      where: 'unit=? AND seq=?',
      whereArgs: args,
    )).single;
    final ranges = <TranslationRange>[];
    final evidence = <TranslationEvidence>[];
    for (final r in await db.query(
      'TRANSLATION_RANGE',
      where: 'unit=? AND rev=?',
      whereArgs: args,
      orderBy: 'position',
    )) {
      final v = TranslationCodec.readRange(r['payload'] as String);
      _check(
        r['position'] == ranges.length &&
            v.edition == r['edition'] &&
            v.book == r['book'] &&
            v.chapter == r['chapter'] &&
            v.verse == r['verse'],
      );
      ranges.add(v);
    }
    for (final e in await db.query(
      'TRANSLATION_EVIDENCE',
      where: 'unit=? AND rev=?',
      whereArgs: args,
      orderBy: 'position',
    )) {
      final v = TranslationCodec.readEvidence(e['payload'] as String);
      _check(e['position'] == evidence.length && e['word_id'] == v.wordId);
      evidence.add(v);
    }
    final id = row['id'] as String;
    final from = row['restored_from'] as int?;
    _check(
      isWordUuid(id) &&
          (from == null || from > 0 && from < seq) &&
          row['range_count'] == ranges.length &&
          row['evidence_count'] == evidence.length,
    );
    final text = TranslationText(
      body: row['body'] as String,
      reason: row['reason'] as String,
      question: row['question'] as String,
      ranges: ranges,
      evidence: evidence,
    );
    final status = TranslationStatus.values.byName(row['status'] as String);
    _check(status == TranslationStatus.draft || text.body.trim().isNotEmpty);
    return (
      seq: seq,
      id: id,
      text: text,
      status: status,
      restoredFrom: from,
      saved: row['saved'] as String,
    );
  }

  static Future<TranslationState> _read(
    DatabaseExecutor db,
    String unit,
  ) async {
    final row = (await db.query(
      'TRANSLATION_UNIT',
      where: 'id=?',
      whereArgs: [unit],
    )).single;
    final head = row['head'] as int;
    final generation = row['generation'] as int;
    final drafts = await db.query(
      'TRANSLATION_DRAFT',
      where: 'unit=?',
      whereArgs: [unit],
    );
    final d = drafts.singleOrNull;
    final rev = d == null ? await _revision(db, unit, head) : null;
    if (d != null) _check(d['base'] == head && d['generation'] == generation);
    final text =
        rev?.text ?? TranslationCodec.readDraft(d!['payload'] as String);
    final cursor = d?['cursor'] as int? ?? 0,
        anchor = d?['anchor'] as int? ?? 0;
    _checkText(text, row['book'] as String);
    _checkSelection(text, cursor, anchor);
    return (
      unit: unit,
      generation: generation,
      head: head,
      confirmed: row['confirmed'] as int?,
      text: text,
      cursor: cursor,
      anchor: anchor,
      pending: d != null,
      status: rev?.status ?? TranslationStatus.draft,
    );
  }

  Future<TranslationState?> load(String unit) => db.transaction((tx) async {
    if (!await TranslationSchema.exists(tx) ||
        (await tx.query(
          'TRANSLATION_UNIT',
          where: 'id=?',
          whereArgs: [unit],
        )).isEmpty) {
      return null;
    }
    return _read(tx, unit);
  });
  Future<List<String>> units([String? book]) => db.transaction((tx) async {
    if (!await TranslationSchema.exists(tx)) return <String>[];
    return (await tx.query(
      'TRANSLATION_UNIT',
      columns: ['id'],
      where: book == null ? null : 'book=?',
      whereArgs: book == null ? null : [book],
      orderBy: 'updated DESC,id',
    )).map((r) => r['id'] as String).toList();
  });
  Future<List<TranslationRevision>> history(String unit) => db.transaction((
    tx,
  ) async {
    if (!await TranslationSchema.exists(tx)) return <TranslationRevision>[];
    final seqs = await tx.query(
      'TRANSLATION_REVISION',
      columns: ['seq'],
      where: 'unit=?',
      whereArgs: [unit],
      orderBy: 'seq DESC',
    );
    return [for (final r in seqs) await _revision(tx, unit, r['seq'] as int)];
  });

  // 두 버전 모두 같은 읽기 시점에서 고정해 미리보기와 파일이 달라지지 않게 한다.
  Future<List<ExportUnit>> exportUnits({String? book, String? unit}) =>
      db.transaction((tx) async {
        if (!await TranslationSchema.exists(tx)) return <ExportUnit>[];
        final result = <ExportUnit>[];
        final rows = await tx.query(
          'TRANSLATION_UNIT',
          columns: ['id'],
          where: unit != null
              ? 'id=?'
              : book != null
              ? 'book=?'
              : null,
          whereArgs: unit != null
              ? [unit]
              : book != null
              ? [book]
              : null,
          orderBy: 'created,id',
        );
        for (final row in rows) {
          final state = await _read(tx, row['id'] as String);
          final current = (
            text: state.text,
            status: state.status,
            seq: state.head,
            pending: state.pending,
          );
          ExportRevision? valid;
          final seq = state.confirmed;
          if (seq != null) {
            if (!state.pending && state.head == seq) {
              valid = current;
            } else {
              final rev = await _revision(tx, state.unit, seq);
              valid = (
                text: rev.text,
                status: rev.status,
                seq: rev.seq,
                pending: false,
              );
            }
            _check(
              valid.status == TranslationStatus.confirmed &&
                  valid.text.book == state.text.book,
            );
          }
          result.add((current: current, confirmed: valid));
        }
        return result;
      });

  // 최신 초안과 유효 확정본을 동일 시점의 자료로 집계한다.
  Future<List<TranslationProgress>> progress() => db.transaction((tx) async {
    if (!await TranslationSchema.exists(tx)) return <TranslationProgress>[];
    // 문단마다 과거 근거 전체를 읽지 않고 두 번의 조회로 필요한 범위만 가져온다.
    final books = <String, TranslationProgress>{};
    final ranges = <(String, int), List<TranslationRange>>{};
    for (final row in await tx.rawQuery('''
      SELECT r.unit,r.rev,r.payload FROM TRANSLATION_RANGE r
      JOIN TRANSLATION_UNIT u ON u.id=r.unit AND r.rev IN (u.head,u.confirmed)
    ''')) {
      final key = (row['unit'] as String, row['rev'] as int);
      (ranges[key] ??= []).add(
        TranslationCodec.readRange(row['payload'] as String),
      );
    }
    for (final row in await tx.rawQuery('''
      SELECT u.id,u.book,u.head,u.confirmed,u.generation,
             h.status,h.body,h.range_count,c.status AS valid_status,c.range_count AS valid_count,
             d.payload,d.base,d.generation AS draft_generation
      FROM TRANSLATION_UNIT u
      LEFT JOIN TRANSLATION_REVISION h ON h.unit=u.id AND h.seq=u.head
      LEFT JOIN TRANSLATION_REVISION c ON c.unit=u.id AND c.seq=u.confirmed
      LEFT JOIN TRANSLATION_DRAFT d ON d.unit=u.id
      ORDER BY u.book,u.id
    ''')) {
      final id = row['id'] as String, book = row['book'] as String;
      final head = row['head'] as int, seq = row['confirmed'] as int?;
      final payload = row['payload'] as String?;
      final draft = payload == null
          ? null
          : TranslationCodec.readDraft(payload);
      if (draft != null) {
        _check(
          draft.book == book &&
              row['base'] == head &&
              row['generation'] == row['draft_generation'],
        );
      }
      final status = draft != null
          ? TranslationStatus.draft
          : TranslationStatus.values.byName(row['status'] as String);
      List<TranslationRange> checked(int revision, Object? expected) {
        final result = ranges[(id, revision)];
        _check(
          result != null &&
              result.length == expected &&
              result.every((r) => r.book == book),
        );
        return result!;
      }

      final current = draft?.ranges ?? checked(head, row['range_count']);
      final body = draft?.body ?? (row['body'] as String);
      if (seq != null) {
        _check(row['valid_status'] == TranslationStatus.confirmed.name);
      }
      books
          .putIfAbsent(book, () => TranslationProgress(book))
          .add(
            status,
            body.trim().isEmpty ? const [] : current,
            seq == null ? null : checked(seq, row['valid_count']),
          );
    }
    return books.values.toList();
  });

  static Future<void> validate(DatabaseExecutor db) async {
    if (!await TranslationSchema.exists(db)) return;
    for (final t in TranslationSchema.definitions.keys) {
      _check((await db.rawQuery('PRAGMA foreign_key_check($t)')).isEmpty);
    }
    int total = 0;
    for (final row in await db.query('TRANSLATION_UNIT')) {
      final id = row['id'] as String;
      final state = await _read(db, id);
      _check(
        isWordUuid(id) &&
            state.head >= 0 &&
            state.generation >= state.head + (state.pending ? 1 : 0),
      );
      total += state.generation;
      final seqs = await db.query(
        'TRANSLATION_REVISION',
        columns: ['seq'],
        where: 'unit=?',
        whereArgs: [id],
        orderBy: 'seq',
      );
      _check(seqs.length == state.head);
      int? confirmed;
      for (final (i, s) in seqs.indexed) {
        _check(s['seq'] == i + 1);
        final rev = await _revision(db, id, i + 1);
        _checkText(rev.text, row['book'] as String);
        if (rev.status == TranslationStatus.confirmed) confirmed = i + 1;
      }
      _check(confirmed == state.confirmed);
    }
    _check((await db.query('TRANSLATION_META')).single['generation'] == total);
  }
}
