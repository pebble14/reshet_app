import 'dart:convert';
import 'package:sqflite_common/sqlite_api.dart';
import '../data/models/alignment.dart';
import 'alignment_schema.dart';
import 'approved_content_sha256.dart';
import 'translation_schema.dart';
import 'word_id_migration.dart';

typedef _Row = Map<String, Object?>;

// 개정과 하위 행을 하나의 저장 단위로 검증한다. 본문 파일 없이도 백업을 검사할 수 있다.
class AlignmentStore {
  final Database db;
  const AlignmentStore(this.db);
  static String _digest(AlignmentRevision r) {
    final d = r.data;
    return ApprovedContentSha256.bytes(
      utf8.encode(
        jsonEncode([
          r.id,
          r.number,
          r.created.toUtc().toIso8601String(),
          r.action.name,
          r.restoredFrom,
          r.change,
          d.kind.name,
          d.absenceVersion,
          d.reason,
          d.memo,
          d.leftEdition,
          d.rightEdition,
          d.left.length,
          for (final s in d.spans)
            [
              s.id.edition,
              s.id.book,
              s.id.chapter,
              s.id.verse,
              s.id.occurrence,
              s.version,
              s.parsing,
              s.start,
              s.end,
              s.length,
              s.reference,
              s.fingerprint,
            ],
          for (final e in d.edges) [e.left, e.right],
          r.decisions,
        ]),
      ),
    );
  }

  static int? _next(int? applied, AlignmentRevision rev) {
    if (rev.action.applies) return rev.number;
    if (rev.action.stops) return null;
    return applied;
  }

  static void _check(AlignmentRevision rev, List<AlignmentRevision> past) {
    final a = rev.action;
    rev.data.check();
    requireAlignment(rev.number == past.length + 1 && isWordUuid(rev.id));
    requireAlignment(
      !a.applies || rev.data.reason.trim().isNotEmpty,
      '확정할 때 판단 근거를 적어 주세요.',
    );
    requireAlignment(
      rev.decisions.isNotEmpty ==
          (a == AlignmentAction.prefer || a == AlignmentAction.keep),
    );
    requireAlignment(
      rev.decisions.every((v) => v.trim().isNotEmpty) &&
          rev.decisions.toSet().length == rev.decisions.length,
    );
    if (a.stops ||
        rev.decisions.isNotEmpty ||
        a == AlignmentAction.restore ||
        a.applies && past.isNotEmpty) {
      requireAlignment(rev.change.trim().isNotEmpty, '변경 또는 결정 이유를 적어 주세요.');
    }
    requireAlignment(
      (a == AlignmentAction.restore) == (rev.restoredFrom != null),
    );
    if (a.stops || a == AlignmentAction.restore) {
      final i = (rev.restoredFrom ?? past.length) - 1;
      requireAlignment(i >= 0 && i < past.length);
      final previous = past[i].data;
      requireAlignment(
        previous.sameAs(rev.data) &&
            previous.reason == rev.data.reason &&
            previous.memo == rev.data.memo,
      );
    }
    if (past.isNotEmpty && past.last.action == AlignmentAction.delete) {
      requireAlignment(a == AlignmentAction.restore, '삭제된 기록은 복구 후 편집하세요.');
    }
  }

  static Future<void> validate(DatabaseExecutor db) async {
    if (await AlignmentSchema.inspect(db) == null) return;
    for (final name in AlignmentSchema.columns.keys) {
      requireAlignment(
        (await db.rawQuery('PRAGMA foreign_key_check($name)')).isEmpty,
      );
    }
    await _read(db);
  }

