part of 'alignment_screen.dart';

class _Editor extends StatefulWidget {
  final _Manager manager;
  final AlignmentIndex index;
  final AlignmentHistory? history;
  const _Editor(this.manager, this.index, this.history);
  @override
  State<_Editor> createState() => _EditorState();
}

class _EditorState extends State<_Editor> {
  AlignmentRepository get repo => widget.manager.repo;
  late String a, b;
  late AlignmentKind kind;
  final left = <AlignmentSpan>[], right = <AlignmentSpan>[];
  final edges = <AlignmentEdge>[];
  final reason = TextEditingController(),
      memo = TextEditingController(),
      change = TextEditingController();
  bool saving = false;
  int x = 0, y = 0;
  @override
  void initState() {
    super.initState();
    final data = widget.history?.last.data;
    final manager = widget.manager;
    final p = manager.panes[manager.active];
    final q = manager.panes
        .where((v) => v.book.edition != p.book.edition)
        .firstOrNull;
    kind = data?.kind ?? AlignmentKind.full;
    a = data?.leftEdition ?? p.book.edition;
    b = data?.rightEdition ?? q?.book.edition ?? (a == 'WEB' ? 'OSHB' : 'WEB');
    if (data != null) {
      left.addAll(data.left);
      right.addAll(data.right);
      edges.addAll(data.edges);
      reason.text = data.reason;
      memo.text = data.memo;
    } else {
      void take(ReaderPane pane, List<AlignmentSpan> dest) {
        for (final m in pane.marks) {
          if (m.end > m.start) {
            dest.add(captureSpan(pane.book, m.row, m.start, m.end));
          }
        }
      }

      take(p, left);
      if (left.isEmpty && p.current.units.isNotEmpty) {
        left.add(captureSpan(p.book, p.row, 0, p.current.units.length));
      }
      if (q != null) take(q, right);
      single();
    }
  }

  @override
  void dispose() {
    reason.dispose();
    memo.dispose();
    change.dispose();
    super.dispose();
  }

  void single() {
    x = y = 0;
    if (left.length == 1 && right.length == 1 && edges.isEmpty) {
      edges.add((left: 0, right: 0));
    }
  }

  Future<void> add(bool first) async {
    final edition = first ? a : b;
    final pane = widget.manager.panes
        .where((p) => p.book.edition == edition)
        .firstOrNull;
    try {
      final book = pane?.book ?? await repo.source.load(edition);
      if (!mounted) return;
      final s = await Navigator.push<AlignmentSpan>(
        context,
        MaterialPageRoute(
          builder: (_) => _Picker(repo.source, book, pane?.row ?? 0),
        ),
      );
      if (mounted && s != null) {
        final side = first ? left : right;
        requireAlignment(!side.any((v) => overlaps(v, s)), '이미 포함된 구간과 겹칩니다.');
        setState(() {
          side.add(s);
          single();
        });
      }
    } catch (e) {
      if (mounted) _error(context, e);
    }
  }

  void remove(bool first, int pos) {
    setState(() {
      (first ? left : right).removeAt(pos);
      edges.removeWhere((e) => (first ? e.left : e.right) == pos);
      for (final (i, e) in edges.indexed) {
        edges[i] = (
          left: first && e.left > pos ? e.left - 1 : e.left,
          right: !first && e.right > pos ? e.right - 1 : e.right,
        );
      }
      x = y = 0;
    });
  }

