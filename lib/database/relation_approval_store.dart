import '../domain/word/approval_caption.dart';
import 'approval_caption_store.dart';
import 'dart:convert';
import 'package:sqflite_common/sqlite_api.dart';
import '../domain/word/relation_approval.dart';
import 'meaning_approval_store.dart';
import 'word_id_migration.dart';

class RelationApprovalStore {
  static RelationValue fromRow(
    Map<String, Object?> r, {
    bool snapshot = false,
  }) => RelationValue(
    id: r[snapshot ? 'relation_id' : 'id'] as int?,
    a: r['word_id_1'] as String,
    b: r['word_id_2'] as String,
    direction: r['direction_code'] as String,
    category: r['category_code'] as String?,
    type: r['relation_type'] as String?,
    status: r['status_code'] as String?,
    note: r['note'] as String?,
    source: r['source'] as String?,
    description: r['description'] as String?,
    group: r['relation_group_id'] as String?,
  );

  static Future<RelationApproval> current(DatabaseExecutor db, int id) async =>
      read(
        db,
        fromRow(
          (await db.query(
            'WORD_RELATION',
            where: 'id=?',
            whereArgs: [id],
          )).single,
        ),
      );

  static Future<RelationApproval> read(
    DatabaseExecutor db,
    RelationValue value, {
    bool missing = false,
  }) async {
    final names = await db.rawQuery(
      'SELECT id,스트롱넘버 FROM WORD_TABLE WHERE id IN (?,?)',
      [value.a, value.b],
    );
    String? strong(String id) =>
        names.where((r) => r['id'] == id).firstOrNull?['스트롱넘버'] as String?;
    if (value.a.compareTo(value.b) >= 0 || (!missing && names.length != 2)) {
      throw StateError('관계 대상 확인 필요');
    }
    final rows = await db.rawQuery(
      "$historyQuery WHERE s.subject_key=? ORDER BY d.revision",
      [value.key],
    );
    final captions = await ApprovalCaptionStore.load(
      db,
      ids: [
        for (final r in names)
          if ((r['스트롱넘버'] as String?)?.trim().isNotEmpty != true)
            r['id'] as String,
      ],
    );
    return fromRows(
      value,
      strong(value.a),
      strong(value.b),
      rows,
      missing: missing,
      captions: captions,
    );
  }

  static const historyQuery = """
 SELECT s.subject_key,d.id AS event,d.revision,d.previous_decision_id,d.decision_type,d.reason,d.reopen_condition,d.operation_json,d.decided_at,
 src.source_type,src.batch_id,src.verification_level,r.*
 FROM RESEARCH_SUBJECT s LEFT JOIN RESEARCH_DECISION d ON d.subject_id=s.id
 LEFT JOIN RESEARCH_SOURCE src ON src.id=d.source_id
 LEFT JOIN RESEARCH_RELATION_SNAPSHOT r ON r.decision_id=d.id
 """;

  static RelationApproval fromRows(
    RelationValue value,
    String? strongA,
    String? strongB,
    List<Map<String, Object?>> rows, {
    required Map<String, ApprovalCaption> captions,
    bool missing = false,
  }) {
    final history = <RelationDecision>[], stack = <RelationDecision>[];
    for (final row in rows) {
      final action = RelationAction.values.singleWhere(
        (e) => e.code == row['decision_type'],
      );
      final v = fromRow(row, snapshot: true);
      if (v.key != value.key ||
          row['revision'] != history.length + 1 ||
          row['previous_decision_id'] != history.lastOrNull?.id) {
        throw StateError('관계 이력 연결 오류');
      }
      final direct = row['source_type'] == 'direct';
      final payload = jsonDecode(row['operation_json'] as String) as Map;
      if (direct &&
          (payload['key'] != value.key ||
              jsonEncode(payload['value']) != jsonEncode(v.fields) ||
              (action.needsReason &&
                  (row['reason'] as String?)?.trim().isNotEmpty != true))) {
        throw StateError('판단 기록 불일치');
      }
      final item = RelationDecision(
        row['event'] as String,
        action,
        v,
        direct
            ? '앱 직접 판단'
            : '기존 연구 · ${row['batch_id']} · ${row['verification_level'] == 'original_hash_matched' ? '원본 해시 확인' : '명세 확인'}',
        row['decided_at'] as String?,
        row['reason'] as String?,
        row['reopen_condition'] as String?,
      );
      if (action == RelationAction.undo) {
        if (stack.isEmpty || stack.removeLast().id != payload['undo_target']) {
          throw StateError('관계 판단 취소 연결 오류');
        }
      } else {
        stack.add(item);
      }
      history.add(item);
    }
    return RelationApproval(
      value,
      strongA,
      strongB,
      List.unmodifiable(history),
      stack.lastOrNull,
      !missing && value.id != null,
      captionA: captions[value.a],
      captionB: captions[value.b],
    );
  }

  static Future<List<RelationApproval>> forWord(
    DatabaseExecutor db,
    String id,
  ) async {
    final rows = await db.rawQuery(
      """
 SELECT r.*, w.id AS live FROM RESEARCH_SUBJECT s
 JOIN RESEARCH_DECISION d ON d.subject_id=s.id
 JOIN RESEARCH_RELATION_SNAPSHOT r ON r.decision_id=d.id
 LEFT JOIN WORD_RELATION w ON w.id=s.relation_id AND w.word_id_1=s.word_id_1 AND w.word_id_2=s.word_id_2
 WHERE (s.word_id_1=? OR s.word_id_2=?) AND d.revision=(SELECT max(revision) FROM RESEARCH_DECISION WHERE subject_id=s.id)
 ORDER BY d.recorded_at DESC
 """,
      [id, id],
    );
    return [
      for (final r in rows)
        if (r['live'] == null)
          await read(db, fromRow(r, snapshot: true), missing: true)
        else
          await current(db, r['live'] as int),
    ];
  }

