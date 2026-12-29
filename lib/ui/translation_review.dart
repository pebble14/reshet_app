import 'package:flutter/material.dart';
import 'readability.dart';
import 'translation_presentation.dart';
import '../data/models/translation.dart';
import '../data/models/translation_progress.dart';
import 'reader_book_names.dart';

extension TranslationStageLabel on TranslationStatus {
  String get label => switch (this) {
    TranslationStatus.draft => '초안',
    TranslationStatus.review => '검토',
    TranslationStatus.confirmed => '확정',
  };
}

String revisionLabel(TranslationState? state, TranslationStatus stage) {
  final valid = state?.confirmed;
  return [
    stage.label,
    if (state != null && state.head > 0)
      '개정 ${state.head}${state.pending ? ' 이후' : ''}',
    if (valid != null && stage != TranslationStatus.confirmed) '유효 확정본 $valid',
  ].join(' · ');
}

Future<bool> confirmRevision(
  BuildContext context,
  TranslationText text,
  TranslationStatus target, {
  int? restore,
  int? valid,
}) async {
  final restoring = restore != null;
  final confirming = target == TranslationStatus.confirmed;
  return await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          scrollable: true,
          insetPadding: const EdgeInsets.all(14),
          title: Text(
            restoring
                ? '개정 $restore 복구'
                : confirming
                ? '번역 확정'
                : '검토로 전환',
          ),
          content: SizedBox(
            width: 640,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  restoring ? '새 초안으로 가져올 내용' : '저장할 내용',
                  style: Readability.status(ctx),
                ),
                const SizedBox(height: 6),
                Text(
                  restoring
                      ? '현재 작업을 보존하고 선택한 내용과 근거를 새 초안으로 복구합니다.'
                      : confirming
                      ? '이 내용과 근거를 새 확정본으로 저장합니다. 이전 개정은 이력에 남습니다.'
                      : '현재 내용과 근거를 검토 상태의 새 개정으로 저장합니다.',
                ),
                if (valid != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Text(
                      confirming
                          ? '기존 확정본 $valid 대신 이 개정이 확정본 내보내기에 사용됩니다.'
                          : '기존 확정본 $valid 유지',
                      style: Readability.status(ctx),
                    ),
                  ),
                const Divider(height: 24),
                TranslationSnapshot(text),
              ],
            ),
          ),
          actions: [
            TextButton(
              autofocus: true,
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('취소'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: Text(
                restoring
                    ? '새 초안으로 복구'
                    : confirming
                    ? '확정하기'
                    : '검토로 저장',
              ),
            ),
          ],
        ),
      ) ??
      false;
}

String workLabel(TranslationState state) {
  if (state.pending) {
    return state.head == 0 ? '초안 · 자동 저장' : '초안 · 개정 ${state.head} 이후 자동 저장';
  }
  return '${state.status.label} · 개정 ${state.head}';
}

String _savedWhen(TranslationRevision r) {
  final time =
      DateTime.tryParse(r.saved)?.toLocal().toString().split('.').first ??
      r.saved;
  return [
    time,
    if (r.restoredFrom != null) '개정 ${r.restoredFrom}에서 복구',
  ].join(' · ');
}

Future<int?> chooseRevision(
  BuildContext context,
  TranslationState current,
  List<TranslationRevision> history,
) {
  final head = current.pending
      ? null
      : history.where((r) => r.seq == current.head).firstOrNull;
  final valid = history.where((r) => r.seq == current.confirmed).firstOrNull;
  final same = !current.pending && current.confirmed == current.head;
  final older = history
      .where((r) => r.seq != head?.seq && r.seq != current.confirmed)
      .toList();
  return showDialog<int>(
    context: context,
    builder: (ctx) {
      final theme = Theme.of(ctx);
      final colors = theme.colorScheme;
      Widget revision(TranslationRevision r, {bool confirmed = false}) =>
          Card.outlined(
            margin: const EdgeInsets.only(bottom: 10),
            child: ExpansionTile(
              key: PageStorageKey(r.id),
              shape: const Border(),
              collapsedShape: const Border(),
              leading: confirmed
                  ? Icon(Icons.verified_outlined, color: colors.primary)
                  : null,
              title: Text(
                confirmed
                    ? '유효 확정본 · 개정 ${r.seq}'
                    : '개정 ${r.seq} · ${r.status.label}',
                style: theme.textTheme.titleMedium,
              ),
              subtitle: Text(
                [if (confirmed) '확정본 내보내기에 사용됩니다.', _savedWhen(r)].join('\n'),
                style: Readability.technical(ctx),
              ),
              expandedCrossAxisAlignment: CrossAxisAlignment.stretch,
              childrenPadding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
              children: [
                TranslationSnapshot(r.text),
                if (current.pending || r.seq != current.head)
                  Align(
                    alignment: Alignment.centerRight,
                    child: OutlinedButton.icon(
                      icon: const Icon(Icons.restore),
                      label: Text('개정 ${r.seq} 복구'),
                      onPressed: () async {
                        if (await confirmRevision(
                              ctx,
                              r.text,
                              TranslationStatus.draft,
                              restore: r.seq,
                              valid: current.confirmed,
                            ) &&
                            ctx.mounted) {
                          Navigator.pop(ctx, r.seq);
                        }
                      },
                    ),
                  ),
              ],
            ),
          );
      return Dialog(
        insetPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 18),
        child: SizedBox(
          width: 760,
          height: 780,
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 12, 12, 10),
                child: Row(
                  children: [
                    Expanded(
                      child: Text('개정 이력', style: theme.textTheme.titleLarge),
                    ),
                    TextButton(
                      onPressed: () => Navigator.pop(ctx),
                      child: const Text('닫기'),
                    ),
                  ],
                ),
              ),
              const Divider(height: 1),
              Expanded(
                child: ListView.builder(
                  padding: const EdgeInsets.all(16),
                  itemCount: older.length + 1,
                  itemBuilder: (_, i) {
                    if (i > 0) return revision(older[i - 1]);
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Wrap(
                          spacing: 12,
                          runSpacing: 6,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            Text('현재 작업본', style: theme.textTheme.titleMedium),
                            Text(
                              workLabel(current),
                              style: Readability.status(ctx),
                            ),
                          ],
                        ),
                        if (head != null)
                          Text(
                            _savedWhen(head),
                            style: Readability.technical(ctx),
                          ),
                        if (same)
                          Text(
                            '현재 작업본이 유효 확정본입니다.',
                            style: Readability.status(ctx),
                          )
                        else if (current.confirmed != null)
                          Text(
                            '확정본 내보내기에는 개정 ${current.confirmed}의 번역문을 사용합니다.',
                            style: Readability.technical(ctx),
                          )
                        else
                          Text(
                            '아직 확정본이 없습니다.',
                            style: Readability.technical(ctx),
                          ),
                        const SizedBox(height: 14),
                        TranslationSnapshot(current.text),
                        const SizedBox(height: 14),
                        if (history.isEmpty)
                          const Text('자동 저장된 초안입니다. 직접 저장하면 개정 이력이 시작됩니다.'),
                        if (valid != null && !same)
                          revision(valid, confirmed: true),
                        if (older.isNotEmpty)
                          Padding(
                            padding: const EdgeInsets.only(top: 10, bottom: 10),
                            child: Text(
                              '이전 개정',
                              style: theme.textTheme.titleMedium,
                            ),
                          ),
                      ],
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      );
    },
  );
}

