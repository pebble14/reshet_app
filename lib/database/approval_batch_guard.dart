import 'package:sqflite_common/sqlite_api.dart';

import '../data/models/approved_content_batch_models.dart';
import '../domain/word/meaning_approval.dart';
import '../domain/word/relation_approval.dart';
import 'meaning_approval_store.dart';
import 'relation_approval_store.dart';

/// 명세의 파일 해시가 최신이어도 앱에서 내린 판단을 대체할 수 없다.
abstract final class ApprovalBatchGuard {
  static Future<void> checkApprovals(
    DatabaseExecutor db,
    Iterable<String> ids,
  ) async {
    if (!await MeaningApprovalStore.available(db)) return;
    for (final id in ids) {
      await _meaning(db, id, approvalOnly: true);
    }
  }

  static Future<void> checkWrites(
    DatabaseExecutor db,
    ApprovedContentBatchWriteRequest request,
  ) async {
    if (!await MeaningApprovalStore.available(db)) return;
    for (final r in request.meaningReplacements) {
      await _meaning(db, r.wordId, approvalOnly: false);
    }
    for (final r in request.relationCreates) {
      await _relation(
        db,
        r.wordId1,
        r.wordId2,
        '관계 생성',
        type: r.relationType,
        direction: r.directionCode,
      );
    }
    for (final r in request.relationReplacements) {
      await _relation(
        db,
        r.wordId1,
        r.wordId2,
        '관계 변경',
        id: r.relationId,
        type: r.after.relationType,
        direction: r.after.directionCode,
      );
    }
    for (final r in request.relationDeletions) {
      await _relation(db, r.wordId1, r.wordId2, '관계 삭제', id: r.relationId);
    }
  }

  static Future<void> _meaning(
    DatabaseExecutor db,
    String id, {
    required bool approvalOnly,
  }) async {
    final state = await MeaningApprovalStore.read(db, id);
    final decision = state.active;
    if (decision == null) return;
    if (decision.action == MeaningAction.hold ||
        (decision.direct &&
            (decision.action == MeaningAction.revoke ||
                (decision.action == MeaningAction.approve &&
                    (!approvalOnly ||
                        state.status == MeaningStatus.review))))) {
      throw StateError(
        '승인 충돌 · ${state.strong ?? id} · ${decision.action.label} → ${approvalOnly ? "의미 승인" : "의미 변경"}',
      );
    }
  }

  static Future<void> _relation(
    DatabaseExecutor db,
    String a,
    String b,
    String operation, {
    int? id,
    String? type,
    String? direction,
  }) async {
    final rows = await db.rawQuery(
      """
      ${RelationApprovalStore.historyQuery}
      WHERE s.word_id_1=? AND s.word_id_2=?
      ORDER BY s.subject_key,d.revision
    """,
      [a, b],
    );
    final groups = <String, List<Map<String, Object?>>>{};
    for (final row in rows) {
      (groups[row['subject_key'] as String] ??= []).add(row);
    }
    for (final group in groups.values) {
      final value = RelationApprovalStore.fromRow(group.last, snapshot: true);
      final active = RelationApprovalStore.fromRows(
        value,
        null,
        null,
        group,
        captions: const {},
      ).active;
      if (active == null) continue;
      final direct =
          group.singleWhere((r) => r['event'] == active.id)['source_type'] ==
          'direct';
      // 원래 관계 수정·삭제는 ID로, 후보나 삭제한 관계의 재생성은 유형과 방향으로 대조한다.
      final sameId = id != null && value.id == id;
      final sameTarget =
          direction != null &&
          active.value.direction == direction &&
          (active.value.type ?? '') == (type ?? '');
      final conflict = switch (active.action) {
        RelationAction.reject || RelationAction.delete => sameTarget,
        RelationAction.hold => sameId || sameTarget,
        RelationAction.approve ||
        RelationAction.revoke => direct && (sameId || sameTarget),
        _ => false,
      };
      if (conflict) {
        final names = await db.rawQuery(
          'SELECT id,스트롱넘버 FROM WORD_TABLE WHERE id IN (?,?)',
          [a, b],
        );
        String label(String key) =>
            names
                .where((r) => r['id'] == key)
                .firstOrNull?['스트롱넘버']
                ?.toString() ??
            key;
        throw StateError(
          '승인 충돌 · ${label(a)} / ${label(b)} (${value.id ?? "후보"}, ${active.value.type}, ${active.value.direction}) · ${active.action.label} → $operation',
        );
      }
    }
  }
}
