import '../domain/word/approval_caption.dart';
import 'approval_caption_store.dart';
import 'dart:convert';
import 'package:sqflite_common/sqlite_api.dart';
import '../domain/word/approval_summary.dart';
import '../domain/word/meaning_approval.dart';
import '../domain/word/relation_approval.dart';
import 'meaning_approval_store.dart';
import 'relation_approval_store.dart';

typedef _Row = Map<String, Object?>;

/// 한 트랜잭션의 현재 값과 판단 이력을 대상별로 묶어 상세와 같은 규칙을 적용한다.
class ApprovalSummaryStore {
  static Map<String, List<_Row>> _group(List<_Row> rows, String key) {
    final result = <String, List<_Row>>{};
    for (final row in rows) {
      (result[row[key] as String] ??= []).add(row);
    }
    return result;
  }

  static Future<List<ApprovalWord>> words(
    DatabaseExecutor db, {
    List<String>? ids,
    Map<String, ApprovalCaption> captions = const {},
  }) async {
    if (ids != null && ids.isEmpty) return [];
    final slots = ids?.map((_) => '?').join(',');
    String where(String column) =>
        ids == null ? '' : 'WHERE $column IN ($slots)';
    final names = await db.rawQuery(
      'SELECT id,스트롱넘버 FROM WORD_TABLE ${where("id")} ORDER BY id',
      ids,
    );
    final current = _group(
      await db.rawQuery(
        'SELECT word_id,seq,meaning FROM word_meaning_set ${where("word_id")} ORDER BY word_id,seq',
        ids,
      ),
      'word_id',
    );
    final events = _group(
      await db.rawQuery('''
      ${MeaningApprovalStore.historyQuery}
      ${ids == null ? '' : 'AND s.word_id IN ($slots)'}
      ORDER BY s.word_id,d.revision,m.seq
    ''', ids),
      'word_id',
    );
    return names.map((row) {
      final id = row['id'] as String;
      final strong = row['스트롱넘버'] as String?;
      final values = <MeaningValue>[
        for (final m in current[id] ?? const <_Row>[])
          (seq: m['seq'] as int, text: m['meaning'] as String),
      ];
      final state = MeaningApprovalStore.fromRows(
        id,
        strong,
        values,
        events[id] ?? const [],
      );
      final match = RegExp(
        r'^([HG])0*([1-9]\d*)$',
      ).firstMatch(strong?.trim().toUpperCase() ?? '');
      final key = match == null ? strong : '${match[1]}${match[2]}';
      return ApprovalWord(
        id,
        key,
        state.status,
        values.map((v) => v.text).join(' · '),
        caption: captions[id],
      );
    }).toList();
  }

  static Future<List<RelationApproval>> relations(
    DatabaseExecutor db, {
    String? wordId,
    Map<String, ApprovalCaption>? labels,
  }) async {
    final captions =
        labels ?? await ApprovalCaptionStore.load(db, connectedTo: wordId);
    final args = wordId == null ? null : [wordId, wordId];
    final events = _group(
      await db.rawQuery('''
      ${RelationApprovalStore.historyQuery}
      WHERE s.subject_type IN ('relation','relation_candidate')
      ${wordId == null ? '' : 'AND (s.word_id_1=? OR s.word_id_2=?)'}
      ORDER BY s.subject_key,d.revision
    ''', args),
      'subject_key',
    );
    final live = await db.rawQuery('''
      SELECT r.*,a.스트롱넘버 AS a,b.스트롱넘버 AS b
      FROM WORD_RELATION r
      LEFT JOIN WORD_TABLE a ON a.id=r.word_id_1
      LEFT JOIN WORD_TABLE b ON b.id=r.word_id_2
      ${wordId == null ? '' : 'WHERE r.word_id_1=? OR r.word_id_2=?'}
      ORDER BY r.id
    ''', args);
    final result = <RelationApproval>[];
    for (final row in live) {
      final value = RelationApprovalStore.fromRow(row);
      result.add(
        RelationApprovalStore.fromRows(
          value,
          row['a'] as String?,
          row['b'] as String?,
          events.remove(value.key) ?? const [],
          captions: captions,
        ),
      );
    }
    if (wordId == null && events.isNotEmpty) {
      final names = {
        for (final r in await db.rawQuery('SELECT id,스트롱넘버 FROM WORD_TABLE'))
          r['id']: r['스트롱넘버'] as String?,
      };
      for (final entry in events.entries) {
        final value = RelationApprovalStore.fromRow(
          entry.value.last,
          snapshot: true,
        );
        if (value.key != entry.key) throw StateError('관계 판단 대상 불일치');
        final state = RelationApprovalStore.fromRows(
          value,
          names[value.a],
          names[value.b],
          entry.value,
          missing: true,
          captions: captions,
        );
        if (state.active?.action == RelationAction.delete ||
            (value.id == null && state.blocked)) {
          result.add(state);
        }
      }
    }
    return result;
  }

  static Future<ApprovalSummary> read(DatabaseExecutor db, String path) async {
    final captions = await ApprovalCaptionStore.load(db);
    final entries = await words(db, captions: captions);
    final rows = await relations(db, labels: captions);
    // 이전한 결정은 삭제 행 자체, 직접 판단은 같은 변경 묶음 내 별도 행에 연결된다.
    final ordinary = await db.rawQuery("""
      SELECT h.entity_id,h.created_at,h.before_json FROM CHANGE_HISTORY h
      WHERE h.action_type='delete' AND h.entity_type='relation' AND h.undone_at IS NULL
      AND NOT EXISTS (
        SELECT 1 FROM RESEARCH_DECISION d JOIN RESEARCH_SUBJECT s ON s.id=d.subject_id
        WHERE d.decision_type='approve_deletion' AND
        (d.history_id=h.id OR (d.change_group_id=h.group_id AND CAST(s.relation_id AS TEXT)=h.entity_id))
      ) ORDER BY h.id DESC
    """);
    return ApprovalSummary(
      path,
      entries,
      rows.where((r) => r.exists).toList(),
      rows.where((r) => r.value.id == null).toList(),
      rows.where((r) => !r.exists && r.value.id != null).toList(),
      ordinary.map((r) {
        final before = jsonDecode(r['before_json'] as String) as Map;
        return (
          id: r['entity_id'].toString(),
          date: r['created_at'].toString(),
          a: before['word_id_1'].toString(),
          b: before['word_id_2'].toString(),
        );
      }).toList(),
    );
  }
}
