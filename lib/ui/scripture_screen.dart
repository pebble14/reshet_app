import 'package:flutter/material.dart';
import 'scripture_reading.dart';
import 'readability.dart';
import 'reader_book_names.dart';
import 'package:flutter/services.dart';
import '../data/repositories/scripture_repository.dart';
import 'reader_controller.dart';
import 'alignment_screen.dart';
import 'reader_layout.dart';
import '../data/repositories/reader_preferences.dart';
import 'reader_word_sheet.dart';
import 'translation_workspace.dart';
import 'user_manual.dart';
import 'translation_research.dart';

part 'reader_toolbar.dart';

class ScriptureScreen extends StatefulWidget {
  const ScriptureScreen({super.key, this.repository}) : entry = null;
  const ScriptureScreen.fromOccurrence({
    super.key,
    required ScriptureRepository source,
    required ReaderPane initial,
  }) : repository = source,
       entry = initial;
  final ReaderPane? entry;
  final ScriptureRepository? repository;
  @override
  State<ScriptureScreen> createState() => _ScriptureScreenState();
}

class _ScriptureScreenState extends State<ScriptureScreen> {
  late final ReaderController reader;
  final _deckKey = GlobalKey();
  final _recent = <int>[];
  int _preferred = 2;

  void _show(int i) {
    _recent
      ..remove(i)
      ..insert(0, i);
    setState(() => tab = i);
  }

  void _close(int i) {
    final old = tab;
    _recent.remove(i);
    for (int j = 0; j < _recent.length; j++) {
      if (_recent[j] > i) _recent[j]--;
    }
    reader.close(i);
    final next = old == i
        ? (_recent.firstOrNull ?? 0)
        : old > i
        ? old - 1
        : old;
    _show(next.clamp(0, reader.state.panes.length - 1));
  }

  Future<void> _add(String edition) async {
    final n = reader.state.panes.length;
    await reader.open(n, edition);
    if (mounted && reader.state.panes.length == n + 1) _show(n);
  }

  int? _translationPane() {
    final deck = _deckKey.currentWidget;
    return deck is _ReaderDeck ? deck.layout.translationIndex : null;
  }

  int get tab => reader.tab;
  set tab(int value) {
    reader.tab = value;
    reader.persist();
  }

