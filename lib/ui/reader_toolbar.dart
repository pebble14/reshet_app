part of 'scripture_screen.dart';

class _ReaderToolbar extends StatelessWidget {
  const _ReaderToolbar({
    required this.reader,
    required this.layout,
    required this.onTab,
    required this.onColumns,
    required this.onSync,
    required this.onAdd,
  });
  final ReaderController reader;
  final ReaderLayout layout;
  final ValueChanged<int> onTab, onColumns;
  final VoidCallback onSync;
  final ValueChanged<String> onAdd;

  String _title(int i) {
    final p = reader.state.panes[i];
    return '${readingNames[p.book.edition]} · ${p.current.ref} · ${readerBookName(p.book.code)}';
  }

  Future<void> _list(BuildContext context) async {
    final state = reader.state;
    final selected = await showDialog<int>(
      context: context,
      builder: (ctx) => SimpleDialog(
        insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
        title: Text('열린 판본 ${state.panes.length}'),
        children: [
          SimpleDialogOption(
            onPressed: () => Navigator.pop(ctx, -1),
            child: const Text('장절 대응 관리'),
          ),
          for (final i in Iterable.generate(state.panes.length))
            SimpleDialogOption(
              key: ValueKey('reader-option-$i'),
              onPressed: () => Navigator.pop(ctx, i),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '${i + 1}. ${_title(i)}',
                    style: Theme.of(ctx).textTheme.titleMedium,
                  ),
                  Text(
                    [
                      if (i == reader.tab) '선택한 창',
                      layout.visible.contains(i) ? '현재 표시' : '숨김',
                      if (i == state.active) state.sync ? '동기화 출발' : '최근 선택 원문',
                    ].join(' · '),
                    style: Readability.status(ctx),
                  ),
                ],
              ),
            ),
          Align(
            alignment: Alignment.centerRight,
            child: TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('닫기'),
            ),
          ),
        ],
      ),
    );
    if (context.mounted &&
        selected != null &&
        reader.state.panes.length == state.panes.length) {
      if (selected == -1) {
        await showAlignment(context, reader);
        return;
      }
      onTab(selected);
    }
  }

  Future<void> _chooseColumns(BuildContext context) async {
    final count = await showDialog<int>(
      context: context,
      builder: (ctx) => SimpleDialog(
        insetPadding: const EdgeInsets.all(16),
        title: const Text('화면 배치'),
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 8),
            child: Text('현재 ${layout.visible.length}칸 · ${layout.reason}'),
          ),
          for (int n = 1; n <= 4; n++)
            SimpleDialogOption(
              key: ValueKey('reader-columns-$n'),
              onPressed: () => Navigator.pop(ctx, n),
              child: Row(
                children: [
                  Icon(
                    n == layout.preferred
                        ? Icons.radio_button_checked
                        : Icons.radio_button_off,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      '$n칸 보기${n == layout.preferred ? " · 선택됨" : ""}',
                    ),
                  ),
                ],
              ),
            ),
          const Padding(
            padding: EdgeInsets.symmetric(horizontal: 24, vertical: 8),
            child: Text(
              '창을 줄여도 판본은 닫히지 않습니다. 이 화면을 열어 둔 동안 공간이 생기면 선택한 배치로 돌아옵니다.',
            ),
          ),
          Align(
            alignment: Alignment.centerRight,
            child: TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('닫기'),
            ),
          ),
        ],
      ),
    );
    if (context.mounted && count != null) onColumns(count);
  }

  @override
  Widget build(BuildContext context) {
    final panes = reader.state.panes;
    final mode = reader.state.mode;
    final scale =
        MediaQuery.textScalerOf(
          context,
        ).scale(16 * Readability.of(context).factor) /
        16;
    return LayoutBuilder(
      builder: (context, box) {
        final compact = box.maxWidth < 880 * scale;
        final quick = box.maxWidth >= (670 + 165 * panes.length) * scale;
        Widget control(
          String label,
          String hint,
          IconData icon,
          VoidCallback action, {
          String? badge,
        }) {
          if (compact) {
            return IconButton(
              tooltip: hint,
              onPressed: action,
              icon: badge == null
                  ? Icon(icon)
                  : Badge(label: Text(badge), child: Icon(icon)),
            );
          }
          return Tooltip(
            message: hint,
            child: TextButton.icon(
              onPressed: action,
              icon: Icon(icon),
              label: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis),
            ),
          );
        }

        final current = layout.visible.length;
        final add = PopupMenuButton<String>(
          tooltip: '비교 판본 추가',
          itemBuilder: (_) => _editions(),
          onSelected: onAdd,
          child: compact
              ? const SizedBox.square(dimension: 48, child: Icon(Icons.add))
              : const Padding(
                  padding: EdgeInsets.all(12),
                  child: Text('＋ 비교 판본'),
                ),
        );
        return Row(
          mainAxisAlignment: compact
              ? MainAxisAlignment.spaceEvenly
              : MainAxisAlignment.center,
          children: [
            control(
              mode.label,
              '동기화 방식 선택',
              reader.state.sync ? Icons.sync : Icons.sync_disabled,
              onSync,
            ),
            control(
              '판본 ${panes.length}',
              '열린 판본 목록',
              Icons.list_alt,
              () => _list(context),
              badge: '${panes.length}',
            ),
            control(
              layout.reduced
                  ? '$current칸 / ${layout.preferred}칸'
                  : '$current칸 보기',
              '화면 배치',
              Icons.view_column_outlined,
              () => _chooseColumns(context),
              badge: '$current',
            ),
            if (quick)
              for (final i in Iterable.generate(panes.length))
                Flexible(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 3),
                    child: ChoiceChip(
                      tooltip: _title(i),
                      selected: layout.visible.contains(i),
                      label: Text(
                        _title(i),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      onSelected: (_) => onTab(i),
                    ),
                  ),
                ),
            add,
            if (box.maxWidth >= 260)
              control(
                '장절 대응',
                '장절 대응',
                Icons.add_link,
                () => showAlignment(context, reader),
              ),
          ],
        );
      },
    );
  }
}
