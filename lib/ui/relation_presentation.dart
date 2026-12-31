import 'strong_number_display.dart';
import 'package:flutter/material.dart';
import '../data/repositories/word_repository.dart';
import '../domain/word/relation_approval.dart';

/// 저장 코드는 비교에만 쓰고, 표시 언어별 명칭은 화면을 열 때 한 번 받는다.
class RelationPresentation {
  static String endpoint(RelationApproval state, String id) {
    final code = id == state.value.a ? state.strongA : state.strongB;
    return code == null || code.trim().isEmpty
        ? state.endpoint(id)
        : displayStrong(code);
  }

  final Map<String, String> categories, types, statuses;
  const RelationPresentation({
    required this.categories,
    required this.types,
    required this.statuses,
  });

  static Future<RelationPresentation> korean(WordRepository repo) async {
    final categories = await repo.getRelationCategories();
    final types = await repo.getRelationTypes();
    final statuses = await repo.getRelationStatuses();
    return RelationPresentation(
      categories: {for (final e in categories) e.code: e.label},
      types: {for (final e in types) e.code: e.label},
      statuses: {for (final e in statuses) e.code: e.label},
    );
  }

  Map<String, String> get labels => const {
    'direction_code': '방향',
    'category_code': '분류',
    'relation_type': '유형',
    'status_code': '근거 수준',
    'note': '노트',
    'source': '출처',
    'description': '설명',
    'relation_group_id': '그룹',
  };
  String _name(Map<String, String> names, String? code) {
    if (code == null || code.isEmpty) return '미지정';
    final label = names[code]?.trim();
    return label == null || label.isEmpty ? '미등록 항목 ($code)' : label;
  }

  String direction(RelationApproval state, RelationValue v) {
    final a = endpoint(state, v.a), b = endpoint(state, v.b);
    return switch (v.direction) {
      'w1_to_w2' => '$a → $b',
      'w2_to_w1' => '$b → $a',
      'undirected' => '$a ↔ $b (방향 없음)',
      'unknown' => '$a · $b (방향 미정)',
      _ => '$a · $b (방향 확인 필요)',
    };
  }

  String pair(RelationApproval state) =>
      '${direction(state, state.value)} · ${_name(types, state.value.type)}';
  String field(RelationApproval state, RelationValue v, String key) =>
      switch (key) {
        'direction_code' => direction(state, v),
        'category_code' => _name(categories, v.category),
        'relation_type' => _name(types, v.type),
        'status_code' => _name(statuses, v.status),
        _ => v.fields[key] as String? ?? '—',
      };
}

class RelationDetails extends StatelessWidget {
  final RelationPresentation names;
  final RelationApproval state;
  final RelationValue value;
  const RelationDetails(this.names, this.state, this.value, {super.key});
  @override
  Widget build(BuildContext context) => SelectionArea(
    child: Column(
      children: [
        for (final (id, caption) in [
          (value.a, state.captionA),
          (value.b, state.captionB),
        ])
          if (caption != null)
            Align(
              alignment: Alignment.centerLeft,
              child: Tooltip(
                message: '단어 ID · $id',
                child: Text('${caption.title} · ${caption.subtitle()}'),
              ),
            ),
        for (final e in names.labels.entries)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 5),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(
                  width: 80,
                  child: Text(
                    e.value,
                    style: Theme.of(context).textTheme.labelLarge,
                  ),
                ),
                Expanded(child: Text(names.field(state, value, e.key))),
              ],
            ),
          ),
      ],
    ),
  );
}

