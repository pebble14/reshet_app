import 'strong_number_display.dart';
import '../domain/word/word_detail_like_display_item.dart';
import 'package:flutter/material.dart';
import '../data/repositories/research_approval_repository.dart';
import '../domain/word/meaning_approval.dart';

const _repo = ResearchApprovalRepository();

Future<MeaningRequest?> confirmMeaning(
  BuildContext context,
  MeaningApproval state,
  MeaningAction action, {
  List<String>? edited,
  required String title,
}) {
  return showDialog<MeaningRequest>(
    context: context,
    builder: (_) => _DecisionDialog(
      state: state,
      action: action,
      edited: edited,
      title: title,
    ),
  );
}

class _DecisionDialog extends StatefulWidget {
  final MeaningApproval state;
  final MeaningAction action;
  final List<String>? edited;
  final String title;
  const _DecisionDialog({
    required this.state,
    required this.action,
    this.edited,
    required this.title,
  });
  @override
  State<_DecisionDialog> createState() => _DecisionDialogState();
}

class _DecisionDialogState extends State<_DecisionDialog> {
  final _form = GlobalKey<FormState>();
  late String _reason, _reopen;
  @override
  void initState() {
    super.initState();
    final old =
        widget.action == MeaningAction.hold &&
            widget.state.status == MeaningStatus.held
        ? widget.state.active
        : null;
    _reason = old?.reason ?? '';
    _reopen = old?.reopen ?? '';
  }

  @override
  Widget build(BuildContext context) {
    final state = widget.state;
    final action = widget.action;
    final hold = action == MeaningAction.hold;
    final approve = action == MeaningAction.approve;
    final values = widget.edited ?? state.current.map((v) => v.text).toList();
    final previous = state.active;
    final keepApproval =
        widget.edited != null &&
        previous != null &&
        previous.action == MeaningAction.approve &&
        previous.values.length == values.length &&
        previous.values.indexed.every(
          (e) => e.$2.seq == e.$1 + 1 && e.$2.text == values[e.$1],
        );
    final label = widget.edited != null
        ? '저장 후 승인'
        : hold && state.status == MeaningStatus.held
        ? '보류 사유 수정'
        : action.label;
    return AlertDialog(
      scrollable: true,
      title: Text(label),
      content: SizedBox(
        width: 430,
        child: Form(
          key: _form,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                widget.title,
                style: Theme.of(context).textTheme.titleMedium,
              ),
              const SizedBox(height: 10),
              Text(
                keepApproval
                    ? '기존 승인값과 같습니다. 편집 내용만 저장하고 기존 승인을 유지합니다.'
                    : switch (action) {
                        MeaningAction.approve =>
                          '아래 의미 전체와 순서를 승인합니다. 비고와 관계는 별도로 판단합니다.',
                        MeaningAction.hold =>
                          '다시 검토할 이유를 남겨 주세요. 보류 중에는 승인 수에서 제외됩니다.',
                        MeaningAction.revoke =>
                          '의미와 과거 이력을 그대로 두고 미승인으로 변경합니다.',
                        MeaningAction.resume =>
                          '보류를 해제하고 미승인으로 돌아갑니다. 이전 승인은 복구되지 않습니다.',
                        _ => '',
                      },
              ),
              if (approve) ...[
                const SizedBox(height: 12),
                for (final entry in values.indexed)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 4),
                    child: Text('${entry.$1 + 1}.  ${entry.$2}'),
                  ),
              ],
              const SizedBox(height: 16),
              if (!keepApproval)
                TextFormField(
                  initialValue: _reason,
                  minLines: 2,
                  maxLines: 5,
                  decoration: InputDecoration(
                    labelText: hold ? '보류 사유 (필수)' : '판단 근거 및 메모 (선택)',
                    border: const OutlineInputBorder(),
                  ),
                  validator: (v) =>
                      hold && (v ?? '').trim().isEmpty ? '보류 사유를 입력하세요.' : null,
                  onChanged: (v) => _reason = v,
                ),
              if (hold) ...[
                const SizedBox(height: 16),
                TextFormField(
                  initialValue: _reopen,
                  minLines: 1,
                  maxLines: 4,
                  decoration: const InputDecoration(
                    labelText: '다시 검토할 조건 (선택)',
                    border: OutlineInputBorder(),
                  ),
                  onChanged: (v) => _reopen = v,
                ),
              ],
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('취소'),
        ),
        FilledButton(
          onPressed: () {
            if (_form.currentState!.validate()) {
              Navigator.pop(
                context,
                MeaningRequest(state, action, reason: _reason, reopen: _reopen),
              );
            }
          },
          child: Text(keepApproval ? '저장' : label),
        ),
      ],
    );
  }
}

class MeaningApprovalSection extends StatefulWidget {
  final String wordId;
  final WordDetailLikeDisplayItem display;
  const MeaningApprovalSection({
    super.key,
    required this.wordId,
    required this.display,
  });
  @override
  State<MeaningApprovalSection> createState() => _MeaningApprovalSectionState();
}