  static Future<void> guardCandidate(
    Transaction db,
    RelationValue v, {
    RelationApproval? expected,
  }) async {
    if (!await MeaningApprovalStore.available(db)) {
      if (expected != null) throw StateError('승인 자료가 없습니다.');
      return;
    }
    final prior = await read(db, v);
    if (expected != null && !prior.matches(expected)) {
      throw StateError('후보가 변경되었습니다.');
    }
    if (prior.blocked) {
      throw StateError('과거 ${prior.label} 기록이 있습니다. 관계 판단 이력에서 연구를 재개하세요.');
    }
  }

  static Future<RelationApproval> check(
    Transaction db,
    int id,
    RelationApproval expected,
  ) async {
    if (!await MeaningApprovalStore.available(db)) {
      throw StateError('승인 자료가 없습니다.');
    }
    final state = await current(db, id);
    if (!state.matches(expected)) {
      throw StateError('관계 또는 판단이 변경되었습니다. 다시 확인하세요.');
    }
    return state;
  }

  static Future<void> decide(
    Transaction db,
    RelationRequest request,
    String group,
  ) async {
    final expected = request.expected, v = expected.value;
    final action = request.action;
    if (!await MeaningApprovalStore.available(db)) {
      throw StateError('승인 자료가 없습니다.');
    }
    if (v.id == null) {
      if (!expected.matches(await read(db, v))) {
        throw StateError('후보 판단이 변경되었습니다.');
      }
      if ((await db.rawQuery(
        "SELECT id FROM WORD_RELATION WHERE word_id_1=? AND word_id_2=? AND coalesce(relation_type,'')=coalesce(?,'') AND direction_code=?",
        [v.a, v.b, v.type, v.direction],
      )).isNotEmpty) {
        throw StateError('동일 관계가 이미 존재합니다.');
      }
    } else {
      await check(db, v.id!, expected);
    }
    final valid = switch (action) {
      RelationAction.approve => expected.exists && !expected.approved,
      RelationAction.revoke =>
        expected.exists && expected.active?.action == RelationAction.approve,
      RelationAction.hold => expected.active?.action != RelationAction.hold,
      RelationAction.resume => expected.blocked,
      RelationAction.reject =>
        v.id == null && expected.active?.action != RelationAction.reject,
      RelationAction.delete => expected.exists,
      RelationAction.undo => false,
    };
    final reason = request.reason?.trim() ?? '';
    if (!valid || (action.needsReason && reason.isEmpty)) {
      throw StateError('판단 상태와 필수 사유를 확인하세요.');
    }
    final event = generateWordUuid();
    final row = await db.insert('CHANGE_HISTORY', {
      'group_id': group,
      'entity_type': 'relation_decision',
      'entity_id': v.key,
      'action_type': 'create',
      'after_json': jsonEncode({'id': event}),
      'created_at': DateTime.now().toIso8601String(),
    });
    await _append(
      db,
      expected,
      action,
      event,
      group,
      row,
      reason.isEmpty ? null : reason,
      action == RelationAction.hold ? request.reopen?.trim() : null,
    );
  }

  static Future<void> undo(
    Transaction db,
    String key,
    String event,
    String group,
    int row,
  ) async {
    final snapshot = (await db.query(
      'RESEARCH_RELATION_SNAPSHOT',
      where: 'decision_id=?',
      whereArgs: [event],
    )).single;
    final v = fromRow(snapshot, snapshot: true);
    final state = await read(db, v, missing: snapshot['relation_exists'] == 0);
    if (v.key != key || state.active?.id != event) {
      throw StateError('최근 관계 판단이 변경되었습니다.');
    }
    await _append(
      db,
      state,
      RelationAction.undo,
      generateWordUuid(),
      group,
      row,
      null,
      null,
    );
  }

  static Future<void> _append(
    Transaction db,
    RelationApproval state,
    RelationAction action,
    String event,
    String group,
    int row,
    String? reason,
    String? reopen,
  ) async {
    final v = state.value,
        now = DateTime.now().toIso8601String(),
        source = generateWordUuid();
    final String subject;
    if (state.history.isEmpty) {
      subject = generateWordUuid();
      await db.insert('RESEARCH_SUBJECT', {
        'id': subject,
        'subject_type': v.id == null ? 'relation_candidate' : 'relation',
        'subject_key': v.key,
        'word_id_1': v.a,
        'word_id_2': v.b,
        'relation_id': v.id,
        'created_at': now,
      });
    } else {
      subject =
          (await db.query(
                'RESEARCH_SUBJECT',
                where: 'subject_key=?',
                whereArgs: [v.key],
              )).single['id']
              as String;
    }
    final payload = jsonEncode({
      'key': v.key,
      'strong_1': state.strongA,
      'strong_2': state.strongB,
      'value': v.fields,
      if (action == RelationAction.undo) 'undo_target': state.active!.id,
    });
    await db.insert('RESEARCH_SOURCE', {
      'id': source,
      'source_type': 'direct',
      'verification_level': 'direct',
      'import_key': 'direct:$source',
      'imported_at': now,
      'payload_json': payload,
    });
    await db.insert('RESEARCH_DECISION', {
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
      'operation_json': payload,
    });
    await db.insert('RESEARCH_RELATION_SNAPSHOT', {
      'decision_id': event,
      'relation_id': v.id,
      ...v.fields,
      'relation_exists': state.exists && action != RelationAction.delete
          ? 1
          : 0,
    });
  }
}