class TranslationListEntry extends StatelessWidget {
  const TranslationListEntry(
    this.item, {
    required this.open,
    required this.number,
    super.key,
  });
  final TranslationState item;
  final VoidCallback open;
  final int number;
  @override
  Widget build(BuildContext context) {
    final groups = passageGroups(item.text.ranges);
    final first = groups.first;
    final style = Theme.of(context).textTheme;
    return Card.outlined(
      margin: const EdgeInsets.only(bottom: 10),
      child: InkWell(
        onTap: open,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 10, 10, 14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      [
                        first.address,
                        if (groups.length > 1) '외 ${groups.length - 1}구간',
                      ].join(' '),
                      style: style.titleMedium,
                    ),
                  ),
                  IconButton(
                    tooltip: '전체 범위와 번역문 보기',
                    icon: const Icon(Icons.preview_outlined),
                    onPressed: () => showDialog<void>(
                      context: context,
                      builder: (ctx) => AlertDialog(
                        scrollable: true,
                        insetPadding: const EdgeInsets.all(14),
                        title: Text('문단 미리보기 · $number'),
                        content: SizedBox(
                          width: 620,
                          child: TranslationSnapshot(item.text),
                        ),
                        actions: [
                          TextButton(
                            onPressed: () => Navigator.pop(ctx),
                            child: const Text('닫기'),
                          ),
                          FilledButton(
                            onPressed: () {
                              Navigator.pop(ctx);
                              open();
                            },
                            child: const Text('이 문단 열기'),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
              Text(
                '${first.edition} · 목록 $number',
                style: Readability.technical(context),
              ),
              Wrap(
                spacing: 12,
                children: [
                  Text(workLabel(item), style: Readability.status(context)),
                  if (item.confirmed != null)
                    Text(
                      '유효 확정본 ${item.confirmed}',
                      style: Readability.technical(context),
                    ),
                ],
              ),
              const SizedBox(height: 8),
              Text(
                item.text.body.isEmpty ? '빈 초안' : item.text.body,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: item.text.body.isEmpty
                    ? style.bodySmall
                    : Readability.translation(context),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

Future<String?> chooseBook(
  BuildContext context,
  List<TranslationProgress> books,
) => showDialog<String>(
  context: context,
  builder: (ctx) => AlertDialog(
    title: const Text('책별 진행 현황'),
    insetPadding: const EdgeInsets.all(14),
    content: SizedBox(
      width: 620,
      height: 540,
      child: ListView(
        children: [
          const Text(
            '책을 선택하면 해당 책의 문단 목록이 열립니다. 확정 후 다시 편집한 문단은 현재 초안과 유효 확정본에 각각 집계될 수 있습니다.',
          ),
          const SizedBox(height: 12),
          for (final b in books)
            Card.outlined(
              child: InkWell(
                onTap: () => Navigator.pop(ctx, b.book),
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              '${readerBookName(b.book)} · ${b.book}',
                              style: Theme.of(ctx).textTheme.titleMedium,
                            ),
                          ),
                          const Icon(Icons.chevron_right),
                        ],
                      ),
                      const SizedBox(height: 10),
                      Text('현재 작업 문단', style: Readability.status(ctx)),
                      Wrap(
                        spacing: 16,
                        children: [
                          for (final status in TranslationStatus.values)
                            Text('${status.label} ${b.count(status)}'),
                        ],
                      ),
                      Text('작업에 포함된 절 ${b.included}개'),
                      const Divider(height: 24),
                      Text(
                        '유효 확정본 ${b.valid}개',
                        style: Readability.status(ctx),
                      ),
                      Wrap(
                        spacing: 16,
                        children: [
                          Text('절 전체 ${b.whole}개'),
                          Text('일부만 ${b.partial}개'),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ),
          const Text(
            '절 수는 판본·버전과 반복 위치를 구분합니다. 같은 위치는 한 번 세며 인용과 빈 초안은 제외합니다.',
          ),
        ],
      ),
    ),
    actions: [
      TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('닫기')),
    ],
  ),
);
