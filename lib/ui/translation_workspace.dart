import 'dart:async';
import 'dart:convert';
import 'dart:ui' show AppExitResponse;
import 'package:flutter/material.dart';
import 'readability.dart';
import 'translation_notice.dart';
import 'package:flutter/services.dart';
import '../data/models/translation.dart';
import '../data/repositories/translation_preferences.dart';
import '../data/repositories/scripture_repository.dart';
import '../data/repositories/translation_repository.dart';
import 'reader_book_names.dart';
import 'reader_controller.dart';
import 'translation_controller.dart';
import 'translation_research.dart';
import 'translation_review.dart';
import 'translation_export_dialog.dart';

List<TranslationRange> translationSelection(ReaderPane pane) {
  final b = pane.book;
  if (b.edition == 'WEB') {
    throw const ReaderError('WEB은 비교용입니다. 원문 판본에서 범위를 선택하세요.');
  }
  final marks = pane.marks.isEmpty ? [pane.whole(pane.row)] : pane.marks;
  return marks.map((m) {
    final v = b.rows[m.row];
    if (v.units.isEmpty ||
        m.start < 0 ||
        m.end > v.units.length ||
        m.end <= m.start) {
      throw ReaderError('${v.ref} · ${v.status} · 본문이 있는 구간만 선택하세요.');
    }
    final whole = m.start == 0 && m.end == v.units.length;
    return (
      edition: b.edition,
      version: b.version,
      parsing: b.parsing,
      book: b.code,
      chapter: v.chapter,
      verse: v.verse,
      occurrence: v.occurrence,
      start: whole ? null : m.start,
      end: whole ? null : m.end,
      reading: readingNames[b.edition]!,
      reference: jsonEncode([
        b.source,
        v.ref,
        v.order,
        if (v.references.isNotEmpty) v.references.sublist(m.start, m.end),
      ]),
      citation: false,
    );
  }).toList();
}

String _label(List<TranslationRange> ranges) {
  final r = ranges.first;
  final refs = ranges
      .map((v) {
        final repeat = v.occurrence > 1 ? ' (${v.occurrence})' : '';
        final part = v.start == null ? '' : ' [${v.start! + 1}–${v.end}]';
        return '${v.chapter}:${v.verse}$repeat$part';
      })
      .join(', ');
  return '${r.reading} · ${readerBookName(r.book)} $refs';
}

class TranslationWorkspace extends StatefulWidget {
  const TranslationWorkspace({
    super.key,
    required this.reader,
    required this.appBar,
    required this.body,
    this.repository = const TranslationRepository(),
  });
  final ReaderController reader;
  final PreferredSizeWidget Function(VoidCallback? start, VoidCallback? browse)
  appBar;
  final Widget body;
  final TranslationRepository repository;
  @override
  State<TranslationWorkspace> createState() => _WorkspaceState();
}

class _WorkspaceState extends State<TranslationWorkspace> {
  final input = TextEditingController();
  final focus = FocusNode();
  final positions = TranslationPreferences();
  late final library = TranslationController(widget.repository);
  late final AppLifecycleListener lifecycle;
  AppLifecycleListener _listen() => AppLifecycleListener(
    onExitRequested: () async =>
        await finish() ? AppExitResponse.exit : AppExitResponse.cancel,
    onInactive: () {
      if (editor != null && !busy) unawaited(finish());
    },
  );
  ReaderController get reader => widget.reader;
  TranslationController? editor;
  List<TranslationRange> ranges = [];
  double fraction = .34;
  bool busy = false;
  bool full = false;
  String? notice;
  String lastBody = '';
  TextSelection lastSelection = const TextSelection.collapsed(offset: 0);
  @override
  void initState() {
    super.initState();
    lifecycle = _listen();
    input.addListener(changed);
  }

  @override
  void dispose() {
    lifecycle.dispose();
    input.dispose();
    focus.dispose();
    library.dispose();
    editor?.dispose();
    super.dispose();
  }