// 공통 앞뒤를 먼저 제외한다. 긴 문단 전체가 바뀌면 중간 구간만 묶어서 강조한다.
List<({String text, bool changed})> relationChanges(String text, String other) {
  final a = text.characters.toList(), b = other.characters.toList();
  var start = 0, end = a.length, otherEnd = b.length;
  while (start < end && start < otherEnd && a[start] == b[start]) {
    start++;
  }
  while (end > start && otherEnd > start && a[end - 1] == b[otherEnd - 1]) {
    end--;
    otherEnd--;
  }
  final changed = List.filled(a.length, false);
  changed.fillRange(start, end, true);
  final n = end - start, m = otherEnd - start;
  if (n > 0 && m > 0 && n * m <= 65536 && n <= 1024 && m <= 1024) {
    final lengths = List.generate(n + 1, (_) => List.filled(m + 1, 0));
    for (var i = n - 1; i >= 0; i--) {
      for (var j = m - 1; j >= 0; j--) {
        final below = lengths[i + 1][j], right = lengths[i][j + 1];
        lengths[i][j] = a[start + i] == b[start + j]
            ? 1 + lengths[i + 1][j + 1]
            : (below > right ? below : right);
      }
    }
    int i = 0, j = 0;
    while (i < n && j < m) {
      if (a[start + i] == b[start + j]) {
        changed[start + i] = false;
        i++;
        j++;
      } else if (lengths[i + 1][j] > lengths[i][j + 1] ||
          (lengths[i + 1][j] == lengths[i][j + 1] &&
              a[start + i].compareTo(b[start + j]) < 0)) {
        i++;
      } else {
        j++;
      }
    }
  }
  final runs = <({String text, bool changed})>[];
  for (int i = 0; i < a.length;) {
    var j = i + 1;
    while (j < a.length && changed[i] == changed[j]) {
      j++;
    }
    runs.add((text: a.sublist(i, j).join(), changed: changed[i]));
    i = j;
  }
  return runs;
}

class RelationComparison extends StatelessWidget {
  final RelationPresentation names;
  final RelationApproval state;
  final RelationValue before;
  const RelationComparison(this.names, this.state, this.before, {super.key});

  @override
  Widget build(BuildContext context) {
    final current = state.value;
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    Widget card(String text, String other, bool now) {
      final bg = now ? colors.primaryContainer : colors.surfaceContainerHighest;
      final fg = now ? colors.onPrimaryContainer : colors.onSurface;
      return Container(
        width: double.infinity,
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(10),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              now ? '현재' : '승인 당시',
              style: theme.textTheme.labelLarge?.copyWith(
                color: fg,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 8),
            Text.rich(
              TextSpan(
                children: [
                  for (final run in relationChanges(text, other))
                    TextSpan(
                      text: run.text,
                      style: run.changed
                          ? TextStyle(
                              color: now
                                  ? colors.onPrimary
                                  : colors.onErrorContainer,
                              backgroundColor: now
                                  ? colors.primary
                                  : colors.errorContainer,
                              fontWeight: FontWeight.bold,
                              decoration: now
                                  ? TextDecoration.underline
                                  : TextDecoration.lineThrough,
                            )
                          : null,
                    ),
                ],
              ),
              style: theme.textTheme.bodyLarge?.copyWith(
                color: fg,
                height: 1.6,
              ),
            ),
          ],
        ),
      );
    }

    return AlertDialog(
      title: const Text('변경 내용 비교'),
      content: SizedBox(
        width: 840,
        child: SingleChildScrollView(
          child: SelectionArea(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(names.pair(state)),
                const SizedBox(height: 6),
                const Text('삭제한 부분은 취소선으로, 추가한 부분은 밑줄로 표시합니다.'),
                for (final e in names.labels.entries)
                  if (before.fields[e.key] != current.fields[e.key]) ...[
                    Padding(
                      padding: const EdgeInsets.only(top: 20, bottom: 8),
                      child: Text(e.value, style: theme.textTheme.titleMedium),
                    ),
                    LayoutBuilder(
                      builder: (context, box) {
                        final old = names.field(state, before, e.key),
                            next = names.field(state, current, e.key);
                        final left = card(old, next, false),
                            right = card(next, old, true);
                        final size = MediaQuery.textScalerOf(context).scale(
                          Theme.of(context).textTheme.bodyMedium!.fontSize!,
                        );
                        if (box.maxWidth >= 35 * size) {
                          return Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Expanded(child: left),
                              const SizedBox(width: 12),
                              Expanded(child: right),
                            ],
                          );
                        }
                        return Column(
                          children: [left, const SizedBox(height: 8), right],
                        );
                      },
                    ),
                  ],
              ],
            ),
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('닫기'),
        ),
      ],
    );
  }
}
