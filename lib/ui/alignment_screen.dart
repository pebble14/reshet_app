import 'package:flutter/material.dart';
import '../data/models/alignment.dart';
import '../data/repositories/alignment_repository.dart';
import '../data/repositories/scripture_repository.dart';
import 'reader_book_names.dart';
import 'reader_controller.dart';

part 'alignment_editor.dart';

Future<void> showAlignment(
  BuildContext context,
  ReaderController reader,
) async {
  var changed = false;
  await Navigator.of(context).push<void>(
    MaterialPageRoute(
      builder: (_) => _Manager(
        reader.alignments.repository,
        reader.state.panes,
        reader.state.active,
        () => changed = true,
      ),
    ),
  );
  if (changed) await reader.refreshAlignments();
}

String _address(AlignmentSpan s) {
  final id = s.id;
  return '${id.edition} ${readerBookName(id.book)} ${id.chapter}:${id.verse} · ${id.occurrence}번째 · 단위 ${s.start + 1}–${s.end}';
}

String _summary(AlignmentData d) => [
  for (final (i, s) in d.left.indexed) '기준 ${i + 1}  ${_address(s)}',
  for (final (i, s) in d.right.indexed) '비교 ${i + 1}  ${_address(s)}',
  if (d.right.isEmpty) '${d.rightEdition} 대응 없음',
  if (d.edges.isNotEmpty)
    d.edges.map((e) => '기준 ${e.left + 1} ↔ 비교 ${e.right + 1}').join('  /  '),
  if (d.reason.isNotEmpty) '판단 근거  ${d.reason}',
  if (d.memo.isNotEmpty) '메모  ${d.memo}',
].join('\n');

Widget _choice<T>(
  String title,
  T value,
  Iterable<T> items,
  String Function(T) label,
  void Function(T) choose,
) => DropdownButton<T>(
  isExpanded: true,
  value: value,
  items: [
    for (final v in items)
      DropdownMenuItem(
        value: v,
        child: Text('$title  ${label(v)}', overflow: TextOverflow.ellipsis),
      ),
  ],
  onChanged: (v) {
    if (v != null) choose(v);
  },
);

void _error(BuildContext c, Object e) {
  final message = e is StateError
      ? e.message
      : e is ReaderError
      ? e.message
      : '장절 대응을 처리하지 못했습니다. 자료와 저장 상태를 확인하세요.';
  ScaffoldMessenger.of(c)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(message)));
}

class _Manager extends StatefulWidget {
  final AlignmentRepository repo;
  final List<ReaderPane> panes;
  final int active;
  final VoidCallback changed;
  const _Manager(this.repo, this.panes, this.active, this.changed);
  @override
  State<_Manager> createState() => _ManagerState();
}

class _ManagerState extends State<_Manager> {
  AlignmentIndex? index;
  bool busy = false, here = false;
  String edition = '', state = '', query = '';
  final review = <String>{};
  @override
  void initState() {
    super.initState();
    reload();
  }

  Future<void> reload() async {
    setState(() {
      busy = true;
      index = null;
    });
    try {
      final loaded = await widget.repo.load();
      review.clear();
      for (final h in loaded.records) {
        for (final r in {h.last, ?h.current}) {
          if (widget.repo.rulesChanged(r) ||
              !await widget.repo.available(r.data)) {
            review.add('${r.id}#${r.number}');
          }
        }
      }
      index = loaded;
    } catch (e) {
      if (mounted) _error(context, e);
    } finally {
      if (mounted) {
        setState(() {
          busy = false;
        });
      }
    }
  }

  bool stale(AlignmentRevision r) => review.contains('${r.id}#${r.number}');
  bool matches(AlignmentHistory h) {
    final p = widget.panes[widget.active];
    final v = p.current;
    if (state == '검토' &&
        !stale(h.last) &&
        !(h.current != null && stale(h.current!))) {
      return false;
    }
    if (state == '유효' && h.current == null) return false;
    if (state != '' &&
        state != '검토' &&
        state != '유효' &&
        state != h.last.action.title) {
      return false;
    }
    return {h.last, ?h.current}.any((r) {
      final d = r.data;
      return (!here ||
              d.spans.any(
                (s) =>
                    s.id ==
                    (
                      edition: p.book.edition,
                      book: p.book.code,
                      chapter: v.chapter,
                      verse: v.verse,
                      occurrence: v.occurrence,
                    ),
              )) &&
          (edition == '' ||
              edition == d.leftEdition ||
              edition == d.rightEdition) &&
          _summary(d).toLowerCase().contains(query);
    });
  }

  Future<void> edit([AlignmentHistory? h]) async {
    final saved = await Navigator.push<bool>(
      context,
      MaterialPageRoute(builder: (_) => _Editor(widget, index!, h)),
    );
    if (mounted && saved == true) {
      state = edition = query = '';
      here = false;
      await reload();
    }
  }