  void message(String text) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(text)));
  }

  void changed() {
    final c = editor;
    if (c == null) return;
    final v = input.value;
    final selection = v.selection.isValid ? v.selection : lastSelection;
    final bodyChanged = lastBody != v.text;
    if (!bodyChanged && selection == lastSelection) return;
    lastBody = v.text;
    lastSelection = selection;
    if (!bodyChanged &&
        (c.text == null ||
            (c.direct && c.status == DraftSaveStatus.saved) ||
            c.status == DraftSaveStatus.idle && !initialPending)) {
      return;
    }
    final old = c.text;
    c.edit(
      TranslationText(
        body: v.text,
        ranges: ranges,
        evidence: old?.evidence ?? [],
        question: old?.question ?? '',
        reason: old?.reason ?? '',
      ),
      cursor: selection.extentOffset.clamp(0, v.text.length),
      anchor: selection.baseOffset.clamp(0, v.text.length),
    );
  }

  bool initialPending = false;
  Future<bool> finish({bool manual = false, TranslationStatus? target}) async {
    final c = editor;
    if (c == null) return true;
    final ok = await c.flush(commit: manual ? TranslationStatus.draft : target);
    if (!ok ||
        c.status == DraftSaveStatus.dirty ||
        c.status == DraftSaveStatus.failed) {
      return false;
    }
    if (c.text != null &&
        (c.direct || c.status == DraftSaveStatus.idle && !initialPending)) {
      try {
        await positions.saveCaret(
          c.unit,
          c.generation,
          lastSelection.baseOffset,
          lastSelection.extentOffset,
        );
      } catch (_) {
        message('본문은 저장됐지만 편집 위치를 기억할 수 없습니다.');
      }
    }
    return mounted && identical(c, editor) && c.status != DraftSaveStatus.dirty;
  }

  Future<void> close() async {
    if (busy) return;
    setState(() => busy = true);
    final ok = await finish();
    if (!mounted) return;
    setState(() {
      busy = false;
      if (ok) {
        editor?.dispose();
        editor = null;
        full = false;
        notice = null;
        focus.unfocus();
      }
    });
  }

  void begin(
    List<TranslationRange> next, {
    TranslationState? state,
    TextSelection? caret,
  }) {
    final c = TranslationController(widget.repository, initial: state);
    ranges = next;
    initialPending = state?.pending ?? false;
    lastBody = state?.text.body ?? '';
    lastSelection =
        caret ??
        TextSelection(
          baseOffset: state?.anchor ?? 0,
          extentOffset: state?.cursor ?? 0,
        );
    editor?.dispose();
    editor = null;
    input.value = TextEditingValue(text: lastBody, selection: lastSelection);
    setState(() {
      editor = c;
      full = reader.state.panes.isEmpty;
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && editor == c) focus.requestFocus();
    });
  }

  Future<void> start() async {
    final panes = reader.state.panes;
    if (panes.isEmpty || editor != null) return;
    final narrow = MediaQuery.sizeOf(context).width < 880;
    final selected = reader.tab.clamp(0, panes.length - 1);
    final active = reader.state.active;
    final i = narrow || active != 0 && active != (selected == 0 ? 1 : selected)
        ? selected
        : active;
    final pane = panes[i];
    try {
      final next = translationSelection(pane);
      final yes = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('채택 원전과 번역 범위'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  pane.marks.isEmpty
                      ? '현재 절 전체를 번역합니다.'
                      : '선택한 ${next.length}개 구간을 한 번역으로 작성합니다.',
                ),
                const SizedBox(height: 12),
                Text(_label(next)),
                const SizedBox(height: 12),
                const Text('비교 판본이나 선택 위치를 바꿔도 이 범위는 유지됩니다.'),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('취소'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('작성하기'),
            ),
          ],
        ),
      );
      if (mounted && yes == true) begin(next);
    } on ReaderError catch (e) {
      message(e.message);
    }
  }

  Future<void> locate() async {
    final first = ranges.first;
    try {
      final book = await reader.repo.load(first.edition, first.book);
      if (!mounted) return;
      final marks = <SpanRange>[];
      for (final r in ranges) {
        final row = book.find(r.chapter, r.verse, r.occurrence);
        if (r.version != book.version ||
            r.parsing != book.parsing ||
            r.edition != book.edition ||
            r.book != book.code ||
            row < 0) {
          throw const ReaderError('판본 또는 위치 변경');
        }
        final v = book.rows[row];
        final start = r.start ?? 0, end = r.end ?? v.units.length;
        if (end > v.units.length || start >= end) {
          throw const ReaderError('본문 범위 변경');
        }
        marks.add((row: row, start: start, end: end));
      }
      final source = ReaderPane(book, marks.first.row, marks: marks);
      final checked = translationSelection(source);
      for (final (i, r) in ranges.indexed) {
        if (checked[i].reference != r.reference) {
          throw const ReaderError('원참조 변경');
        }
      }
      if (reader.state.panes.isEmpty) throw const ReaderError('원문 자료 없음');
      reader.tab = 0;
      await reader.select(0, marks.first.row, book: book, selection: marks);
      if (mounted) {
        setState(() {
          full = false;
          notice = null;
        });
      }
    } catch (error) {
      if (mounted) {
        setState(() => notice = sourceNotice(error));
      }
    }
  }

  Future<void> browse() async {
    if (editor != null || busy) return;
    setState(() => busy = true);
    try {
      var ids = await library.recent();
      String? book;
      if (!mounted) return;
      final state = await showDialog<TranslationState>(
        context: context,
        builder: (ctx) => StatefulBuilder(
          builder: (ctx, refresh) => AlertDialog(
            title: Text(
              book == null
                  ? '내 번역 · 최근 저장순'
                  : '내 번역 · ${readerBookName(book!)}',
            ),
            content: SizedBox(
              width: 540,
              height: 380,
              child: ids.isEmpty
                  ? const Center(child: Text('저장된 번역이 없습니다.'))
                  : ListView.builder(
                      itemCount: ids.length,
                      itemBuilder: (_, i) => FutureBuilder<TranslationState?>(
                        key: ValueKey(ids[i]),
                        future: library.read(ids[i]),
                        builder: (_, s) {
                          if (s.hasError) {
                            return const ListTile(title: Text('번역 읽기 실패'));
                          }
                          final item = s.data;
                          if (item == null) {
                            return const LinearProgressIndicator();
                          }
                          return ListTile(
                            title: Text(
                              '${_label(item.text.ranges)} · ${revisionLabel(item, item.status)}',
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                            ),
                            subtitle: Text(
                              item.text.body.isEmpty ? '빈 초안' : item.text.body,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                            ),
                            onTap: () => Navigator.pop(ctx, item),
                          );
                        },
                      ),
                    ),
            ),
            actions: [
              if (ids.isNotEmpty)
                TextButton(
                  onPressed: () =>
                      openTranslationExport(ctx, library, book: book),
                  child: const Text('번역문 내보내기'),
                ),
              if (ids.isNotEmpty)
                TextButton(
                  onPressed: () async {
                    try {
                      String? code;
                      if (book == null) {
                        final data = await library.progress();
                        if (!ctx.mounted) return;
                        code = await chooseBook(ctx, data);
                        if (code == null) return;
                      }
                      final filtered = await library.recent(code);
                      if (ctx.mounted) {
                        refresh(() {
                          ids = filtered;
                          book = code;
                        });
                      }
                    } catch (_) {
                      if (ctx.mounted) {
                        await showDialog<void>(
                          context: ctx,
                          builder: (dialog) => AlertDialog(
                            title: const Text('진행 현황 조회 실패'),
                            actions: [
                              TextButton(
                                onPressed: () => Navigator.pop(dialog),
                                child: const Text('닫기'),
                              ),
                            ],
                          ),
                        );
                      }
                    }
                  },
                  child: Text(book == null ? '책별 진행 현황' : '전체 보기'),
                ),
              TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('닫기'),
              ),
            ],
          ),
        ),
      );
      if (!mounted || state == null) return;
      TextSelection? caret;
      if (!state.pending) {
        try {
          final p = await positions.caret(state.unit, state.generation);
          if (p != null &&
              [
                p.$1,
                p.$2,
              ].every((v) => v >= 0 && v <= state.text.body.length)) {
            caret = TextSelection(baseOffset: p.$1, extentOffset: p.$2);
          }
        } catch (_) {}
      }
      if (!mounted) return;
      begin(state.text.ranges, state: state, caret: caret);
      await locate();
    } catch (_) {
      message('저장된 번역을 열 수 없습니다. 다시 시도하세요.');
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> exportCurrent(TranslationController c) async {
    if (busy || c != editor) return;
    setState(() => busy = true);
    try {
      if (await finish() && mounted) {
        await openTranslationExport(context, c, unit: c.unit);
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> review(
    TranslationController c,
    TranslationStatus? target,
  ) async {
    if (busy || c != editor) return;
    setState(() => busy = true);
    try {
      if (!await finish() || !mounted) return;
      final current = c.saved;
      if (current == null) return;
      if (target != null) {
        if (current.text.body.trim().isEmpty) {
          message('번역문을 입력한 뒤 검토하거나 확정하세요.');
          return;
        }
        final yes = await confirmRevision(
          context,
          current.text,
          target,
          valid: current.confirmed,
        );
        if (yes && mounted) await finish(target: target);
      } else {
        final history = await c.history();
        if (!mounted) return;
        final seq = await chooseRevision(context, current, history);
        if (!mounted || seq == null) return;
        final restored = await c.restore(seq);
        if (!mounted) return;
        notice = null;
        begin(restored.text.ranges, state: restored);
        await locate();
      }
    } catch (_) {
      if (mounted) message('개정 이력 조회 또는 복구 실패 · 현재 작업을 유지합니다.');
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  TranslationResearch research(TranslationController c) => TranslationResearch(
    scripture: reader.repo,
    prepare: () async => mounted && editor == c && !busy && await finish(),
    read: () => c.text ?? TranslationText(body: input.text, ranges: ranges),
    save: (next) async {
      if (!mounted || editor != c || busy || next.body != input.text) {
        return false;
      }
      if (c.text != null &&
          TranslationCodec.draft(c.text!) == TranslationCodec.draft(next)) {
        return true;
      }
      c.edit(
        next,
        cursor: lastSelection.extentOffset.clamp(0, next.body.length),
        anchor: lastSelection.baseOffset.clamp(0, next.body.length),
      );
      return finish();
    },
  );

  Widget panel(TranslationController c) => Material(
    color: Theme.of(context).colorScheme.surfaceContainerLow,
    child: Column(
      children: [
        if (!full)
          MouseRegion(
            cursor: SystemMouseCursors.resizeUpDown,
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onVerticalDragUpdate: (e) => setState(
                () => fraction =
                    (fraction - e.delta.dy / MediaQuery.sizeOf(context).height)
                        .clamp(.24, .65),
              ),
              child: Center(
                child: Container(
                  width: 56,
                  height: 4,
                  margin: const EdgeInsets.symmetric(vertical: 5),
                  decoration: BoxDecoration(
                    color: Theme.of(context).colorScheme.outlineVariant,
                    borderRadius: BorderRadius.circular(4),
                  ),
                ),
              ),
            ),
          ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: Row(
            children: [
              Expanded(
                child: Tooltip(
                  message: _label(ranges),
                  child: Text(
                    '채택 원전 · ${_label(ranges)}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.titleSmall,
                  ),
                ),
              ),
              ListenableBuilder(
                listenable: c,
                builder: (_, child) {
                  final label = revisionLabel(c.saved, c.stage);
                  return PopupMenuButton<String>(
                    tooltip: '검토·확정 및 개정 이력',
                    enabled:
                        !busy &&
                        c.text != null &&
                        c.status != DraftSaveStatus.saving,
                    onSelected: (value) => value == 'export'
                        ? exportCurrent(c)
                        : review(
                            c,
                            value == 'history'
                                ? null
                                : TranslationStatus.values.byName(value),
                          ),
                    itemBuilder: (_) => [
                      PopupMenuItem<String>(enabled: false, child: Text(label)),
                      if (c.stage != TranslationStatus.review)
                        const PopupMenuItem(
                          value: 'review',
                          child: Text('검토로 전환'),
                        ),
                      if (c.stage != TranslationStatus.confirmed)
                        const PopupMenuItem(
                          value: 'confirmed',
                          child: Text('번역 확정'),
                        ),
                      const PopupMenuItem(
                        value: 'history',
                        child: Text('개정 이력'),
                      ),
                      const PopupMenuItem(
                        value: 'export',
                        child: Text('번역문 내보내기'),
                      ),
                    ],
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 10,
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            MediaQuery.sizeOf(context).width >= 800 &&
                                    MediaQuery.textScalerOf(context).scale(
                                          16 * Readability.of(context).factor,
                                        ) <=
                                        22
                                ? label
                                : c.stage.label,
                          ),
                          const Icon(Icons.arrow_drop_down),
                        ],
                      ),
                    ),
                  );
                },
              ),
              const QuickSize(ReadingArea.translation),
              IconButton(
                tooltip: '채택 원문으로 이동',
                onPressed: busy ? null : locate,
                icon: const Icon(Icons.my_location),
              ),
              IconButton(
                tooltip: full ? '원문과 함께 보기' : '작성 영역 확대',
                onPressed: () => setState(() => full = !full),
                icon: Icon(
                  full ? Icons.vertical_align_bottom : Icons.open_in_full,
                ),
              ),
              IconButton(
                tooltip: '작성 닫기',
                onPressed: busy ? null : close,
                icon: const Icon(Icons.close),
              ),
            ],
          ),
        ),
        if (notice != null) TranslationNotice.source(notice!),
        Expanded(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: TextField(
              key: const ValueKey('translation-body'),
              controller: input,
              focusNode: focus,
              readOnly: busy,
              expands: true,
              maxLines: null,
              minLines: null,
              keyboardType: TextInputType.multiline,
              textAlignVertical: TextAlignVertical.top,
              style: Readability.translation(context),
              decoration: const InputDecoration(
                hintText: '한국어 번역문을 작성하세요.',
                border: OutlineInputBorder(),
              ),
            ),
          ),
        ),
        ListenableBuilder(
          listenable: c,
          builder: (_, child) {
            if (c.status == DraftSaveStatus.failed) {
              return TranslationNotice.failure(
                retry: busy ? null : () => finish(),
                copy: () => Clipboard.setData(ClipboardData(text: input.text)),
              );
            }
            final status = switch (c.status) {
              DraftSaveStatus.idle => c.text == null ? '새 초안' : '저장본 열림',
              DraftSaveStatus.dirty => '저장 대기',
              DraftSaveStatus.saving => '저장 중…',
              DraftSaveStatus.saved => c.direct ? '직접 저장됨' : '자동 저장됨',
              DraftSaveStatus.failed => '저장 실패 · 입력 유지',
            };
            return Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 5),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      status,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  TextButton.icon(
                    icon: const Icon(Icons.bookmarks_outlined),
                    label: Text('번역 근거 · ${c.text?.evidence.length ?? 0}'),
                    onPressed: busy ? null : () => research(c).record(context),
                  ),
                  FilledButton(
                    onPressed:
                        c.text == null ||
                            c.stage != TranslationStatus.draft ||
                            busy ||
                            c.status == DraftSaveStatus.saving
                        ? null
                        : () async {
                            setState(() => busy = true);
                            await finish(manual: true);
                            if (mounted) setState(() => busy = false);
                          },
                    child: const Text('저장'),
                  ),
                ],
              ),
            );
          },
        ),
      ],
    ),
  );
  @override
  Widget build(BuildContext context) {
    final c = editor;
    return PopScope(
      canPop: c == null,
      onPopInvokedWithResult: (didPop, result) {
        if (!didPop && c != null) close();
      },
      child: ResearchScope(
        session: c == null ? null : research(c),
        child: Scaffold(
          appBar: widget.appBar(
            c == null && !busy && reader.state.panes.isNotEmpty ? start : null,
            c == null && !busy ? browse : null,
          ),
          body: c == null
              ? widget.body
              : ListenableBuilder(
                  listenable: c,
                  builder: (_, child) => LayoutBuilder(
                    builder: (_, box) {
                      // 안내가 길어져도 작성 영역과 모든 조작을 스크롤로 확인할 수 있다.
                      final failed = c.status == DraftSaveStatus.failed;
                      final scale =
                          MediaQuery.textScalerOf(
                            context,
                          ).scale(16 * Readability.of(context).factor) /
                          16;
                      final narrow = box.maxWidth < 600;
                      final minimum =
                          230.0 +
                          (notice == null
                              ? 0
                              : (narrow ? 160 : 100) * scale * scale) +
                          (failed ? (narrow ? 205 : 140) * scale * scale : 0);
                      final extra = failed || notice != null;
                      final single = full || box.maxHeight < 380;
                      final height = single
                          ? box.maxHeight
                          : (box.maxHeight * fraction).clamp(
                              180.0,
                              box.maxHeight - 200,
                            );
                      final available = extra && !single
                          ? minimum.clamp(height, box.maxHeight - 160)
                          : height;
                      return Column(
                        children: [
                          if (!single)
                            Expanded(
                              child: LayoutBuilder(
                                builder: (_, area) => area.maxHeight >= 430
                                    ? widget.body
                                    : SingleChildScrollView(
                                        child: SizedBox(
                                          height: 430,
                                          child: widget.body,
                                        ),
                                      ),
                              ),
                            ),
                          SizedBox(
                            height: available,
                            child: available < (extra ? minimum : 190)
                                ? SingleChildScrollView(
                                    child: SizedBox(
                                      height: minimum,
                                      child: panel(c),
                                    ),
                                  )
                                : panel(c),
                          ),
                        ],
                      );
                    },
                  ),
                ),
        ),
      ),
    );
  }
}