class _MeaningApprovalSectionState extends State<MeaningApprovalSection> {
  late Future<MeaningApproval?> _data;
  bool _busy = false;
  @override
  void initState() {
    super.initState();
    ResearchApprovalRepository.revision.addListener(_refresh);
    _data = _repo.read(widget.wordId);
  }

  @override
  void dispose() {
    ResearchApprovalRepository.revision.removeListener(_refresh);
    super.dispose();
  }

  void _refresh() {
    if (mounted && !_busy) {
      setState(() {
        _data = _repo.read(widget.wordId);
      });
    }
  }

  @override
  void didUpdateWidget(MeaningApprovalSection oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.display != widget.display ||
        oldWidget.wordId != widget.wordId) {
      _data = _repo.read(widget.wordId);
    }
  }

  String _title(MeaningApproval state) {
    final strong = state.strong?.trim();
    if (strong != null && strong.isNotEmpty) return displayStrong(strong);
    final spelling = widget.display.representativeSpelling?.trim();
    return spelling == null || spelling.isEmpty ? '표기 없음' : spelling;
  }

  Future<void> _act(MeaningApproval state, MeaningAction action) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final request = await confirmMeaning(
        context,
        state,
        action,
        title: _title(state),
      );
      if (request == null || !mounted || state.wordId != widget.wordId) return;
      await _repo.decide(request);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('의미 판단을 저장했습니다. (${action.label})')),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('저장하지 못했습니다. $e')));
      }
    } finally {
      if (mounted) {
        setState(() {
          _busy = false;
          _data = _repo.read(widget.wordId);
        });
      }
    }
  }

  void _history(MeaningApproval state) {
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('${_title(state)} · 의미 승인 이력'),
        scrollable: true,
        content: SizedBox(
          width: 500,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (final e in state.history.reversed) ...[
                Text(
                  '${e.action.label}  ·  ${e.source}',
                  style: Theme.of(ctx).textTheme.titleSmall,
                ),
                Text(
                  e.date?.replaceFirst('T', ' ').split('.').first ??
                      '판단 일시 기록 없음',
                  style: Theme.of(ctx).textTheme.bodySmall,
                ),
                if (e.evidence != null)
                  Text(e.evidence!, style: Theme.of(ctx).textTheme.bodySmall),
                if (e.reason != null) Text('사유  ${e.reason}'),
                if (e.reopen != null) Text('재개 조건  ${e.reopen}'),
                for (final v in e.values) Text('${v.seq}. ${v.text}'),
                const Divider(height: 24),
              ],
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('닫기'),
          ),
        ],
      ),
    );
  }

  void _compare(MeaningApproval state) {
    showDialog<void>(
      context: context,
      builder: (_) => MeaningComparison(
        approved: state.active!.values,
        current: state.current,
      ),
    );
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<MeaningApproval?>(
    future: _data,
    builder: (context, snapshot) {
      if (snapshot.connectionState != ConnectionState.done) {
        return const SizedBox.shrink();
      }
      if (snapshot.hasError) {
        return Text(
          '의미 승인 기록을 확인할 수 없습니다. 백업을 확인하세요.',
          style: TextStyle(color: Theme.of(context).colorScheme.error),
        );
      }
      final state = snapshot.data;
      if (state == null) {
        return Text(
          '의미 승인 자료가 없는 DB입니다.',
          style: Theme.of(context).textTheme.bodySmall,
        );
      }
      final status = state.status;
      final active = state.active;
      final held = status == MeaningStatus.held;
      final approved = status == MeaningStatus.approved;
      final review = status == MeaningStatus.review;
      final colors = Theme.of(context).colorScheme;
      final (icon, color) = switch (status) {
        MeaningStatus.approved => (
          Icons.check_circle_outline,
          Theme.of(context).brightness == Brightness.dark
              ? Colors.greenAccent
              : Colors.green.shade800,
        ),
        MeaningStatus.pending => (
          Icons.radio_button_unchecked,
          colors.onSurfaceVariant,
        ),
        MeaningStatus.review => (
          Icons.warning_amber_rounded,
          Theme.of(context).brightness == Brightness.dark
              ? Colors.amber
              : Colors.deepOrange.shade900,
        ),
        MeaningStatus.held => (Icons.pause_circle_outline, colors.primary),
      };
      return Container(
        margin: const EdgeInsets.only(top: 10),
        padding: const EdgeInsets.fromLTRB(12, 10, 12, 6),
        decoration: BoxDecoration(
          color: colors.surfaceContainerLow,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Wrap(
              spacing: 6,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Icon(icon, color: color, size: 19),
                Text(
                  status.label,
                  style: TextStyle(color: color, fontWeight: FontWeight.bold),
                ),
                if (approved || review)
                  Text(
                    '${active!.source} · 의미 ${active.values.length}개',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
              ],
            ),
            if (held) ...[
              Text('보류 사유  ${active!.reason}'),
              if (active.reopen != null) Text('재개 조건  ${active.reopen}'),
            ],
            if (review) const Text('승인 이후 의미 또는 순서가 변경되었습니다.'),
            Wrap(
              spacing: 4,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                if (!approved)
                  FilledButton.tonal(
                    onPressed: _busy || state.current.isEmpty
                        ? null
                        : () => _act(state, MeaningAction.approve),
                    child: const Text('현재 의미 승인'),
                  ),
                if (review)
                  TextButton(
                    onPressed: () => _compare(state),
                    child: const Text('변경 내용 비교'),
                  ),
                if (held)
                  TextButton(
                    onPressed: _busy
                        ? null
                        : () => _act(state, MeaningAction.resume),
                    child: const Text('연구 재개'),
                  ),
                if (!approved && !review)
                  TextButton(
                    onPressed: _busy
                        ? null
                        : () => _act(state, MeaningAction.hold),
                    child: Text(held ? '보류 사유 수정' : '판단 보류'),
                  ),
                if (state.history.isNotEmpty)
                  TextButton(
                    onPressed: () => _history(state),
                    child: const Text('승인 이력'),
                  ),
                if (approved || review)
                  PopupMenuButton<MeaningAction>(
                    enabled: !_busy,
                    tooltip: '승인 관리',
                    onSelected: (action) => _act(state, action),
                    itemBuilder: (_) => const [
                      PopupMenuItem(
                        value: MeaningAction.revoke,
                        child: Text('승인 해제'),
                      ),
                      PopupMenuItem(
                        value: MeaningAction.hold,
                        child: Text('판단 보류'),
                      ),
                    ],
                    child: const Padding(
                      padding: EdgeInsets.all(10),
                      child: Text('승인 관리 ▾'),
                    ),
                  ),
              ],
            ),
          ],
        ),
      );
    },
  );
}