  Future<void> act(AlignmentRevision r, AlignmentAction a) async {
    var reason = '';
    final answer = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        scrollable: true,
        title: Text(a.title),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              a == AlignmentAction.restore
                  ? '개정 ${r.number}을 새 초안으로 복구합니다. 기존 확정본은 유지됩니다.'
                  : '현재 확정본 사용이 중단됩니다. 개정 이력은 보존됩니다.',
            ),
            TextField(
              autofocus: true,
              onChanged: (v) => reason = v,
              decoration: const InputDecoration(labelText: '처리 이유 (필수)'),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('취소'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, reason),
            child: const Text('기록'),
          ),
        ],
      ),
    );
    if (!mounted || answer == null) return;
    setState(() {
      busy = true;
    });
    try {
      await widget.repo.historyAction(
        index!,
        r.id,
        a,
        answer,
        revision: a == AlignmentAction.restore ? r.number : null,
      );
      widget.changed();
      if (mounted) await reload();
    } catch (e) {
      if (mounted) {
        setState(() {
          busy = false;
        });
        _error(context, e);
      }
    }
  }

  Widget card(AlignmentHistory h) {
    final r = h.last;
    return Card(
      child: ExpansionTile(
        key: ValueKey('${r.id}#${r.number}'),
        title: Text('${_address(r.data.left.first)} → ${r.data.rightEdition}'),
        subtitle: Text(
          [
            '개정 ${r.number} · ${r.action.title}',
            h.applied == null ? '확정본 없음' : '확정본 ${h.applied}',
            if (stale(r) || h.current != null && stale(h.current!)) '재검토 필요',
          ].join('  /  '),
        ),
        expandedCrossAxisAlignment: CrossAxisAlignment.stretch,
        childrenPadding: const EdgeInsets.all(12),
        children: [
          Text(_summary(r.data)),
          if (h.current != null && h.current != r)
            Text('기존 확정본\n${_summary(h.current!.data)}'),
          Wrap(
            children: [
              if (r.action != AlignmentAction.delete)
                TextButton(onPressed: () => edit(h), child: const Text('편집')),
              if (h.current != null)
                TextButton(
                  onPressed: () => act(r, AlignmentAction.disable),
                  child: const Text('사용 중단'),
                ),
              if (r.action != AlignmentAction.delete)
                TextButton(
                  onPressed: () => act(r, AlignmentAction.delete),
                  child: const Text('삭제'),
                ),
            ],
          ),
          Text('개정 이력', style: Theme.of(context).textTheme.titleMedium),
          for (final v in h.revisions.reversed)
            ExpansionTile(
              title: Text(
                '개정 ${v.number} · ${v.action.title} · ${v.data.kind.title}',
              ),
              subtitle: Text(v.created.toLocal().toString().split('.').first),
              expandedCrossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SelectableText(
                  [
                    _summary(v.data),
                    if (v.change.isNotEmpty) '처리 이유  ${v.change}',
                    if (v.restoredFrom != null) '복구 원본  개정 ${v.restoredFrom}',
                  ].join('\n'),
                ),
                ExpansionTile(
                  title: const Text('자료 버전과 충돌 기록'),
                  children: [
                    SelectableText(
                      [
                        for (final s in v.data.spans)
                          '${_address(s)}\n${s.version} ${s.parsing}\n${s.reference}',
                        if (v.data.absenceVersion.isNotEmpty)
                          v.data.absenceVersion,
                        ...v.decisions,
                      ].join('\n'),
                    ),
                  ],
                ),
                TextButton(
                  onPressed: () => act(v, AlignmentAction.restore),
                  child: const Text('초안으로 복구'),
                ),
              ],
            ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final visible = index?.records.where(matches).toList() ?? [];
    return Scaffold(
      appBar: AppBar(
        title: const Text('장절 대응 관리'),
        actions: [
          IconButton(
            tooltip: '새로 고침',
            onPressed: busy ? null : reload,
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: busy
          ? const Center(child: CircularProgressIndicator())
          : index == null
          ? Center(
              child: TextButton(
                onPressed: reload,
                child: const Text('목록 다시 열기'),
              ),
            )
          : Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 850),
                child: ListView.builder(
                  padding: const EdgeInsets.all(16),
                  itemCount: visible.length + 1,
                  itemBuilder: (ctx, i) => i > 0
                      ? card(visible[i - 1])
                      : Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            const Text(
                              '확정본만 원문 동기화와 용례 비교에 적용됩니다. 임시 저장·보류·복구는 기존 확정본을 유지합니다. 번역할 구간은 원문에서 직접 선택하세요.',
                            ),
                            FilledButton.icon(
                              onPressed: edit,
                              icon: const Icon(Icons.add),
                              label: const Text('대응 등록'),
                            ),
                            TextField(
                              key: ValueKey(index!.stamp),
                              decoration: const InputDecoration(
                                labelText: '장절·근거·메모 검색',
                              ),
                              onChanged: (v) => setState(
                                () => query = v.trim().toLowerCase(),
                              ),
                            ),
                            Wrap(
                              spacing: 16,
                              children: [
                                SizedBox(
                                  width: 220,
                                  child: _choice(
                                    '판본',
                                    edition,
                                    ['', ...readingNames.keys],
                                    (e) => e == '' ? '전체' : e,
                                    (e) => setState(() => edition = e),
                                  ),
                                ),
                                SizedBox(
                                  width: 220,
                                  child: _choice(
                                    '상태',
                                    state,
                                    [
                                      '',
                                      '검토',
                                      '유효',
                                      for (final a in AlignmentAction.values)
                                        a.title,
                                    ],
                                    (e) => switch (e) {
                                      '' => '전체',
                                      '검토' => '재검토 필요',
                                      '유효' => '확정본 있음',
                                      _ => e,
                                    },
                                    (e) => setState(() => state = e),
                                  ),
                                ),
                              ],
                            ),
                            CheckboxListTile(
                              value: here,
                              title: const Text('현재 원문 위치만'),
                              onChanged: (v) => setState(() => here = v!),
                            ),
                            Text('대응 ${visible.length}건'),
                          ],
                        ),
                ),
              ),
            ),
    );
  }
}
