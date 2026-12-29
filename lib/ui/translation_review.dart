import 'package:flutter/material.dart';
import 'readability.dart';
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

String _range(TranslationRange r) {
  final part = r.start == null ? '' : ' [${r.start! + 1}–${r.end}]';
  final repeat = r.occurrence > 1 ? ' (${r.occurrence})' : '';
  return '${r.citation ? '인용 · ' : ''}${r.edition} · ${readerBookName(r.book)} ${r.chapter}:${r.verse}$repeat$part · ${r.version}';
}

class _Snapshot extends StatelessWidget {
  const _Snapshot(this.text);
  final TranslationText text;
  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      for (final r in text.ranges)
        Text(_range(r), style: Readability.technical(context)),
      const SizedBox(height: 10),
      SelectableText(
        key: const PageStorageKey('translation-preview-body'),
        text.body.isEmpty ? '빈 초안' : text.body,
        style: Readability.translation(context),
      ),
      if (text.reason.isNotEmpty) Text('판단 이유 · ${text.reason}'),
      if (text.question.isNotEmpty)
        Text(
          '미해결 질문 · ${text.question}',
          style: TextStyle(color: Theme.of(context).colorScheme.primary),
        ),
      if (text.evidence.isNotEmpty)
        ExpansionTile(
          title: Text('근거 ${text.evidence.length}건'),
          children: [
            for (final e in text.evidence)
              ListTile(
                title: Text(
                  [if (e.strong != null) e.strong!, e.location].join(' · '),
                ),
                subtitle: Text(
                  [
                    if (e.range != null)
                      '연결 구간 · ${_range(text.ranges[e.range!])}',
                    e.reading,
                    e.form,
                    e.reason,
                    e.source,
                    e.version,
                  ].where((v) => v.isNotEmpty).join('\n'),
                ),
              ),
          ],
        ),
    ],
  );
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
          title: Text(
            restoring
                ? '개정 $restore 복구'
                : confirming
                ? '번역 확정'
                : '검토로 전환',
          ),
          content: SizedBox(
            width: 540,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  restoring
                      ? '현재 작업을 보존하고 선택한 내용과 근거를 새 초안으로 복구합니다.'
                      : confirming
                      ? '이 내용과 근거를 새 확정본으로 저장합니다. 이전 개정은 이력에 남습니다.'
                      : '현재 내용과 근거를 검토 상태의 새 개정으로 저장합니다.',
                ),
                if (valid != null && !confirming) Text('기존 확정본 $valid 유지'),
                const Divider(height: 24),
                _Snapshot(text),
              ],
            ),
          ),
          actions: [
            TextButton(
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

Future<int?> chooseRevision(
  BuildContext context,
  TranslationState current,
  List<TranslationRevision> history,
) => showDialog<int>(
  context: context,
  builder: (ctx) => AlertDialog(
    title: const Text('개정 이력'),
    content: SizedBox(
      width: 600,
      height: 470,
      child: ListView.builder(
        itemCount: history.length + 1,
        itemBuilder: (_, i) {
          if (i == 0) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  '현재 작업 · ${revisionLabel(current, current.status)}',
                  style: Theme.of(ctx).textTheme.titleSmall,
                ),
                _Snapshot(current.text),
                const Divider(height: 24),
                if (history.isEmpty)
                  const Text('자동 저장된 초안입니다. 직접 저장하면 개정 이력이 시작됩니다.'),
              ],
            );
          }
          final r = history[i - 1];
          final time =
              DateTime.tryParse(
                r.saved,
              )?.toLocal().toString().split('.').first ??
              r.saved;
          return ExpansionTile(
            key: PageStorageKey(r.id),
            tilePadding: EdgeInsets.zero,
            title: Text(
              '개정 ${r.seq} · ${r.status.label}${r.seq == current.confirmed ? ' · 유효 확정본' : ''}',
            ),
            subtitle: Text(
              [
                time,
                if (r.restoredFrom != null) '개정 ${r.restoredFrom}에서 복구',
              ].join(' · '),
            ),
            children: [
              _Snapshot(r.text),
              if (current.pending || r.seq != current.head)
                TextButton.icon(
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
            ],
          );
        },
      ),
    ),
    actions: [
      TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('닫기')),
    ],
  ),
);

Future<String?> chooseBook(
  BuildContext context,
  List<TranslationProgress> books,
) => showDialog<String>(
  context: context,
  builder: (ctx) => AlertDialog(
    title: const Text('책별 진행 현황'),
    content: SizedBox(
      width: 560,
      height: 440,
      child: ListView(
        children: [
          const Text('최근 작업 상태와 유효 확정본을 따로 셉니다. 책을 선택하면 해당 책의 문단 목록을 표시합니다.'),
          const SizedBox(height: 8),
          for (final b in books)
            Card(
              child: ListTile(
                title: Text('${readerBookName(b.book)} · ${b.book}'),
                subtitle: Text(
                  [
                    [
                      for (final status in TranslationStatus.values)
                        '${status.label} ${b.count(status)}',
                    ].join('  ·  '),
                    '작업에 포함된 절 ${b.included} · 유효 확정본 ${b.valid}개',
                    '확정 범위 · 절 전체 ${b.whole} · 일부만 ${b.partial}',
                  ].join('\n'),
                ),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => Navigator.pop(ctx, b.book),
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
