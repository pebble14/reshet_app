import 'dart:convert';

import 'package:sqflite_common/sqlite_api.dart';

import '../domain/word/meaning_approval.dart';
import 'word_id_migration.dart';

/// 직접 승인은 현재 앱 트랜잭션 안에서만 기록한다. 기존 DB를 초기화하지 않는다.
class MeaningApprovalStore {
  static const _tables = {
    'RESEARCH_SOURCE',
    'RESEARCH_SUBJECT',
    'RESEARCH_DECISION',
    'RESEARCH_MEANING_SNAPSHOT',
    'RESEARCH_RELATION_SNAPSHOT',
  };

  static Future<bool> available(DatabaseExecutor db) async {
    final rows = await db.rawQuery(
      "SELECT name FROM sqlite_master WHERE type='table' AND name LIKE 'RESEARCH_%'",
    );
    final names = rows.map((r) => r['name']).toSet().intersection(_tables);
    if (names.isEmpty) return false;
    if (names.length != _tables.length) {
      throw StateError('승인 테이블이 불완전합니다. 백업을 확인하세요.');
    }
    final orphan = await db.rawQuery("""
      SELECT 1 FROM RESEARCH_DECISION d
      LEFT JOIN RESEARCH_SUBJECT s ON s.id=d.subject_id
      LEFT JOIN RESEARCH_SOURCE r ON r.id=d.source_id
      WHERE s.id IS NULL OR r.id IS NULL LIMIT 1
    """);
    if (orphan.isNotEmpty) throw StateError('승인 출처 또는 대상이 누락되었습니다.');
    return true;
  }

  static Future<int?> importedThrough(DatabaseExecutor db) async {
    if (!await available(db)) return null;
    final last =
        (await db.rawQuery("""
      SELECT max(d.history_id) AS cutoff FROM RESEARCH_DECISION d
      JOIN RESEARCH_SOURCE src ON src.id=d.source_id WHERE src.source_type='batch'
    """)).single['cutoff']
            as int?;
    if (last == null) throw StateError('승인 이력 이전을 확인해 주세요.');
    return last;
  }

  static Future<MeaningApproval> read(
    DatabaseExecutor db,
    String wordId,
  ) async {
    final word = (await db.query(
      'WORD_TABLE',
      columns: ['스트롱넘버'],
      where: 'id=?',
      whereArgs: [wordId],
    )).single;
    final current = await values(db, wordId);
    final rows = await db.rawQuery(
      "$historyQuery AND s.word_id=? ORDER BY d.revision,m.seq",
      [wordId],
    );
    return fromRows(wordId, word['스트롱넘버'] as String?, current, rows);
  }

  static const historyQuery = """
      SELECT s.word_id, s.id AS subject, d.id,d.revision,d.previous_decision_id,d.decision_type,
             d.decided_at,d.reason,d.reopen_condition,d.operation_json,
             src.source_type,src.batch_id,src.verification_level,src.document_id,
             m.seq,m.meaning
      FROM RESEARCH_SUBJECT s
      LEFT JOIN RESEARCH_DECISION d ON s.id=d.subject_id
      LEFT JOIN RESEARCH_SOURCE src ON d.source_id=src.id
      LEFT JOIN RESEARCH_MEANING_SNAPSHOT m ON d.id=m.decision_id
      WHERE s.subject_type='meaning'
    """;

  static MeaningApproval fromRows(
    String wordId,
    String? strong,
    List<MeaningValue> current,
    List<Map<String, Object?>> rows,
  ) {
    final history = <MeaningDecision>[];
    final stack = <MeaningDecision>[];
    for (int i = 0; i < rows.length;) {
      final row = rows[i];
      final id = row['id'] as String;
      if (row['revision'] != history.length + 1 ||
          row['previous_decision_id'] != history.lastOrNull?.id) {
        throw StateError('승인 이력 순서 오류');
      }
      final action = MeaningAction.values.singleWhere(
        (a) => a.code == row['decision_type'],
      );
      final snapshot = <MeaningValue>[];
      do {
        final part = rows[i++];
        if (part['seq'] != null) {
          snapshot.add((
            seq: part['seq'] as int,
            text: part['meaning'] as String,
          ));
        }
      } while (i < rows.length && rows[i]['id'] == id);
      final payload =
          jsonDecode(row['operation_json'] as String) as Map<String, dynamic>;
      if (row['source_type'] == 'direct' && payload['word_id'] != wordId) {
        throw StateError('승인 대상 오류');
      }
      if (action == MeaningAction.hold &&
          (row['reason'] as String?)?.trim().isNotEmpty != true) {
        throw StateError('보류 사유 누락');
      }
      if (action == MeaningAction.approve) {
        final raw = (payload['meanings'] ?? payload['after']) as List;
        if (snapshot.isEmpty ||
            raw.length != snapshot.length ||
            !snapshot.indexed.every(
              (e) =>
                  raw[e.$1]['seq'] == e.$2.seq &&
                  raw[e.$1]['meaning'] == e.$2.text,
            )) {
          throw StateError('승인 당시 의미 기록이 일치하지 않습니다.');
        }
      }
      final source = switch (row['source_type']) {
        'direct' => '앱 직접 판단',
        'batch' => '기존 연구 승인',
        'hold_ledger' => '기존 보류 원장',
        _ => throw StateError('승인 출처 누락'),
      };
      final decision = MeaningDecision(
        id: id,
        action: action,
        source: source,
        direct: row['source_type'] == 'direct',
        date: row['decided_at'] as String?,
        reason: row['reason'] as String?,
        reopen: row['reopen_condition'] as String?,
        values: List.unmodifiable(snapshot),
        evidence: switch (row['source_type']) {
          'batch' =>
            '${row['verification_level'] == 'original_hash_matched' ? '원본 해시 확인' : '승인 명세 확인'} · ${row['batch_id']}',
          'hold_ledger' => '원장 개정 ${row['document_id']}',
          _ => null,
        },
        undoTarget: payload['undo_target'] as String?,
      );
      if (action == MeaningAction.undo) {
        if (stack.isEmpty || stack.removeLast().id != decision.undoTarget) {
          throw StateError('승인 취소 연결 오류');
        }
      } else {
        stack.add(decision);
      }
      history.add(decision);
    }
    return MeaningApproval(
      wordId: wordId,
      strong: strong,
      current: List.unmodifiable(current),
      history: List.unmodifiable(history),
      active: stack.lastOrNull,
    );
  }