  Future<AlignmentAction?> decide(
    AlignmentData d,
    List<BasicConflict> basic,
    List<AlignmentRevision> others,
  ) {
    final allow = others.isEmpty && !basic.any((v) => v.same);
    return showDialog<AlignmentAction>(
      context: context,
      builder: (ctx) => AlertDialog(
        scrollable: true,
        title: const Text('기존 대응과 겹칩니다'),
        content: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('새 대응 · ${d.kind.title}\n${_summary(d)}'),
            for (final c in basic)
              Text('\n기본 대응${c.same ? " (동일)" : ""}\n${c.label}'),
            for (final o in others)
              Text('\n사용자 확정본 · 개정 ${o.number}\n${_summary(o.data)}'),
            Text(
              allow
                  ? '사용자 우선은 표시된 기본 연결을 대신합니다. 기본 자료는 보존됩니다.'
                  : '동일한 기본 대응은 중복 확정할 수 없습니다. 다른 사용자 확정본과 겹치면 해당 기록을 먼저 편집하거나 사용 중단하세요.',
            ),
            const Text('기존 유지와 보류는 새 확정본을 만들지 않습니다. 결정 이유는 편집 화면에 적어 주세요.'),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('취소'),
          ),
          for (final option in [
            AlignmentAction.hold,
            AlignmentAction.keep,
            if (allow) AlignmentAction.prefer,
          ])
            TextButton(
              onPressed: () => Navigator.pop(ctx, option),
              child: Text(option.title),
            ),
        ],
      ),
    );
  }

  Future<void> save(AlignmentAction requested) async {
    if (saving) return;
    setState(() => saving = true);
    try {
      final d = AlignmentData(
        leftEdition: a,
        rightEdition: b,
        kind: kind,
        left: left,
        right: right,
        edges: edges,
        reason: reason.text,
        memo: memo.text,
        absenceVersion: kind == AlignmentKind.absent
            ? repo.source.editionStamp(b)
            : '',
      );
      d.check();
      final id = widget.history?.last.id;
      final keys = <String>[];
      var action = requested;
      if (action.applies) {
        final basic = repo.basic(d), others = widget.index.conflicts(d, id);
        if (basic.isNotEmpty || others.isNotEmpty) {
          final result = await decide(d, basic, others);
          if (result == null || !mounted) return;
          action = result;
          if (action != AlignmentAction.hold) {
            keys.addAll(basic.map((c) => c.key));
            keys.addAll(others.map((v) => '${v.id}#${v.number}'));
          }
        }
      }
      await repo.save(
        widget.index,
        id,
        d,
        action,
        change: change.text,
        acknowledged: keys,
      );
      if (action.applies) widget.manager.changed();
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (mounted) _error(context, e);
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  Widget side(bool first) {
    final name = first ? '기준' : '비교';
    final values = first ? left : right;
    final edition = first ? a : b;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (values.isEmpty)
              _choice(
                '$name 판본',
                edition,
                readingNames.keys,
                (e) => readingNames[e]!,
                (e) => setState(() {
                  if (first) {
                    a = e;
                  } else {
                    b = e;
                  }
                }),
              )
            else
              Text(
                '$name · ${readingNames[edition]}',
                style: Theme.of(context).textTheme.titleMedium,
              ),
            for (final (i, s) in values.indexed)
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text('$name ${i + 1}  ${_address(s)}'),
                subtitle: _Excerpt(repo, s),
                trailing: IconButton(
                  tooltip: '$name ${i + 1} 빼기',
                  icon: const Icon(Icons.remove_circle_outline),
                  onPressed: () => remove(first, i),
                ),
              ),
            if (first || kind != AlignmentKind.absent)
              OutlinedButton(
                onPressed: () => add(first),
                child: Text('$name 구간 추가'),
              )
            else
              const Text('이 판본에 대응 구간이 없다고 기록합니다.'),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !saving,
    child: Scaffold(
      appBar: AppBar(title: Text(widget.history == null ? '대응 등록' : '대응 편집')),
      body: AbsorbPointer(
        absorbing: saving,
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 850),
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Text('원문 창과 별도로 편집합니다. 판본을 바꾸려면 해당 구간을 모두 빼세요.'),
                  if (widget.history?.current != null)
                    Text(
                      '확정본 ${widget.history!.applied} 유지 중 · 다시 확정할 때만 교체됩니다.',
                    ),
                  _choice('유형', kind, AlignmentKind.values, (v) => v.title, (
                    v,
                  ) {
                    if (v == AlignmentKind.absent && right.isNotEmpty) {
                      _error(context, StateError('비교 구간을 먼저 빼세요.'));
                      return;
                    }
                    setState(() => kind = v);
                  }),
                  side(true),
                  side(false),
                  if (left.isNotEmpty && right.isNotEmpty) ...[
                    Text(
                      '연결 순서',
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    for (final (i, e) in edges.indexed)
                      ListTile(
                        title: Text(
                          '${i + 1}. 기준 ${e.left + 1} ↔ 비교 ${e.right + 1}',
                        ),
                        trailing: IconButton(
                          tooltip: '연결 빼기',
                          icon: const Icon(Icons.clear),
                          onPressed: () => setState(() => edges.removeAt(i)),
                        ),
                      ),
                    _choice(
                      '기준',
                      x,
                      Iterable.generate(left.length),
                      (i) => '${i + 1} · ${_address(left[i])}',
                      (v) => setState(() => x = v),
                    ),
                    _choice(
                      '비교',
                      y,
                      Iterable.generate(right.length),
                      (i) => '${i + 1} · ${_address(right[i])}',
                      (v) => setState(() => y = v),
                    ),
                    OutlinedButton(
                      onPressed: edges.contains((left: x, right: y))
                          ? null
                          : () =>
                                setState(() => edges.add((left: x, right: y))),
                      child: const Text('선택한 두 구간 연결'),
                    ),
                  ],
                  TextField(
                    controller: reason,
                    maxLines: null,
                    decoration: const InputDecoration(
                      labelText: '판단 근거 (확정 필수)',
                    ),
                  ),
                  TextField(
                    controller: memo,
                    maxLines: null,
                    decoration: const InputDecoration(labelText: '메모'),
                  ),
                  TextField(
                    controller: change,
                    maxLines: null,
                    decoration: const InputDecoration(
                      labelText: '변경 또는 충돌 결정 이유',
                    ),
                  ),
                  if (saving) const LinearProgressIndicator(),
                  Wrap(
                    spacing: 8,
                    children: [
                      for (final action in [
                        AlignmentAction.draft,
                        AlignmentAction.hold,
                        AlignmentAction.confirm,
                      ])
                        FilledButton(
                          onPressed: () => save(action),
                          child: Text(action.title),
                        ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

class _Excerpt extends StatefulWidget {
  final AlignmentRepository repo;
  final AlignmentSpan span;
  _Excerpt(this.repo, this.span) : super(key: ValueKey(span));
  @override
  State<_Excerpt> createState() => _ExcerptState();
}

class _ExcerptState extends State<_Excerpt> {
  late final text = widget.repo.resolve(widget.span);
  @override
  Widget build(BuildContext context) => FutureBuilder(
    future: text,
    builder: (_, s) => Text(
      s.hasError
          ? '원문 변경 또는 누락 · 재검토 필요'
          : s.data?.units
                    .sublist(widget.span.start, widget.span.end)
                    .join(' ') ??
                '읽는 중',
    ),
  );
}

class _Picker extends StatefulWidget {
  final ScriptureRepository source;
  final ReadingBook initial;
  final int row;
  const _Picker(this.source, this.initial, this.row);
  @override
  State<_Picker> createState() => _PickerState();
}

class _PickerState extends State<_Picker> {
  late ReadingBook book = widget.initial;
  late int row = widget.row;
  Passage get v => book.rows[row];
  int start = 0;
  late int end = v.units.length;
  bool busy = false;
  void jump(int n) {
    setState(() {
      row = n;
      start = 0;
      end = v.units.length;
    });
  }

  Future<void> choose(String code) async {
    setState(() => busy = true);
    try {
      final next = await widget.source.load(book.edition, code);
      if (mounted) {
        book = next;
        jump(0);
      }
    } catch (e) {
      if (mounted) _error(context, e);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text('${book.edition} 구간 선택')),
    body: busy
        ? const Center(child: CircularProgressIndicator())
        : ListView(
            padding: const EdgeInsets.all(16),
            children: [
              _choice(
                '책',
                book.code,
                widget.source.books(book.edition),
                readerBookName,
                choose,
              ),
              _choice(
                '장',
                v.chapter,
                book.rows.map((p) => p.chapter).toSet(),
                (s) => s,
                (s) => jump(book.rows.indexWhere((p) => p.chapter == s)),
              ),
              _choice(
                '절',
                row,
                Iterable<int>.generate(
                  book.rows.length,
                ).where((i) => book.rows[i].chapter == v.chapter),
                (i) =>
                    '${book.rows[i].label} · ${book.rows[i].occurrence}번째 · ${book.rows[i].status}',
                jump,
              ),
              if (v.units.isEmpty)
                const Text('선택할 본문이 없습니다.')
              else ...[
                _choice(
                  '시작',
                  start,
                  Iterable.generate(v.units.length),
                  (n) => '${n + 1}  ${v.units[n]}',
                  (n) => setState(() {
                    start = n;
                    if (end <= n) end = n + 1;
                  }),
                ),
                _choice(
                  '끝',
                  end,
                  Iterable.generate(
                    v.units.length - start,
                    (i) => start + i + 1,
                  ),
                  (n) => '$n  ${v.units[n - 1]}',
                  (n) => setState(() => end = n),
                ),
                SelectableText(v.units.sublist(start, end).join(' ')),
                FilledButton(
                  onPressed: () => Navigator.pop(
                    context,
                    captureSpan(book, row, start, end),
                  ),
                  child: const Text('구간 선택'),
                ),
              ],
            ],
          ),
  );
}
