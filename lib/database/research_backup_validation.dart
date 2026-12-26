import 'dart:convert';

import 'package:sqflite_common/sqlite_api.dart';

import 'meaning_approval_store.dart';
import 'relation_approval_store.dart';

typedef _Row = Map<String, Object?>;

/// 현재 어휘와 다른 과거 승인도 정상이다. 저장 당시의 기록끼리 대조한다.
Future<void> validateResearchBackup(DatabaseExecutor db) async {
  if (!await MeaningApprovalStore.available(db)) return;
  final broken = await db.rawQuery(r"""
    SELECT 1 FROM RESEARCH_SUBJECT s
    LEFT JOIN RESEARCH_DECISION d ON d.subject_id=s.id
    LEFT JOIN RESEARCH_SOURCE src ON src.id=d.source_id
    LEFT JOIN CHANGE_HISTORY h ON h.id=d.history_id
    WHERE d.id IS NULL OR (d.history_id IS NOT NULL AND h.id IS NULL)
       OR (src.source_type='direct' AND (
          h.id IS NULL OR h.group_id IS NOT d.change_group_id
          OR h.entity_type IS NOT CASE WHEN s.subject_type='meaning'
              THEN 'meaning_decision' ELSE 'relation_decision' END
          OR h.entity_id IS NOT CASE WHEN s.subject_type='meaning'
              THEN s.word_id ELSE s.subject_key END
          OR json_extract(h.after_json,'$.id') IS NOT CASE WHEN d.decision_type='undo'
              THEN json_extract(d.operation_json,'$.undo_target') ELSE d.id END))
       OR s.subject_type NOT IN ('meaning','word_note','relation','relation_candidate')
       OR (s.subject_type IN ('meaning','word_note') AND
         s.subject_key IS NOT (s.subject_type || ':' || s.word_id))
    UNION ALL
    SELECT 1 FROM RESEARCH_MEANING_SNAPSHOT m
    LEFT JOIN RESEARCH_DECISION d ON d.id=m.decision_id
    LEFT JOIN RESEARCH_SUBJECT s ON s.id=d.subject_id
    WHERE s.subject_type IS NOT 'meaning' OR d.decision_type IS NOT 'approve'
    UNION ALL
    SELECT 1 FROM RESEARCH_RELATION_SNAPSHOT r
    LEFT JOIN RESEARCH_DECISION d ON d.id=r.decision_id
    LEFT JOIN RESEARCH_SUBJECT s ON s.id=d.subject_id
    WHERE s.id IS NULL OR s.subject_type NOT IN ('relation','relation_candidate')
       OR s.relation_id IS NOT r.relation_id OR s.word_id_1 IS NOT r.word_id_1
       OR s.word_id_2 IS NOT r.word_id_2
       OR (s.subject_type='relation_candidate') != (r.relation_id IS NULL)
       OR ((r.relation_id IS NULL OR d.decision_type='approve_deletion') AND r.relation_exists IS NOT 0)
       OR (d.decision_type='approve' AND r.relation_exists IS NOT 1)
    LIMIT 1
  """);
  if (broken.isNotEmpty) throw StateError('승인 대상 또는 이력 연결 오류');

  final meanings = await db.rawQuery("""
    ${MeaningApprovalStore.historyQuery} ORDER BY s.word_id,d.revision,m.seq
  """);
  for (final rows in _groups(meanings, 'word_id')) {
    MeaningApprovalStore.fromRows(
      rows.first['word_id'] as String,
      null,
      const [],
      rows,
    );
  }

  final relations = await db.rawQuery("""
    SELECT events.*,h.entity_id,
      CASE WHEN events.decision_type='approve_deletion'
        THEN h.before_json ELSE h.after_json END AS original
    FROM (${RelationApprovalStore.historyQuery}
      WHERE s.subject_type IN ('relation','relation_candidate')) events
    JOIN RESEARCH_DECISION d ON d.id=events.event
    LEFT JOIN CHANGE_HISTORY h ON h.id=d.history_id
    ORDER BY events.subject_key,events.revision
  """);
  for (final rows in _groups(relations, 'subject_key')) {
    final value = RelationApprovalStore.fromRow(rows.first, snapshot: true);
    if (value.key != rows.first['subject_key']) throw StateError('관계 대상 불일치');
    RelationApprovalStore.fromRows(value, null, null, rows, captions: const {});
    for (final row in rows) {
      if (row['source_type'] == 'direct') continue;
      final original = jsonDecode(row['original'] as String) as Map;
      final snapshot = RelationApprovalStore.fromRow(row, snapshot: true);
      if (row['source_type'] != 'batch' ||
          row['entity_id'] != snapshot.id.toString() ||
          row['relation_exists'] !=
              (row['decision_type'] == 'approve_deletion' ? 0 : 1) ||
          snapshot.fields.entries.any((e) => original[e.key] != e.value)) {
        throw StateError('승인 당시 관계 기록 불일치');
      }
    }
  }
}

Iterable<List<_Row>> _groups(List<_Row> rows, String key) sync* {
  for (int i = 0; i < rows.length;) {
    final start = i++;
    while (i < rows.length && rows[i][key] == rows[start][key]) {
      i++;
    }
    yield rows.sublist(start, i);
  }
}