  static Future<List<MeaningValue>> values(
    DatabaseExecutor db,
    String wordId,
  ) async {
    final rows = await db.query(
      'word_meaning_set',
      columns: ['seq', 'meaning'],
      where: 'word_id=?',
      whereArgs: [wordId],
      orderBy: 'seq',
    );
    return [
      for (final r in rows)
        (seq: r['seq'] as int, text: r['meaning'] as String),
    ];
  }

  static Future<MeaningApproval> check(
    Transaction txn,
    String wordId,
    MeaningRequest request,
  ) async {
    if (!await available(txn)) throw StateError('승인 자료가 없습니다.');
    final state = await read(txn, wordId);
    if (!state.matches(request.expected)) {
      throw StateError('의미 또는 판단이 변경되었습니다. 다시 확인하세요.');
    }
    return state;
  }

  static Future<void> decide(
    Transaction txn,
    MeaningApproval state,
    MeaningRequest request,
    String group,
  ) async {
    final action = request.action;
    final status = state.status;
    final reason = request.reason?.trim() ?? '';
    final reopen = request.reopen?.trim() ?? '';
    final valid = switch (action) {
      MeaningAction.approve =>
        status != MeaningStatus.approved &&
            state.current.isNotEmpty &&
            state.current.every((v) => v.text.trim().isNotEmpty),
      MeaningAction.revoke =>
        status == MeaningStatus.approved || status == MeaningStatus.review,
      MeaningAction.hold => reason.isNotEmpty,
      MeaningAction.resume => status == MeaningStatus.held,
      MeaningAction.undo => false,
    };
    if (!valid) throw StateError('현재 상태에서 요청한 판단을 저장할 수 없습니다.');
    final event = generateWordUuid();
    final row = await txn.insert('CHANGE_HISTORY', {
      'group_id': group,
      'entity_type': 'meaning_decision',
      'entity_id': state.wordId,
      'action_type': 'create',
      'after_json': jsonEncode({'id': event}),
      'created_at': DateTime.now().toIso8601String(),
    });
    await _append(
      txn,
      state,
      action,
      event,
      group,
      row,
      reason.isEmpty ? null : reason,
      action == MeaningAction.hold && reopen.isNotEmpty ? reopen : null,
    );
  }

  static Future<void> undo(
    Transaction txn,
    String wordId,
    String event,
    String group,
    int row,
  ) async {
    final state = await read(txn, wordId);
    if (state.active?.id != event) throw StateError('최근 승인 기록이 변경되었습니다.');
    await _append(
      txn,
      state,
      MeaningAction.undo,
      generateWordUuid(),
      group,
      row,
      null,
      null,
    );
  }

  static Future<void> _append(
    Transaction txn,
    MeaningApproval state,
    MeaningAction action,
    String event,
    String group,
    int row,
    String? reason,
    String? reopen,
  ) async {
    final now = DateTime.now().toIso8601String();
    final word = state.wordId;
    final source = generateWordUuid();
    final String subject;
    if (state.history.isEmpty) {
      subject = generateWordUuid();
      await txn.insert('RESEARCH_SUBJECT', {
        'id': subject,
        'subject_type': 'meaning',
        'subject_key': 'meaning:$word',
        'word_id': word,
        'strong_number': state.strong,
        'created_at': now,
      });
    } else {
      subject =
          (await txn.query(
                'RESEARCH_DECISION',
                columns: ['subject_id'],
                where: 'id=?',
                whereArgs: [state.history.last.id],
              )).single['subject_id']
              as String;
    }
    await txn.insert('RESEARCH_SOURCE', {
      'id': source,
      'source_type': 'direct',
      'verification_level': 'direct',
      'import_key': 'direct:$source',
      'imported_at': now,
      'payload_json': jsonEncode({'word_id': word, 'strong': state.strong}),
    });
    final payload = {
      'word_id': word,
      'strong': state.strong,
      if (action == MeaningAction.approve)
        'meanings': [
          for (final v in state.current) {'seq': v.seq, 'meaning': v.text},
        ],
      if (action == MeaningAction.undo) 'undo_target': state.active!.id,
    };
    await txn.insert('RESEARCH_DECISION', {
      'id': event,
      'subject_id': subject,
      'revision': state.history.length + 1,
      'decision_type': action.code,
      'previous_decision_id': state.history.lastOrNull?.id,
      'source_id': source,
      'decision_group_id': group,
      'change_group_id': group,
      'history_id': row,
      'reason': reason,
      'reopen_condition': reopen,
      'decided_at': now,
      'recorded_at': now,
      'operation': 'direct_${action.code}',
      'operation_json': jsonEncode(payload),
    });
    if (action == MeaningAction.approve) {
      for (final value in state.current) {
        await txn.insert('RESEARCH_MEANING_SNAPSHOT', {
          'decision_id': event,
          'seq': value.seq,
          'meaning': value.text,
        });
      }
    }
  }
}
