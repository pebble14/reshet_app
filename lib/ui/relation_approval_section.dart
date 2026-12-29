import 'relation_presentation.dart';
import '../domain/word/meaning_approval.dart';
import '../data/repositories/word_repository.dart';
import 'package:flutter/material.dart';
import '../data/repositories/research_approval_repository.dart';
import '../domain/word/relation_approval.dart';

const relationResearch = ResearchApprovalRepository();

Future<void> relationMessage(BuildContext context, Object text) =>
    showDialog<void>(
      context: context,
      builder: (c) => AlertDialog(
        scrollable: true,
        content: Text('$text'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c),
            child: const Text('확인'),
          ),
        ],
      ),
    );

Future<RelationRequest?> askRelation(
  BuildContext context,
  RelationApproval state,
  RelationAction action,
  RelationPresentation names,
) {
  String reason = '', reopen = '';
  return showDialog<RelationRequest>(
    context: context,
    builder: (c) => StatefulBuilder(
      builder: (c, refresh) => AlertDialog(
        scrollable: true,
        title: Text(action.label),
        content: SizedBox(
          width: 430,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(names.pair(state)),
              RelationDetails(names, state, state.value),
              if (action == RelationAction.delete)
                const Text('현재 저장된 관계를 삭제하고 삭제 전 내용과 사유를 보존합니다.'),
              if (action == RelationAction.resume)
                const Text('기존 판단을 이력에 남기고 연구를 재개합니다.'),
              TextField(
                decoration: InputDecoration(
                  labelText: action.needsReason ? '사유 (필수)' : '메모 (선택)',
                ),
                onChanged: (v) => refresh(() => reason = v),
              ),
              if (action == RelationAction.hold)
                TextField(
                  decoration: const InputDecoration(labelText: '재검토 조건 (선택)'),
                  onChanged: (v) => reopen = v,
                ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c),
            child: const Text('취소'),
          ),
          FilledButton(
            onPressed: action.needsReason && reason.trim().isEmpty
                ? null
                : () => Navigator.pop(
                    c,
                    RelationRequest(
                      state,
                      action,
                      reason: reason,
                      reopen: reopen,
                    ),
                  ),
            child: Text(action.label),
          ),
        ],
      ),
    ),
  );
}

class _DecisionFacts extends StatelessWidget {
  const _DecisionFacts(this.item);
  final RelationDecision item;
  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      for (final (label, value) in [
        ('기록 출처', item.origin),
        ('판단 사유', item.reason),
        ('재개 조건', item.reopen),
      ])
        if (value != null && value.trim().isNotEmpty) ...[
          const SizedBox(height: 8),
          Text(
            label,
            style: Theme.of(context).textTheme.labelLarge?.copyWith(
              color: Theme.of(context).colorScheme.primary,
              fontWeight: FontWeight.bold,
            ),
          ),
          Text(value),
        ],
      const SizedBox(height: 10),
    ],
  );
}

Future<void> showRelationHistory(
  BuildContext context,
  RelationApproval state,
  RelationPresentation names,
) => showDialog<void>(
  context: context,
  builder: (c) => AlertDialog(
    insetPadding: const EdgeInsets.all(14),
    title: Text(names.pair(state)),
    content: SizedBox(
      width: 500,
      child: ListView(
        shrinkWrap: true,
        children: [
          Text(state.label),
          if (state.history.isEmpty) const Text('판단 이력이 없습니다.'),
          for (final item in state.history.reversed)
            ExpansionTile(
              title: Text(
                item.action.label,
                style: Theme.of(c).textTheme.titleMedium,
              ),
              subtitle: Text(item.date ?? '시각 기록 없음'),
              tilePadding: EdgeInsets.zero,
              expandedCrossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _DecisionFacts(item),
                const Divider(),
                if (state.exists &&
                    item.action == RelationAction.approve &&
                    !item.value.same(state.value))
                  OutlinedButton.icon(
                    icon: const Icon(Icons.compare_arrows),
                    label: const Text('현재와 비교'),
                    onPressed: () => showDialog<void>(
                      context: c,
                      builder: (_) =>
                          RelationComparison(names, state, item.value),
                    ),
                  ),
                RelationDetails(names, state, item.value),
              ],
            ),
        ],
      ),
    ),
    actions: [
      TextButton(onPressed: () => Navigator.pop(c), child: const Text('닫기')),
    ],
  ),
);

class RelationApprovalSection extends StatelessWidget {
  final RelationApproval state;
  final RelationPresentation names;
  final VoidCallback onChanged;
  const RelationApprovalSection({
    super.key,
    required this.state,
    required this.names,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final active = state.active;
    final v = state.value;
    final actions = [
      if (state.exists && !state.approved) RelationAction.approve,
      if (state.exists && active?.action == RelationAction.approve)
        RelationAction.revoke,
      if (state.blocked && (state.exists || v.id == null))
        RelationAction.resume,
      if ((state.exists || v.id == null) &&
          active?.action != RelationAction.hold)
        RelationAction.hold,
      if (v.id == null && active?.action != RelationAction.reject)
        RelationAction.reject,
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(names.pair(state)),
        Text(
          '연구 승인 · ${state.label}',
          style: Theme.of(context).textTheme.titleSmall,
        ),
        if (active != null) ...[
          Text(
            active.date ?? '시각 기록 없음',
            style: Theme.of(context).textTheme.bodySmall,
          ),
          _DecisionFacts(active),
        ],
        if (active?.action == RelationAction.approve &&
            state.exists &&
            !v.same(active!.value))
          OutlinedButton.icon(
            icon: const Icon(Icons.compare_arrows),
            label: const Text('변경 내용 비교'),
            onPressed: () => showDialog<void>(
              context: context,
              builder: (_) => RelationComparison(names, state, active.value),
            ),
          ),
        Wrap(
          children: [
            TextButton(
              onPressed: () => showRelationHistory(context, state, names),
              child: const Text('승인 이력'),
            ),
            for (final action in actions)
              TextButton(
                onPressed: () async {
                  final request = await askRelation(
                    context,
                    state,
                    action,
                    names,
                  );
                  if (request == null) return;
                  try {
                    await relationResearch.decideRelation(request);
                    if (context.mounted) onChanged();
                  } catch (e) {
                    if (context.mounted) await relationMessage(context, e);
                  }
                },
                child: Text(
                  action == RelationAction.approve ? '현재 관계 승인' : action.label,
                ),
              ),
          ],
        ),
      ],
    );
  }
}