  double get size =>
      Readability.controller(context)?.sizes.original.toDouble() ?? reader.size;
  set size(double value) {
    final store = Readability.controller(context);
    if (store == null) {
      setState(() => reader.size = value.clamp(15, 35));
      reader.persist();
      return;
    }
    store
        .apply(store.sizes.withValues(original: value.round().clamp(15, 35)))
        .then((ok) {
          if (!mounted) return;
          if (!ok) {
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(content: Text('원문 글자 크기를 저장하지 못했습니다.')),
            );
            return;
          }
          reader.size = store.sizes.original.toDouble();
          reader.persist();
        });
  }

  @override
  void initState() {
    super.initState();
    if (widget.entry case final ReaderPane initial) {
      reader = ReaderController.fromOccurrence(widget.repository!, initial);
      return;
    }
    reader = ReaderController(
      widget.repository ?? ScriptureRepository.portable(),
      preferences: widget.repository == null ? ReaderPreferences() : null,
    );
    _start();
  }

  Future<void> _start() async {
    await reader.start();
    if (mounted && reader.offerSyncChoice) {
      await _chooseSync(upgrade: true);
    }
  }

  Future<void> _chooseSync({bool upgrade = false}) async {
    final result = await showDialog<ReaderSync>(
      context: context,
      builder: (ctx) => SimpleDialog(
        title: Text(upgrade ? '동기화 방식 안내' : '동기화 방식'),
        insetPadding: const EdgeInsets.all(16),
        children: [
          if (upgrade)
            const Padding(
              padding: EdgeInsets.fromLTRB(24, 4, 24, 12),
              child: Text(
                '현재 확인된 대응만 사용합니다. SBLGNT·RP 기본판·WEB 신약과 OSHB·WEB 구약 일부 장은 같은 장절로도 이동할 수 있습니다.',
              ),
            ),
          for (final mode in ReaderSync.values)
            SimpleDialogOption(
              onPressed: () => Navigator.pop(ctx, mode),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(
                    reader.state.mode == mode
                        ? Icons.radio_button_checked
                        : Icons.radio_button_off,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          mode.label,
                          style: Theme.of(ctx).textTheme.titleMedium,
                        ),
                        Text(switch (mode) {
                          ReaderSync.off => '판본마다 따로 읽습니다.',
                          ReaderSync.verified => '본문 대응을 확인한 구간으로만 이동합니다.',
                          ReaderSync.address =>
                            '확인된 대응을 먼저 찾습니다. SBLGNT·RP 기본판·WEB 신약과 OSHB·WEB 구약 일부 장은 같은 장절의 위치만 안내합니다. 장절 구분이 불확실하면 위치를 유지합니다.',
                        }),
                      ],
                    ),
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
    if (mounted && (upgrade || result != null)) {
      await reader.setSync(result ?? reader.state.mode);
    }
  }

  @override
  void dispose() {
    reader.persist();
    reader.dispose();
    super.dispose();
  }

  void back() {
    reader.back();
    _recent.clear();
    _show(reader.state.active);
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: reader,
    builder: (context, _) {
      final panes = reader.state.panes;

      return TranslationWorkspace(
        translationPane: _translationPane,
        reader: reader,
        appBar: (start, browse) => AppBar(
          title: Text(widget.entry == null ? '원문 읽기' : '용례 원문'),
          actions: [
            IconButton(
              tooltip: '읽기·번역 도움말',
              icon: const Icon(Icons.help_outline),
              onPressed: () => showUserManual(context, chapter: 5),
            ),
            if (widget.entry == null) ...[
              if (MediaQuery.sizeOf(context).width >= 640)
                TextButton.icon(
                  onPressed: start,
                  icon: const Icon(Icons.edit_note),
                  label: const Text('번역 시작'),
                )
              else
                IconButton(
                  tooltip: '번역 시작',
                  onPressed: start,
                  icon: const Icon(Icons.edit_note),
                ),
              IconButton(
                tooltip: '내 번역',
                onPressed: browse,
                icon: const Icon(Icons.folder_open_outlined),
              ),
            ],
            IconButton(
              tooltip: '선택 복귀',
              onPressed: reader.canBack ? back : null,
              icon: const Icon(Icons.undo),
            ),
            IconButton(
              tooltip: '글자 축소',
              onPressed:
                  size > 15 &&
                      !(Readability.controller(context)?.saving ?? false)
                  ? () => size -= 2
                  : null,
              icon: const Icon(Icons.text_decrease),
            ),
            IconButton(
              tooltip: '글자 확대',
              onPressed:
                  size < 35 &&
                      !(Readability.controller(context)?.saving ?? false)
                  ? () => size += 2
                  : null,
              icon: const Icon(Icons.text_increase),
            ),
          ],
        ),
        body: panes.isEmpty
            ? Center(
                child: reader.error == null
                    ? const CircularProgressIndicator()
                    : Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(reader.error!),
                          TextButton(
                            onPressed: _start,
                            child: const Text('다시 읽기'),
                          ),
                        ],
                      ),
              )
            : LayoutBuilder(
                builder: (context, box) {
                  final scaler = MediaQuery.textScalerOf(context);
                  final layout = ReaderLayout.resolve(
                    width: box.maxWidth,
                    height: box.maxHeight,
                    generalScale:
                        scaler.scale(16 * Readability.of(context).factor) / 16,
                    original: scaler.scale(size),
                    preferred: _preferred,
                    count: panes.length,
                    tab: tab,
                    active: reader.state.active,
                    recent: _recent,
                  );
                  return Column(
                    children: [
                      if (reader.restoreNotice != null || reader.error != null)
                        ConstrainedBox(
                          constraints: const BoxConstraints(maxHeight: 72),
                          child: SingleChildScrollView(
                            child: Column(
                              children: [
                                if (reader.restoreNotice != null)
                                  Text(reader.restoreNotice!),
                                if (reader.error != null)
                                  Text(
                                    reader.error!,
                                    style: TextStyle(
                                      color: Theme.of(
                                        context,
                                      ).colorScheme.error,
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        ),
                      _ReaderToolbar(
                        reader: reader,
                        layout: layout,
                        onTab: _show,
                        onColumns: (n) => setState(() => _preferred = n),
                        onSync: _chooseSync,
                        onAdd: _add,
                      ),
                      Expanded(
                        child: _ReaderDeck(
                          key: _deckKey,
                          layout: layout,
                          reader: reader,
                          size: size,
                          onClose: _close,
                        ),
                      ),
                    ],
                  );
                },
              ),
      );
    },
  );
}

List<PopupMenuEntry<String>> _editions() => [
  for (final e in readingNames.entries)
    PopupMenuItem(value: e.key, child: Text(e.value)),
];

class _ReaderDeck extends StatelessWidget {
  const _ReaderDeck({
    super.key,
    required this.layout,
    required this.reader,
    required this.size,
    required this.onClose,
  });
  final ReaderLayout layout;
  final ReaderController reader;
  final double size;
  final ValueChanged<int> onClose;
  @override
  Widget build(BuildContext context) => Row(
    children: [
      for (final i in layout.visible)
        Expanded(
          key: ValueKey('reader-pane-$i'),
          child: _BookPane(
            reader: reader,
            i: i,
            fontSize: size,
            compactHeight: layout.compactHeight,
            onClose: () => onClose(i),
          ),
        ),
    ],
  );
}

class _BookPane extends StatelessWidget {
  const _BookPane({
    required this.reader,
    required this.i,
    required this.fontSize,
    required this.onClose,
    required this.compactHeight,
  });
  final ReaderController reader;
  final int i;
  final double fontSize;
  final bool compactHeight;
  final VoidCallback onClose;
  Future<void> choose(BuildContext context, bool append) async {
    final original = pane;
    final result = await showDialog<(int, int)>(
      context: context,
      builder: (_) => _RangeDialog(pane: original, append: append),
    );
    if (result == null ||
        !context.mounted ||
        i >= reader.state.panes.length ||
        pane != original) {
      return;
    }
    await reader.chooseRange(i, result.$1, result.$2, append: append);
  }

  ReaderPane get pane => reader.state.panes[i];
  ReadingBook get book => pane.book;
  Widget picker<T extends Object>(
    String label,
    String name,
    Map<T, String> options,
    ValueChanged<T> select,
  ) => PopupMenuButton<T>(
    tooltip: label,
    onSelected: select,
    itemBuilder: (_) => [
      for (final e in options.entries)
        PopupMenuItem(value: e.key, child: Text(e.value)),
    ],
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
      child: Text(
        '$name ▾',
        style: const TextStyle(fontWeight: FontWeight.w600),
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final b = book, p = pane;
    final theme = Theme.of(context);
    final active = reader.state.active == i;
    final rows = p.visibleRows;
    final chapters = {for (final v in b.rows) v.chapter: v.chapter};
    final scale = MediaQuery.textScalerOf(context);
    final g = scale.scale(16 * Readability.of(context).factor) / 16;
    final word =
        active &&
        p.marks.length == 1 &&
        p.marks.single.end - p.marks.single.start == 1;
    return LayoutBuilder(
      builder: (context, area) {
        final compact = compactHeight || area.maxHeight < 540 || g > 1.2;
        final reserve = scale.scale(fontSize) * 3.3 + 50 * g + 28;
        final wordHeight = word ? (compact ? 68.0 : 112.0) : 0.0;
        final controls =
            (area.maxHeight - reserve - wordHeight - (compact ? 0 : 64)).clamp(
              68.0,
              area.maxHeight.clamp(68.0, 480.0),
            );
        final small = area.maxWidth < 330 * g;
        return Card(
          clipBehavior: Clip.antiAlias,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
            side: BorderSide(
              color: active ? theme.colorScheme.primary : theme.dividerColor,
            ),
          ),
          child: Column(
            children: [
              ConstrainedBox(
                constraints: BoxConstraints(maxHeight: controls),
                child: SingleChildScrollView(
                  primary: false,
                  child: Column(
                    children: [
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 8),
                        child: Row(
                          children: [
                            Expanded(
                              child: Align(
                                alignment: Alignment.centerLeft,
                                child: picker(
                                  '판본',
                                  readingNames[b.edition]!,
                                  readingNames,
                                  (key) => reader.open(i, key),
                                ),
                              ),
                            ),
                            IconButton(
                              tooltip: '자료 정보',
                              onPressed: () => showDialog<void>(
                                context: context,
                                builder: (context) => AlertDialog(
                                  title: Text(readingNames[b.edition]!),
                                  content: SingleChildScrollView(
                                    child: Column(
                                      mainAxisSize: MainAxisSize.min,
                                      crossAxisAlignment:
                                          CrossAxisAlignment.stretch,
                                      children: [
                                        Text(
                                          '${readerBookName(b.code)} · ${b.code}',
                                          style: Readability.status(context),
                                        ),
                                        const SizedBox(height: 12),
                                        EditionSource(b),
                                      ],
                                    ),
                                  ),
                                  actions: [
                                    TextButton(
                                      onPressed: () => Navigator.pop(context),
                                      child: const Text('닫기'),
                                    ),
                                  ],
                                ),
                              ),
                              icon: const Icon(Icons.info_outline),
                            ),
                            if (i > 0)
                              IconButton(
                                tooltip: '비교 창 닫기',
                                onPressed: onClose,
                                icon: const Icon(Icons.close),
                              ),
                          ],
                        ),
                      ),
                      Wrap(
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          IconButton(
                            tooltip: '이전 절',
                            onPressed: () => reader.step(i, -1),
                            icon: const Icon(Icons.chevron_left),
                          ),
                          picker(
                            '책',
                            readerBookName(b.code),
                            {
                              for (final code in reader.repo.books(b.edition))
                                code: readerBookName(code),
                            },
                            (code) => reader.open(i, b.edition, code),
                          ),
                          picker(
                            '장',
                            '${p.current.chapter}장',
                            chapters,
                            (c) => reader.select(
                              i,
                              b.rows.indexWhere((r) => r.chapter == c),
                              append:
                                  HardwareKeyboard.instance.isControlPressed,
                            ),
                          ),
                          picker(
                            '절 또는 표제',
                            p.current.label,
                            {
                              for (final (j, r) in b.rows.indexed)
                                if (r.chapter == p.current.chapter) j: r.label,
                            },
                            (j) => reader.select(
                              i,
                              j,
                              append:
                                  HardwareKeyboard.instance.isControlPressed,
                            ),
                          ),
                          IconButton(
                            tooltip: '다음 절',
                            onPressed: () => reader.step(i, 1),
                            icon: const Icon(Icons.chevron_right),
                          ),
                        ],
                      ),
                      SizedBox(
                        height: g > 1.25 ? 54 : 42,
                        child: Row(
                          children: [
                            if (small)
                              IconButton(
                                tooltip: '선택 추가',
                                icon: const Icon(Icons.playlist_add),
                                onPressed: () => choose(context, true),
                              )
                            else
                              TextButton(
                                onPressed: () => choose(context, true),
                                child: const Text('선택 추가'),
                              ),
                            if (small)
                              IconButton(
                                tooltip: '범위 읽기',
                                icon: const Icon(Icons.menu_book_outlined),
                                onPressed: () => choose(context, false),
                              )
                            else
                              TextButton(
                                onPressed: () => choose(context, false),
                                child: const Text('범위 읽기'),
                              ),
                            if (p.marks.isNotEmpty) ...[
                              Expanded(
                                child: ListView.separated(
                                  scrollDirection: Axis.horizontal,
                                  itemCount: p.marks.length,
                                  separatorBuilder: (_, _) =>
                                      const SizedBox(width: 4),
                                  itemBuilder: (_, n) {
                                    final part = p.marks[n];
                                    final v = b.rows[part.row];
                                    final suffix =
                                        part.start == 0 &&
                                            part.end == v.units.length
                                        ? ''
                                        : ' · ${part.start + 1}~${part.end}';
                                    return InputChip(
                                      label: Text('${v.ref}$suffix'),
                                      onPressed: () => reader.select(
                                        i,
                                        part.row,
                                        keep: true,
                                        focus: true,
                                      ),
                                      onDeleted: () =>
                                          reader.removeSelection(i, part),
                                      deleteButtonTooltipMessage: '${v.ref} 해제',
                                    );
                                  },
                                ),
                              ),
                              IconButton(
                                tooltip: '전체 해제',
                                onPressed: () => reader.removeSelection(i),
                                icon: const Icon(Icons.clear_all),
                              ),
                            ],
                          ],
                        ),
                      ),
                      if (p.status.isNotEmpty)
                        ConstrainedBox(
                          constraints: const BoxConstraints(maxHeight: 112),
                          child: SingleChildScrollView(
                            child: Column(
                              children: [
                                if (p.status.isNotEmpty)
                                  PassageStatus(p.status),
                                if (p.groups.isNotEmpty) ...[
                                  const Text('비교용 강조입니다. 번역할 원문을 직접 선택하세요.'),
                                  if (p.groups.length > 1)
                                    Wrap(
                                      children: [
                                        for (final (n, g) in p.groups.indexed)
                                          TextButton(
                                            onPressed: g.book == p.book
                                                ? null
                                                : () => reader.showGroup(i, n),
                                            child: Text(
                                              '${readerBookName(g.book.code)} · ${g.ranges.length}구간',
                                            ),
                                          ),
                                      ],
                                    ),
                                ],
                                if (p.addressRows.length > 1)
                                  Wrap(
                                    children: [
                                      for (final r in p.addressRows)
                                        TextButton(
                                          onPressed: () =>
                                              reader.focusAddress(i, r),
                                          child: Text(b.rows[r].ref),
                                        ),
                                    ],
                                  ),
                                if (p.status == '대응 미확인')
                                  const Text('확인된 연결이 없어 현재 위치를 유지합니다.'),
                                if (p.status == '부분 대응')
                                  const Text('확인된 범위만 강조했습니다.'),
                                if (p.candidates.isNotEmpty)
                                  const Text(
                                    '선택이 확인된 구간의 일부입니다. 후보를 열거나 전체 범위를 선택하세요.',
                                  ),
                                for (final part in p.candidates)
                                  FilledButton(
                                    style: FilledButton.styleFrom(
                                      backgroundColor:
                                          theme.colorScheme.tertiaryContainer,
                                      foregroundColor:
                                          theme.colorScheme.onTertiaryContainer,
                                    ),
                                    onPressed: () => reader.select(
                                      i,
                                      part.row,
                                      book: p.candidateBook,
                                      start: part.start,
                                      end: part.end,
                                    ),
                                    child: Text(
                                      '후보 열기 · ${readerBookName(p.candidateBook!.code)} ${p.candidateBook!.rows[part.row].ref}',
                                    ),
                                  ),
                                if (p.proof.isNotEmpty) Text(p.proof),
                              ],
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
              const Divider(height: 1),
              Expanded(
                child: _PositionedList(
                  key: ObjectKey(p),
                  reader: reader,
                  pane: p,
                  rows: rows,
                  index: i,
                  size: fontSize,
                ),
              ),
              if (word)
                ConstrainedBox(
                  constraints: BoxConstraints(maxHeight: wordHeight),
                  child: SingleChildScrollView(
                    primary: false,
                    child: Builder(
                      builder: (context) {
                        final mark = p.marks.single;
                        final verse = b.rows[mark.row];
                        final entries = verse.at(mark.start);
                        return ListTile(
                          dense: compact,
                          leading: small
                              ? null
                              : const Icon(Icons.menu_book_outlined),
                          title: Row(
                            children: [
                              Flexible(
                                child: Text(
                                  '단어 정보 · ',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                              Expanded(
                                child: Text(
                                  verse.units[mark.start],
                                  textDirection: editionDirection(b.edition),
                                  textAlign: TextAlign.left,
                                  style: originalStyle(context, size: fontSize),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                            ],
                          ),
                          subtitle: Text(
                            entries.isEmpty
                                ? '검증된 분석 없음 · 직접 검색'
                                : entries
                                      .map(
                                        (e) => [...e.numbers, e.code].join(' '),
                                      )
                                      .join(' / '),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          trailing: const Icon(Icons.expand_less),
                          onTap: () async {
                            final session = ResearchScope.of(context);
                            if (session != null && !await session.prepare()) {
                              return;
                            }
                            if (!context.mounted) return;
                            await showModalBottomSheet<void>(
                              context: context,
                              isScrollControlled: true,
                              showDragHandle: true,
                              builder: (_) => ResearchScope(
                                session: session,
                                child: FractionallySizedBox(
                                  heightFactor: .78,
                                  child: ReaderWordSheet(
                                    book: b,
                                    row: mark.row,
                                    position: mark.start,
                                  ),
                                ),
                              ),
                            );
                          },
                        );
                      },
                    ),
                  ),
                ),
              if (!compact)
                Padding(
                  padding: const EdgeInsets.all(8),
                  child: Text(
                    '절 번호로 선택 · Shift로 단어 범위 · Ctrl로 절 추가',
                    style: theme.textTheme.bodySmall,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
            ],
          ),
        );
      },
    );
  }
}

class _PositionedList extends StatefulWidget {
  const _PositionedList({
    super.key,
    required this.reader,
    required this.pane,
    required this.rows,
    required this.index,
    required this.size,
  });
  final ReaderController reader;
  final ReaderPane pane;
  final List<int> rows;
  final int index;
  final double size;
  @override
  State<_PositionedList> createState() => _PositionedListState();
}

class _PositionedListState extends State<_PositionedList> {
  final focusKey = GlobalKey();
  @override
  void initState() {
    super.initState();
    if (identical(widget.pane, widget.reader.entry) &&
        widget.pane.marks.isNotEmpty) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        final ctx = focusKey.currentContext;
        if (mounted && ctx != null) {
          Scrollable.ensureVisible(
            ctx,
            alignmentPolicy: ScrollPositionAlignmentPolicy.keepVisibleAtEnd,
          );
        }
      });
    }
  }

  late final scroll = ScrollController(
    initialScrollOffset: widget.reader.offsets[widget.pane] ?? 0,
    keepScrollOffset: false,
  );
  @override
  void dispose() {
    scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      NotificationListener<ScrollEndNotification>(
        onNotification: (event) {
          if (event.depth == 0) {
            widget.reader.offsets[widget.pane] = event.metrics.pixels;
            widget.reader.persist();
          }
          return false;
        },
        child: CustomScrollView(
          controller: scroll,
          center: const ValueKey('current'),
          slivers: [
            SliverList.builder(
              itemCount: pivot,
              itemBuilder: (_, n) => line(pivot - 1 - n),
            ),
            SliverList.builder(
              key: const ValueKey('current'),
              itemCount: widget.rows.length - pivot,
              itemBuilder: (_, n) => line(pivot + n),
            ),
          ],
        ),
      );

  int get pivot => widget.rows.indexOf(widget.pane.row);
  Widget line(int n) {
    final j = widget.rows[n];
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12),
      child: Column(
        children: [
          if (n > 0 && widget.rows[n - 1] + 1 != j) const Text('⋯'),
          _Verse(
            reader: widget.reader,
            focusKey:
                identical(widget.pane, widget.reader.entry) &&
                    j == widget.pane.row
                ? focusKey
                : null,
            index: widget.index,
            row: j,
            size: widget.size,
          ),
        ],
      ),
    );
  }
}

class _Verse extends StatelessWidget {
  final GlobalKey? focusKey;
  const _Verse({
    this.focusKey,
    required this.reader,
    required this.index,
    required this.row,
    required this.size,
  });
  final ReaderController reader;
  final int index, row;
  final double size;
  @override
  Widget build(BuildContext context) {
    final p = reader.state.panes[index];
    final v = p.book.rows[row];
    final direction = editionDirection(p.book.edition);
    final marks = p.marks.where((m) => m.row == row);
    final comparison = p.highlights.where((m) => m.row == row);
    final keyboard = HardwareKeyboard.instance;
    void select(int token) {
      int start = token, end = token + 1;
      if (keyboard.isShiftPressed && marks.isNotEmpty) {
        final prev = marks.first;
        if (prev.start < start) start = prev.start;
        if (prev.end > end) end = prev.end;
      }
      reader.select(
        index,
        row,
        start: start,
        end: end,
        append: keyboard.isControlPressed,
      );
    }

    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Align(
            alignment: direction == TextDirection.rtl
                ? Alignment.centerRight
                : Alignment.centerLeft,
            child: TextButton(
              style: p.addressRows.contains(row)
                  ? TextButton.styleFrom(
                      side: BorderSide(
                        color: Theme.of(context).colorScheme.outline,
                      ),
                      backgroundColor: Theme.of(
                        context,
                      ).colorScheme.surfaceContainerHigh,
                    )
                  : null,
              onPressed: () =>
                  reader.select(index, row, append: keyboard.isControlPressed),
              child: Text(
                '${readerBookName(p.book.code)} ${v.ref}',
                style: TextStyle(
                  fontWeight: p.row == row
                      ? FontWeight.bold
                      : FontWeight.normal,
                ),
              ),
            ),
          ),
          if (v.order == 'source') const PassageStatus('원자료 순서 · 판본 어순 미확인'),
          if (v.order == 'moved') const Text('판본 어순 반영'),
          if (v.units.isEmpty)
            PassageStatus(v.status)
          else
            Directionality(
              textDirection: direction,
              child: Wrap(
                spacing: size * .24,
                runSpacing: 4,
                children: [
                  for (final (j, text) in v.units.indexed)
                    PassageToken(
                      text,
                      p.book.edition,
                      key:
                          focusKey != null &&
                              marks.isNotEmpty &&
                              marks.first.start == j
                          ? focusKey
                          : null,
                      mark: marks.any((m) => m.start <= j && j < m.end)
                          ? p.row == row
                                ? TokenMark.selected
                                : TokenMark.related
                          : comparison.any((m) => m.start <= j && j < m.end)
                          ? TokenMark.related
                          : TokenMark.none,
                      size: size,
                      tapKey: ValueKey('token-$index-$row-$j'),
                      onTap: () => select(j),
                    ),
                ],
              ),
            ),
          if (v.notes.isNotEmpty)
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                icon: const Icon(Icons.notes),
                label: Text('각주 열기 (${v.notes.length})'),
                onPressed: () => showDialog<void>(
                  context: context,
                  builder: (context) => AlertDialog(
                    title: Text('${readerBookName(p.book.code)} ${v.ref} · 각주'),
                    content: SingleChildScrollView(
                      child: SelectableText(v.notes.join('\n\n')),
                    ),
                    actions: [
                      TextButton(
                        onPressed: () => Navigator.pop(context),
                        child: const Text('닫기'),
                      ),
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _RangeDialog extends StatefulWidget {
  const _RangeDialog({required this.pane, required this.append});
  final ReaderPane pane;
  final bool append;
  @override
  State<_RangeDialog> createState() => _RangeDialogState();
}

class _RangeDialogState extends State<_RangeDialog> {
  late int first = widget.pane.row;
  late int last = first;
  late bool single = widget.append;
  List<Passage> get rows => widget.pane.book.rows;
  late final chapters = rows.map((r) => r.chapter).toSet();
  Widget endpoint(String name, int row, ValueChanged<int> change) {
    final v = rows[row];
    return Wrap(
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: 12,
      children: [
        Text(name),
        DropdownButton<String>(
          key: ValueKey('$name 장'),
          value: v.chapter,
          items: [
            for (final ch in chapters)
              DropdownMenuItem(value: ch, child: Text('$ch장')),
          ],
          onChanged: (ch) => change(rows.indexWhere((r) => r.chapter == ch)),
        ),
        DropdownButton<int>(
          key: ValueKey('$name 절'),
          value: row,
          items: [
            for (final (j, r) in rows.indexed)
              if (r.chapter == v.chapter)
                DropdownMenuItem(value: j, child: Text(r.label)),
          ],
          onChanged: (j) => change(j!),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final end = single ? first : last;
    return AlertDialog(
      title: Text(
        '${readerBookName(widget.pane.book.code)} · ${widget.append ? "선택 추가" : "범위 읽기"}',
      ),
      scrollable: true,
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(widget.append ? '기존 선택에 추가합니다.' : '기존 선택을 지정한 범위로 바꿉니다.'),
          endpoint(
            '시작',
            first,
            (j) => setState(() {
              first = j;
              if (single || last < first) last = j;
            }),
          ),
          CheckboxListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('한 절만'),
            value: single,
            onChanged: (v) => setState(() {
              single = v!;
              if (single) last = first;
            }),
          ),
          if (!single) endpoint('끝', last, (j) => setState(() => last = j)),
          Text(
            end < first
                ? '끝을 시작 이후로 지정하세요.'
                : '${rows[first].ref} ~ ${rows[end].ref} · ${end - first + 1}개',
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('취소'),
        ),
        FilledButton(
          onPressed: end < first
              ? null
              : () => Navigator.pop(context, (first, end)),
          child: Text(widget.append ? '추가' : '읽기'),
        ),
      ],
    );
  }
}
