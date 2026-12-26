import 'package:flutter/foundation.dart';

typedef MeaningValue = ({int seq, String text});

enum MeaningStatus {
  pending('미승인'),
  approved('승인 완료'),
  review('재검토 필요'),
  held('판단 보류');

  const MeaningStatus(this.label);
  final String label;
}

enum MeaningAction {
  approve('approve', '승인'),
  revoke('revoke', '승인 해제'),
  hold('hold', '판단 보류'),
  resume('release_hold', '연구 재개'),
  undo('undo', '실행 취소');

  const MeaningAction(this.code, this.label);
  final String code;
  final String label;
}

class MeaningDecision {
  final String id;
  final MeaningAction action;
  final String source;
  final bool direct;
  final String? date, reason, reopen, evidence, undoTarget;
  final List<MeaningValue> values;
  const MeaningDecision({
    required this.id,
    required this.action,
    required this.source,
    this.direct = false,
    required this.values,
    this.date,
    this.reason,
    this.reopen,
    this.evidence,
    this.undoTarget,
  });
}

class MeaningApproval {
  final String wordId;
  final String? strong;
  final List<MeaningValue> current;
  final List<MeaningDecision> history;
  final MeaningDecision? active;

  const MeaningApproval({
    required this.wordId,
    required this.strong,
    required this.current,
    required this.history,
    required this.active,
  });

  MeaningStatus get status => switch (active?.action) {
    MeaningAction.hold => MeaningStatus.held,
    MeaningAction.approve =>
      listEquals(active!.values, current)
          ? MeaningStatus.approved
          : MeaningStatus.review,
    _ => MeaningStatus.pending,
  };

  bool matches(MeaningApproval other) =>
      wordId == other.wordId &&
      strong == other.strong &&
      listEquals(current, other.current) &&
      history.lastOrNull?.id == other.history.lastOrNull?.id;
}

class MeaningRequest {
  final MeaningApproval expected;
  final MeaningAction action;
  final String? reason, reopen;
  const MeaningRequest(this.expected, this.action, {this.reason, this.reopen});
}
