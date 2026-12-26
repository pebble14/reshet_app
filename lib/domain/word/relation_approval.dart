import 'approval_caption.dart';
import 'dart:convert';

enum RelationAction {
  approve('approve', '승인'),
  revoke('revoke', '승인 해제'),
  hold('hold', '판단 보류'),
  resume('release_hold', '연구 재개'),
  reject('reject_relation', '비생성 결정'),
  delete('approve_deletion', '삭제 승인'),
  undo('undo', '실행 취소');

  const RelationAction(this.code, this.label);
  final String code, label;
  bool get needsReason => this == hold || this == reject || this == delete;
}

class RelationValue {
  final int? id;
  final String a, b, direction;
  final String? category, type, status, note, source, description, group;
  const RelationValue({
    this.id,
    required this.a,
    required this.b,
    required this.direction,
    this.category,
    this.type,
    this.status,
    this.note,
    this.source,
    this.description,
    this.group,
  });

  RelationValue get normalized => a.compareTo(b) <= 0
      ? this
      : RelationValue(
          id: id,
          a: b,
          b: a,
          direction: switch (direction) {
            'w1_to_w2' => 'w2_to_w1',
            'w2_to_w1' => 'w1_to_w2',
            _ => direction,
          },
          category: category,
          type: type,
          status: status,
          note: note,
          source: source,
          description: description,
          group: group,
        );
  String get candidateKey => 'candidate:${jsonEncode([a, b, type, direction])}';
  String get key => id == null ? candidateKey : 'relation:$id:$a:$b';
  Map<String, Object?> get fields => {
    'word_id_1': a,
    'word_id_2': b,
    'direction_code': direction,
    'category_code': category,
    'relation_type': type,
    'status_code': status,
    'note': note,
    'source': source,
    'description': description,
    'relation_group_id': group,
  };
  bool same(RelationValue other) =>
      id == other.id && jsonEncode(fields) == jsonEncode(other.fields);
}

class RelationDecision {
  final String id, origin;
  final String? reason, reopen, date;
  final RelationAction action;
  final RelationValue value;
  const RelationDecision(
    this.id,
    this.action,
    this.value,
    this.origin,
    this.date,
    this.reason,
    this.reopen,
  );
}

class RelationApproval {
  final RelationValue value;
  final String? strongA, strongB;
  final ApprovalCaption? captionA, captionB;
  String endpoint(String id) {
    final strong = id == value.a ? strongA : strongB;
    if (strong?.trim().isNotEmpty == true) return strong!;
    return (id == value.a ? captionA : captionB)?.title ?? '현재 어휘 없음';
  }

  final List<RelationDecision> history;
  final RelationDecision? active;
  final bool exists;
  const RelationApproval(
    this.value,
    this.strongA,
    this.strongB,
    this.history,
    this.active,
    this.exists, {
    this.captionA,
    this.captionB,
  });
  bool get approved =>
      exists &&
      active?.action == RelationAction.approve &&
      active!.value.same(value);
  String get label {
    if (value.id != null && !exists) {
      return active?.action == RelationAction.delete
          ? '삭제 승인'
          : '관계 없음 · 과거 이력';
    }
    return switch (active?.action) {
      RelationAction.approve => active!.value.same(value) ? '승인 완료' : '재검토 필요',
      RelationAction.hold => '판단 보류',
      RelationAction.reject => '비생성 결정',
      _ => value.id == null ? '미생성' : '미승인',
    };
  }

  bool get blocked =>
      active?.action == RelationAction.hold ||
      active?.action == RelationAction.reject;
  bool matches(RelationApproval other) =>
      value.same(other.value) &&
      strongA == other.strongA &&
      strongB == other.strongB &&
      exists == other.exists &&
      history.lastOrNull?.id == other.history.lastOrNull?.id;
}

class RelationRequest {
  final RelationApproval expected;
  final RelationAction action;
  final String? reason, reopen;
  const RelationRequest(this.expected, this.action, {this.reason, this.reopen});
}