class MeaningComparison extends StatelessWidget {
  const MeaningComparison({
    super.key,
    required this.approved,
    required this.current,
  });
  final List<MeaningValue> approved, current;
  @override
  Widget build(BuildContext context) {
    final before = {for (final v in approved) v.seq: v.text};
    final after = {for (final v in current) v.seq: v.text};
    final indices = {...before.keys, ...after.keys}.toList()..sort();
    String diff(int i) => before[i] == after[i]
        ? '동일'
        : before[i] == null
        ? '추가'
        : after[i] == null
        ? '삭제'
        : before.containsValue(after[i])
        ? '순서 변경'
        : '변경';

    final theme = Theme.of(context);
    final accent = theme.textTheme.titleSmall?.copyWith(
      color: theme.colorScheme.primary,
      fontWeight: FontWeight.bold,
    );
    // AlertDialog가 자식의 고유 높이를 물으므로 표의 배치는 대화상자 밖에서 결정한다.
    final size = MediaQuery.textScalerOf(
      context,
    ).scale(theme.textTheme.bodyMedium!.fontSize!);
    return LayoutBuilder(
      builder: (ctx, box) {
        final available = (box.maxWidth - 28 - 48).clamp(0.0, 680.0);
        return AlertDialog(
          scrollable: true,
          insetPadding: const EdgeInsets.all(14),
          title: const Text('승인 당시와 현재 의미 비교'),
          content: SizedBox(
            width: 680,
            child: SelectionArea(
              child: Builder(
                builder: (ctx) {
                  if (available < 32 * size) {
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        for (final i in indices)
                          Card.outlined(
                            margin: const EdgeInsets.only(bottom: 10),
                            child: Padding(
                              padding: const EdgeInsets.all(14),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  Text(
                                    '의미 $i · ${diff(i)}',
                                    style: theme.textTheme.titleMedium,
                                  ),
                                  const SizedBox(height: 10),
                                  Text('승인 당시', style: accent),
                                  Text(before[i] ?? '—'),
                                  const Divider(height: 20),
                                  Text('현재', style: accent),
                                  Text(after[i] ?? '—'),
                                ],
                              ),
                            ),
                          ),
                      ],
                    );
                  }
                  return Table(
                    columnWidths: {
                      0: FixedColumnWidth(3.4 * size),
                      3: FixedColumnWidth(5.8 * size),
                    },
                    border: TableBorder(
                      horizontalInside: BorderSide(color: theme.dividerColor),
                    ),
                    children: [
                      TableRow(
                        decoration: BoxDecoration(
                          color: theme.colorScheme.surfaceContainerHighest,
                        ),
                        children: [
                          for (final label in ['순서', '승인 당시', '현재', '상태'])
                            Padding(
                              padding: const EdgeInsets.all(8),
                              child: Text(label, style: accent),
                            ),
                        ],
                      ),
                      for (final i in indices)
                        TableRow(
                          children: [
                            for (final cell in [
                              '$i',
                              before[i] ?? '—',
                              after[i] ?? '—',
                            ])
                              Padding(
                                padding: const EdgeInsets.all(8),
                                child: Text(
                                  cell,
                                  style: theme.textTheme.bodyMedium,
                                ),
                              ),
                            Padding(
                              padding: const EdgeInsets.all(8),
                              child: Text(
                                diff(i),
                                style: diff(i) == '동일'
                                    ? theme.textTheme.bodySmall
                                    : accent,
                              ),
                            ),
                          ],
                        ),
                    ],
                  );
                },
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
      },
    );
  }
}