  static Future<AlignmentIndex> _read(DatabaseExecutor db) async {
    final stamp = await AlignmentSchema.inspect(db);
    if (stamp == null) return const AlignmentIndex.empty();
    final histories = <AlignmentHistory>[];
    final byId = <String, List<_Row>>{};
    final revs = await db.query('ALIGNMENT_REVISION', orderBy: 'record,rev');
    requireAlignment(revs.length == stamp.generation);
    for (final row in revs) {
      (byId[row['record'] as String] ??= []).add(row);
    }
    Future<Map<(String, int), List<_Row>>> children(String name) async {
      final result = <(String, int), List<_Row>>{};
      for (final row in await db.query(
        'ALIGNMENT_$name',
        orderBy: name == 'RANGE' ? 'record,rev,side,pos' : 'record,rev,pos',
      )) {
        (result[(row['record'] as String, row['rev'] as int)] ??= []).add(row);
      }
      return result;
    }

    final ranges = await children('RANGE'),
        links = await children('LINK'),
        overrides = await children('OVERRIDE');
    for (final record in await db.query('ALIGNMENT_RECORD')) {
      final id = record['id'] as String;
      final history = <AlignmentRevision>[];
      int? applied;
      for (final row in byId.remove(id) ?? const <_Row>[]) {
        final n = row['rev'] as int, key = (id, n);
        final a = row['a'] as String, b = row['b'] as String;
        final left = <AlignmentSpan>[], right = <AlignmentSpan>[];
        for (final s in ranges.remove(key) ?? const <_Row>[]) {
          final side = s['side'];
          final list = side == 0 ? left : right;
          requireAlignment((side == 0 || side == 1) && s['pos'] == list.length);
          list.add((
            id: (
              edition: side == 0 ? a : b,
              book: s['book'] as String,
              chapter: s['chapter'] as String,
              verse: s['verse'] as String,
              occurrence: s['occurrence'] as int,
            ),
            version: s['version'] as String,
            parsing: s['parsing'] as String,
            start: s['first_token'] as int,
            end: s['end_token'] as int,
            length: s['units'] as int,
            reference: s['reference'] as String,
            fingerprint: s['fingerprint'] as String,
          ));
        }
        final edges = <AlignmentEdge>[];
        for (final e in links.remove(key) ?? const <_Row>[]) {
          requireAlignment(e['pos'] == edges.length);
          edges.add((left: e['a'] as int, right: e['b'] as int));
        }
        final decisions = <String>[];
        for (final o in overrides.remove(key) ?? const <_Row>[]) {
          requireAlignment(o['pos'] == decisions.length);
          decisions.add(o['rule'] as String);
        }
        final data = AlignmentData(
          leftEdition: a,
          rightEdition: b,
          absenceVersion: row['absence'] as String,
          kind: AlignmentKind.values.byName(row['kind'] as String),
          left: left,
          right: right,
          edges: edges,
          reason: row['reason'] as String,
          memo: row['memo'] as String,
        );
        final rev = AlignmentRevision(
          id,
          n,
          AlignmentAction.values.byName(row['action'] as String),
          data,
          DateTime.parse(row['created'] as String),
          row['changed'] as String,
          row['restored'] as int?,
          decisions,
        );
        _check(rev, history);
        requireAlignment(row['digest'] == _digest(rev));
        history.add(rev);
        applied = _next(applied, rev);
      }
      requireAlignment(
        history.isNotEmpty &&
            history.length == record['head'] &&
            record['applied'] == applied,
      );
      histories.add(AlignmentHistory(history, applied));
    }
    requireAlignment(
      byId.isEmpty && ranges.isEmpty && links.isEmpty && overrides.isEmpty,
    );
    final index = AlignmentIndex(stamp, histories);
    // 겹침 검사는 같은 판본 쌍과 원주소 안에서만 수행한다.
    final seen = <(SpanId, String), List<AlignmentSpan>>{};
    for (final r in index.active) {
      for (final s in r.data.spans) {
        final other = s.id.edition == r.data.leftEdition
            ? r.data.rightEdition
            : r.data.leftEdition;
        final items = seen[(s.id, other)] ??= [];
        requireAlignment(!items.any((t) => overlaps(s, t)), '확정된 장절 대응이 겹칩니다.');
        items.add(s);
      }
    }
    return index;
  }

  Future<AlignmentIndex> load() => db.transaction(_read);
  Future<String> append(
    AlignmentStamp expected,
    String? record,
    AlignmentData data,
    AlignmentAction action,
    String change, {
    int? restore,
    List<String> decisions = const [],
  }) => db.transaction((tx) async {
    TranslationSchema.checkWritable();
    final index = await _read(tx);
    requireAlignment(
      index.stamp == expected,
      '다른 저장이 먼저 끝났습니다. 목록을 다시 열어 주세요.',
    );
    if (index.stamp.set.isEmpty) await AlignmentSchema.create(tx);
    final id = record ?? generateWordUuid();
    final previous = index.find(id);
    requireAlignment(record == null || previous != null, '기존 기록을 찾지 못했습니다.');
    final n = (previous?.last.number ?? 0) + 1;
    final r = AlignmentRevision(
      id,
      n,
      action,
      data,
      DateTime.now().toUtc(),
      change,
      restore,
      decisions,
    );
    _check(r, previous?.revisions ?? []);
    if (action.applies) {
      requireAlignment(
        index.conflicts(data, id).isEmpty,
        '다른 확정 기록과 겹칩니다. 기존 기록을 수정하거나 사용 중단하세요.',
      );
    }
    final head = {'head': n, 'applied': _next(previous?.applied, r)};
    if (previous == null) {
      await tx.insert('ALIGNMENT_RECORD', {'id': id, ...head});
    } else {
      requireAlignment(
        await tx.update(
              'ALIGNMENT_RECORD',
              head,
              where: 'id=? AND head=?',
              whereArgs: [id, n - 1],
            ) ==
            1,
      );
    }
    final parent = {'record': id, 'rev': n};
    await tx.insert('ALIGNMENT_REVISION', {
      ...parent,
      'action': action.name,
      'kind': data.kind.name,
      'a': data.leftEdition,
      'b': data.rightEdition,
      'absence': data.absenceVersion,
      'reason': data.reason,
      'memo': data.memo,
      'changed': change,
      'created': r.created.toIso8601String(),
      'restored': restore,
      'digest': _digest(r),
    });
    for (final (side, list) in [data.left, data.right].indexed) {
      for (final (pos, s) in list.indexed) {
        await tx.insert('ALIGNMENT_RANGE', {
          ...parent,
          'side': side,
          'pos': pos,
          'book': s.id.book,
          'chapter': s.id.chapter,
          'verse': s.id.verse,
          'occurrence': s.id.occurrence,
          'version': s.version,
          'parsing': s.parsing,
          'first_token': s.start,
          'end_token': s.end,
          'units': s.length,
          'reference': s.reference,
          'fingerprint': s.fingerprint,
        });
      }
    }
    for (final (pos, e) in data.edges.indexed) {
      await tx.insert('ALIGNMENT_LINK', {
        ...parent,
        'pos': pos,
        'a': e.left,
        'b': e.right,
      });
    }
    for (final (pos, d) in decisions.indexed) {
      await tx.insert('ALIGNMENT_OVERRIDE', {...parent, 'pos': pos, 'rule': d});
    }
    await tx.execute('UPDATE ALIGNMENT_META SET generation=generation+1');
    TranslationSchema.checkWritable();
    return id;
  });
}