class ConnectedApprovalSummary extends StatefulWidget {
  final String id;
  const ConnectedApprovalSummary(this.id, {super.key});
  @override
  State<ConnectedApprovalSummary> createState() =>
      _ConnectedApprovalSummaryState();
}

class _ConnectedApprovalSummaryState extends State<ConnectedApprovalSummary> {
  late Future<List<RelationApproval>?> rows = relationResearch.connected(
    widget.id,
  );
  @override
  void initState() {
    super.initState();
    ResearchApprovalRepository.revision.addListener(_refresh);
  }

  void _refresh() => setState(() {
    rows = relationResearch.connected(widget.id);
  });
  @override
  void didUpdateWidget(ConnectedApprovalSummary oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.id != widget.id) rows = relationResearch.connected(widget.id);
  }

  @override
  void dispose() {
    ResearchApprovalRepository.revision.removeListener(_refresh);
    super.dispose();
  }

  Future<void> _show(String label) async {
    final id = widget.id;
    final names = await RelationPresentation.korean(WordRepository());
    if (!mounted || widget.id != id) return;
    await showDialog<void>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text('연결 관계 · $label'),
        content: SizedBox(
          width: 540,
          child: ValueListenableBuilder(
            valueListenable: ResearchApprovalRepository.revision,
            builder: (_, revision, child) =>
                FutureBuilder<List<RelationApproval>?>(
                  future: relationResearch.connected(id),
                  builder: (context, snapshot) {
                    if (snapshot.hasError) {
                      return Text('조회 실패 ${snapshot.error}');
                    }
                    if (snapshot.connectionState != ConnectionState.done) {
                      return const Center(child: CircularProgressIndicator());
                    }
                    final list =
                        snapshot.data
                            ?.where((r) => r.label == label)
                            .toList() ??
                        [];
                    if (list.isEmpty) return const Text('해당 상태의 연결 관계가 없습니다.');
                    return ListView.separated(
                      shrinkWrap: true,
                      itemCount: list.length,
                      separatorBuilder: (_, _) => const Divider(),
                      itemBuilder: (_, i) => Column(
                        children: [
                          RelationDetails(names, list[i], list[i].value),
                          RelationApprovalSection(
                            state: list[i],
                            names: names,
                            onChanged: () {},
                          ),
                        ],
                      ),
                    );
                  },
                ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c),
            child: const Text('닫기'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<List<RelationApproval>?>(
    future: rows,
    builder: (_, snapshot) {
      if (snapshot.hasError) return const Text('연결 관계 승인 현황을 읽지 못했습니다.');
      final list = snapshot.data;
      if (list == null || snapshot.connectionState != ConnectionState.done) {
        return const SizedBox.shrink();
      }
      return Wrap(
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          Text('연결 관계 ${list.length}건'),
          for (final s in MeaningStatus.values)
            TextButton(
              onPressed: () => _show(s.label),
              child: Text(
                '${s.label} ${list.where((e) => e.label == s.label).length}',
              ),
            ),
        ],
      );
    },
  );
}

class WordRelationHistory extends StatelessWidget {
  final String wordId;
  const WordRelationHistory(this.wordId, {super.key});
  @override
  Widget build(BuildContext context) => FutureBuilder<bool>(
    future: relationResearch.hasApprovals(),
    builder: (context, s) => s.data != true
        ? const SizedBox.shrink()
        : TextButton.icon(
            icon: const Icon(Icons.history),
            label: const Text('관계 판단 이력'),
            onPressed: () async {
              final names = await RelationPresentation.korean(WordRepository());
              var rows = relationResearch.relations(wordId);
              if (!context.mounted) return;
              await showDialog<void>(
                context: context,
                builder: (c) => StatefulBuilder(
                  builder: (c, refresh) => AlertDialog(
                    title: const Text('관계 판단 이력'),
                    content: SizedBox(
                      width: 490,
                      child: FutureBuilder<List<RelationApproval>?>(
                        future: rows,
                        builder: (c, s) {
                          if (s.hasError) return Text('${s.error}');
                          if (s.connectionState != ConnectionState.done) {
                            return const Center(
                              child: CircularProgressIndicator(),
                            );
                          }
                          final list = s.data ?? [];
                          if (list.isEmpty) return const Text('판단 이력이 없습니다.');
                          return ListView.separated(
                            shrinkWrap: true,
                            itemCount: list.length,
                            separatorBuilder: (_, _) => const Divider(),
                            itemBuilder: (c, i) => RelationApprovalSection(
                              state: list[i],
                              names: names,
                              onChanged: () => refresh(() {
                                rows = relationResearch.relations(wordId);
                              }),
                            ),
                          );
                        },
                      ),
                    ),
                    actions: [
                      TextButton(
                        onPressed: () => Navigator.pop(c),
                        child: const Text('닫기'),
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
  );
}
