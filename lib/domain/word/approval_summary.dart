import 'approval_caption.dart';
import 'meaning_approval.dart';
import 'relation_approval.dart';

enum WordScope {
  strong('전체 Strong'),
  hebrew('히브리어 H'),
  greek('그리스어 G'),
  missing('미등록'),
  other('번호 없음·범위 밖'),
  ambiguous('중복 번호');

  const WordScope(this.label);
  final String label;
}

class ApprovalWord {
  final String? id, strong;
  final MeaningStatus status;
  final String preview;
  final ApprovalCaption? caption;
  const ApprovalWord(
    this.id,
    this.strong,
    this.status,
    this.preview, {
    this.caption,
  });
  String get title =>
      caption?.title ?? (strong?.trim().isNotEmpty == true ? strong! : '표기 없음');
  bool get missing => id == null;
  bool get notUsed {
    final key = strong;
    if (!missing || key == null || !key.startsWith('G')) return false;
    final n = int.parse(key.substring(1));
    // 앱의 strong_v1 그리스어 원자료에서 Not Used로 명시한 번호.
    return n == 2717 || (n >= 3203 && n <= 3302);
  }
}

typedef DeletedRelation = ({String id, String date, String a, String b});

enum RelationScope {
  general('일반 연구 관계'),
  reference('Strong 임시 참조'),
  all('전체 관계');

  const RelationScope(this.label);
  final String label;
  bool includes(RelationApproval r) =>
      this == all ||
      (r.value.type == 'strong_reference') == (this == reference);
}

class ApprovalSummary {
  final List<ApprovalWord> strong = [], other = [], ambiguous = [];
  final Set<String> duplicateNumbers = {};
  final List<RelationApproval> current, candidates, deleted;
  final List<DeletedRelation> ordinary;
  final String path;
  final Map<String, String> _titles = {};
  String historicalTitle(String id) => _titles[id] ?? '현재 어휘 없음';

  ApprovalSummary(
    this.path,
    Iterable<ApprovalWord> words,
    this.current,
    this.candidates,
    this.deleted,
    this.ordinary,
  ) {
    final byNumber = <String, List<ApprovalWord>>{};
    for (final word in words) {
      if (word.id != null) _titles[word.id!] = word.title;
      (byNumber[word.strong ?? ''] ??= []).add(word);
    }
    for (final (prefix, end) in [('H', 8674), ('G', 5624)]) {
      for (var n = 1; n <= end; n++) {
        final key = '$prefix$n';
        final matches = byNumber.remove(key);
        if (matches == null) {
          strong.add(ApprovalWord(null, key, MeaningStatus.pending, ''));
        } else if (matches.length == 1) {
          strong.add(matches.single);
        } else {
          duplicateNumbers.add(key);
          ambiguous.addAll(matches);
        }
      }
    }
    other.addAll(byNumber.values.expand((e) => e));
  }

  Iterable<ApprovalWord> words(WordScope scope) => switch (scope) {
    WordScope.strong => strong,
    WordScope.hebrew => strong.where((e) => e.strong!.startsWith('H')),
    WordScope.greek => strong.where((e) => e.strong!.startsWith('G')),
    WordScope.missing => strong.where((e) => e.missing),
    WordScope.other => other,
    WordScope.ambiguous => ambiguous,
  };
}

String approvalRate(int count, int total) =>
    total == 0 ? '—' : '${(100 * count / total).toStringAsFixed(2)}%';
