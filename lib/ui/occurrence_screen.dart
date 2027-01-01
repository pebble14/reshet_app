import 'strong_number_display.dart';
import 'package:flutter/material.dart';
import 'scripture_reading.dart';
import 'readability.dart';
import 'package:flutter/services.dart';
import 'scripture_screen.dart';
import '../data/repositories/occurrence_repository.dart';
import '../data/repositories/scripture_repository.dart';
import 'reader_book_names.dart';
import 'reader_controller.dart';
import 'occurrence_controller.dart';
import 'translation_research.dart';

class OccurrenceButton extends StatelessWidget {
  const OccurrenceButton(this.number, {super.key, this.edition});
  final String number;
  final String? edition;
  @override
  Widget build(BuildContext context) {
    final code = occurrenceCode(number);
    final session = ResearchScope.of(context);
    if (code == null) return const SizedBox.shrink();
    return TextButton.icon(
      icon: const Icon(Icons.format_list_numbered),
      label: const Text('전체 용례'),
      onPressed: () => Navigator.of(context).push(
        MaterialPageRoute(
          builder: (_) =>
              OccurrenceScreen(code: code, edition: edition, research: session),
        ),
      ),
    );
  }
}

class OccurrenceScreen extends StatefulWidget {
  const OccurrenceScreen({
    super.key,
    required this.code,
    this.edition,
    this.repository,
    this.research,
  });
  final String code;
  final String? edition;
  final OccurrenceRepository? repository;
  final TranslationResearch? research;
  @override
  State<OccurrenceScreen> createState() => _OccurrenceScreenState();
}

class _OccurrenceScreenState extends State<OccurrenceScreen> {
  late final c = OccurrenceController(
    widget.repository ??
        (widget.research == null
            ? OccurrenceRepository.portable()
            : OccurrenceRepository(widget.research!.scripture.sourceDirectory)),
    widget.code,
  );
  @override
  void initState() {
    super.initState();
    c.start(widget.edition);
  }

  @override
  void dispose() {
    c.dispose();
    super.dispose();
  }

  Widget picker(
    String label,
    String? current,
    Iterable<String> choices,
    String Function(String) title,
    ValueChanged<String?> changed,
  ) {
    return DropdownButton<String>(
      key: ValueKey(label),
      value: current ?? '',
      isExpanded: true,
      items: [
        DropdownMenuItem(value: '', child: Text('$label 전체')),
        for (final value in choices)
          DropdownMenuItem(
            value: value,
            child: Text(title(value), overflow: TextOverflow.ellipsis),
          ),
      ],
      onChanged: c.busy ? null : (v) => changed(v == '' ? null : v),
    );
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: Text('전체 용례 · ${displayStrong(widget.code)}'),
      actions: [
        IconButton(
          tooltip: '집계 기준',
          icon: const Icon(Icons.info_outline),
          onPressed: () => showDialog<void>(
            context: context,
            builder: (ctx) => AlertDialog(
              title: const Text('집계 기준'),
              scrollable: true,
              content: const Text(
                '출현 수는 원자료 행을, 절 수는 같은 책·장·절을 한 번씩 셉니다. 기록형과 낭독형은 같은 위치여도 원자료 행을 각각 유지합니다. RP의 같은 번호에 대한 복수 분석은 한 번만 셉니다.\n\n판본별 수는 더하지 않습니다. TAGNT는 12열 표준 번호 기준입니다. 독립 SBLGNT·Brenton·WEB과 RP 별도 읽기에는 직접 연결된 번호가 없어 용례를 집계하지 않습니다.',
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(ctx),
                  child: const Text('닫기'),
                ),
              ],
            ),
          ),
        ),
      ],
    ),
    body: ListenableBuilder(
      listenable: c,
      builder: (context, _) {
        if (c.error != null) {
          return Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Text(c.error!, textAlign: TextAlign.center),
            ),
          );
        }
        if (c.counts.isEmpty) {
          return const Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                CircularProgressIndicator(),
                SizedBox(height: 18),
                Text('용례 색인을 확인하고 있습니다.'),
              ],
            ),
          );
        }
        final f = c.filter;
        return Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 1060),
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '판본별 전체 출현 수 · 필터 적용 전',
                        style: Theme.of(context).textTheme.labelMedium,
                      ),
                      Wrap(
                        spacing: 8,
                        children: [
                          for (final entry in c.counts.entries)
                            ChoiceChip(
                              label: Text(
                                '${readingNames[entry.key]}  ${entry.value}회',
                              ),
                              selected: f.profile == entry.key,
                              onSelected: c.busy
                                  ? null
                                  : (_) => c.select(profile: entry.key),
                            ),
                        ],
                      ),
                      Row(
                        children: [
                          Expanded(
                            child: picker(
                              '책',
                              f.book,
                              c.options.keys,
                              (v) => readerBookName(v),
                              (v) => c.select(book: v),
                            ),
                          ),
                          const SizedBox(width: 16),
                          Expanded(
                            child: picker(
                              '형태',
                              f.form,
                              c.forms,
                              (v) => v,
                              (v) => c.select(book: f.book, form: v),
                            ),
                          ),
                          IconButton(
                            tooltip: '필터 초기화',
                            onPressed: c.busy ? null : () => c.select(),
                            icon: const Icon(Icons.filter_alt_off_outlined),
                          ),
                        ],
                      ),
                      Text(
                        c.busy && c.rows.isEmpty
                            ? '집계 중…'
                            : '출현 ${c.hits}회 · ${c.verses}절',
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                    ],
                  ),
                ),
                if (c.busy) const LinearProgressIndicator(),
                const Divider(height: 1),
                Expanded(
                  child: c.rows.isEmpty
                      ? Center(
                          child: Text(c.busy ? '' : '이 조건에서 확인된 용례가 없습니다.'),
                        )
                      : ListView.separated(
                          key: ValueKey(f),
                          itemCount:
                              c.rows.length + (c.rows.length < c.hits ? 1 : 0),
                          separatorBuilder: (_, _) => const Divider(height: 1),
                          itemBuilder: (ctx, i) {
                            if (i == c.rows.length) {
                              return Padding(
                                padding: const EdgeInsets.all(12),
                                child: OutlinedButton(
                                  onPressed: c.busy
                                      ? null
                                      : () => c.select(more: true),
                                  child: Text(
                                    '더 보기 · ${c.rows.length} / ${c.hits}',
                                  ),
                                ),
                              );
                            }
                            final h = c.rows[i];
                            return ListTile(
                              key: ValueKey(h.origin),
                              contentPadding: const EdgeInsets.symmetric(
                                vertical: 6,
                                horizontal: 18,
                              ),
                              title: Wrap(
                                spacing: 12,
                                crossAxisAlignment: WrapCrossAlignment.center,
                                children: [
                                  Text(
                                    '${readerBookName(h.book)} ${h.address}',
                                  ),
                                  OriginalText(
                                    h.surface,
                                    h.profile,
                                    color: Theme.of(
                                      context,
                                    ).colorScheme.primary,
                                  ),
                                ],
                              ),
                              subtitle: Text(
                                [
                                  if (h.token != null)
                                    '${h.token! + 1}번째'
                                  else
                                    '절 단위 · 단어 위치 미확인',
                                  if (h.reading == '기록형' || h.reading == '낭독형')
                                    h.reading,
                                  h.forms,
                                  if (h.alignment == 'source') '판본 어순 미확인',
                                ].join(' · '),
                              ),
                              trailing: const Icon(Icons.chevron_right),
                              onTap: () => showDialog<void>(
                                context: context,
                                builder: (_) =>
                                    _ContextDialog(c, h, widget.research),
                              ),
                            );
                          },
                        ),
                ),
              ],
            ),
          ),
        );
      },
    ),
  );
}

class _ContextDialog extends StatefulWidget {
  const _ContextDialog(this.controller, this.hit, this.research);
  final TranslationResearch? research;
  final OccurrenceController controller;
  final Occurrence hit;
  @override
  State<_ContextDialog> createState() => _ContextDialogState();
}

class _ContextDialogState extends State<_ContextDialog> {
  Occurrence get hit => widget.hit;
  Set<String> additional = {};
  late final source = widget.controller.repo
      .contextFor(widget.controller.code, hit)
      .then((src) async {
        additional = await widget.controller.personalEditions(src);
        return src;
      });
  Future<ReaderPane>? comparison;
  String? target;
  bool manual = false;

  Future<void> openPassage(OccurrenceContext src) async {
    final c = widget.controller;
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => ScriptureScreen.fromOccurrence(
          source: c.repo.scripture,
          initial: c.entryFor(src, hit),
        ),
      ),
    );
    if (mounted) Navigator.of(context).pop();
  }

  Future<void> preview(OccurrenceContext src) async {
    final text = widget.controller.evidence(src, hit);
    await showDialog<void>(
      context: context,
      builder: (_) => _EvidencePreview(text),
    );
  }

  Widget passage(
    ReadingBook book,
    int center,
    Set<int> positions, {
    int? focus,
    List<SpanRange> marks = const [],
  }) {
    final colors = Theme.of(context).colorScheme;
    final indices = <int>{
      for (final index in {center, ...marks.map((m) => m.row)})
        for (int i = index - 1; i <= index + 1; i++)
          if (i >= 0 && i < book.rows.length) i,
    }.toList()..sort();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          '${readingNames[book.edition]} · ${readerBookName(book.code)}',
          style: Theme.of(context).textTheme.titleMedium,
        ),
        for (final i in indices)
          Builder(
            builder: (_) {
              final v = book.rows[i];
              final main = i == center || marks.any((s) => s.row == i);
              final direction = editionDirection(book.edition);
              return Padding(
                padding: const EdgeInsets.only(top: 10),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      [
                        v.ref,
                        if (i == center && focus != null)
                          '선택 위치 · ${focus + 1}번째'
                        else if (main && marks.isNotEmpty)
                          '대응 범위',
                        if (v.order == 'source') '판본 어순 미확인',
                        if (v.order == 'moved') '판본 어순 반영',
                      ].join(' · '),
                      style: TextStyle(
                        fontWeight: main ? FontWeight.bold : FontWeight.normal,
                        color: colors.primary,
                      ),
                    ),
                    if (v.units.isEmpty) PassageStatus(v.status),
                    if (v.units.isNotEmpty)
                      Directionality(
                        textDirection: direction,
                        child: Wrap(
                          spacing: Readability.of(context).original * .24,
                          runSpacing: 4,
                          children: [
                            for (final (j, word) in v.units.indexed)
                              Builder(
                                builder: (_) {
                                  final active = i == center && j == focus;
                                  final marked =
                                      (i == center && positions.contains(j)) ||
                                      marks.any(
                                        (m) =>
                                            m.row == i &&
                                            j >= m.start &&
                                            j < m.end,
                                      );
                                  return PassageToken(
                                    word,
                                    book.edition,
                                    key: active
                                        ? const ValueKey('selected-token')
                                        : null,
                                    mark: active
                                        ? TokenMark.selected
                                        : marked
                                        ? TokenMark.related
                                        : TokenMark.none,
                                  );
                                },
                              ),
                          ],
                        ),
                      ),
                    if (v.notes.isNotEmpty)
                      ExpansionTile(
                        title: Text('각주 ${v.notes.length}개'),
                        expandedCrossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          for (final note in v.notes)
                            Padding(
                              padding: const EdgeInsets.only(bottom: 10),
                              child: SelectableText(note),
                            ),
                        ],
                      ),
                  ],
                ),
              );
            },
          ),
      ],
    );
  }

  Widget paired(ReaderPane result) {
    final verified = result.marks.isNotEmpty;
    final sameAddress = result.status == '같은 주소 · 대응 미확인';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (result.status.isNotEmpty) PassageStatus(result.status),
        if (result.proof.isNotEmpty) Text(result.proof),
        if (sameAddress && !manual)
          OutlinedButton(
            onPressed: () => setState(() => manual = true),
            child: const Text('같은 장절 직접 보기'),
          ),
        for (final group in result.groups) ...[
          Text(
            '${readerBookName(group.book.code)} · 비교 구간입니다. 단어 대응을 뜻하지 않습니다.',
          ),
          passage(group.book, group.ranges.first.row, {}, marks: group.ranges),
        ],
        if (verified || sameAddress && manual)
          passage(result.book, result.row, {}, marks: result.marks),
      ],
    );
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    insetPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 20),
    title: Text('문맥과 대조 · ${displayStrong(widget.controller.code)}'),
    content: SizedBox(
      width: 940,
      child: SingleChildScrollView(
        child: FutureBuilder<OccurrenceContext>(
          future: source,
          builder: (ctx, snap) {
            if (snap.hasError) return Text(occurrenceFailure(snap.error!));
            if (!snap.hasData) return const LinearProgressIndicator();
            final src = snap.data!;
            final editions = hit.profile == 'OSHB'
                ? ['LXX', 'WEB']
                : ['TAGNT', 'TAG_SBL', 'TAG_Byz', 'RP', 'SBL', 'WEB'];
            final same = hit.token == null
                ? const <TokenAnalysis>[]
                : src.book.rows[hit.row].at(hit.token!);
            final first = passage(
              src.book,
              src.row,
              src.positions,
              focus: hit.token,
            );
            final second = FutureBuilder<ReaderPane>(
              future: comparison,
              builder: (_, s) {
                if (s.connectionState != ConnectionState.done) {
                  return const LinearProgressIndicator();
                }
                if (s.hasError) return Text(occurrenceFailure(s.error!));
                return paired(s.data!);
              },
            );
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  spacing: 12,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    OriginalText(hit.surface, hit.profile),
                    Text(hit.reading, style: Readability.status(context)),
                    Text(hit.forms, textDirection: TextDirection.ltr),
                  ],
                ),
                Wrap(
                  spacing: 10,
                  runSpacing: 4,
                  children: [
                    FilledButton.tonalIcon(
                      onPressed: () => openPassage(src),
                      icon: const Icon(Icons.menu_book_outlined),
                      label: const Text('원문 열기'),
                    ),
                    OutlinedButton.icon(
                      onPressed: () => preview(src),
                      icon: const Icon(Icons.copy_outlined),
                      label: const Text('근거 복사'),
                    ),
                    if (widget.research case final session?)
                      FilledButton.tonalIcon(
                        icon: const Icon(Icons.bookmark_add_outlined),
                        label: const Text('번역 근거에 추가'),
                        onPressed: () => session.record(
                          context,
                          occurrenceEvidence(
                            widget.controller.code,
                            hit,
                            src.book,
                          ),
                        ),
                      ),
                  ],
                ),
                if (hit.token == null)
                  const Text('절에만 연결된 낭독형입니다. 단어 위치는 표시하지 않습니다.'),
                if (same.length > 1 && hit.profile == 'OSHB')
                  const Text('기록형과 낭독형이 같은 자리에 있습니다. 출현은 각각 집계합니다.'),
                if (same.length > 1 && hit.profile == 'RP')
                  const Text('이 위치에는 복수 분석이 있습니다. 같은 번호는 한 번만 집계합니다.'),
                if (src.positions.length > 1)
                  const Text('진한 강조는 선택 위치, 옅은 강조는 같은 절의 다른 출현입니다.'),
                DropdownButton<String>(
                  key: const ValueKey('compare'),
                  isExpanded: true,
                  value: target,
                  hint: const Text('대조 판본 선택'),
                  items: [
                    for (final e in {...editions, ...additional})
                      if (e != hit.profile)
                        DropdownMenuItem(
                          value: e,
                          child: Text(
                            '${readingNames[e]}${const ['SBL', 'LXX', 'WEB'].contains(e) ? ' · 문맥 전용' : ''}',
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                  ],
                  onChanged: (e) {
                    if (e != null) {
                      setState(() {
                        manual = false;
                        target = e;
                        comparison = widget.controller.compare(src, hit, e);
                      });
                    }
                  },
                ),
                LayoutBuilder(
                  builder: (_, box) {
                    if (target == null) return first;
                    if (box.maxWidth < 660) {
                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [first, const Divider(), second],
                      );
                    }
                    return Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(child: first),
                        const SizedBox(width: 24),
                        Expanded(child: second),
                      ],
                    );
                  },
                ),
                const Divider(),
                ExpansionTile(
                  title: const Text('자료 정보'),
                  expandedCrossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text('선택한 용례의 원자료 참조', style: Readability.status(context)),
                    SelectableText(
                      hit.ref,
                      style: Readability.technical(context),
                    ),
                    const SizedBox(height: 12),
                    EditionSource(src.book),
                    if (target != null) ...[
                      const Divider(),
                      Text(
                        '대조 판본 · ${readingNames[target]}',
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                      SelectableText(credits(target!, src.book.schema)),
                    ],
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
}

class _EvidencePreview extends StatefulWidget {
  const _EvidencePreview(this.text);
  final String text;
  @override
  State<_EvidencePreview> createState() => _EvidencePreviewState();
}

class _EvidencePreviewState extends State<_EvidencePreview> {
  bool copying = false;
  String? message;
  Future<void> copy() async {
    setState(() {
      copying = true;
      message = null;
    });
    try {
      await Clipboard.setData(ClipboardData(text: widget.text));
      if (mounted) setState(() => message = '선택한 용례 근거를 복사했습니다.');
    } catch (_) {
      if (mounted) setState(() => message = '복사하지 못했습니다. 다시 시도하세요.');
    } finally {
      if (mounted) setState(() => copying = false);
    }
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('연구 근거 미리보기'),
    content: SizedBox(
      width: 560,
      child: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              '선택한 용례만 복사합니다. 대조 본문과 각주는 포함되지 않습니다.',
              style: Readability.status(context),
            ),
            const Divider(height: 24),
            SelectionArea(
              child: Text(
                widget.text,
                style: Theme.of(context).textTheme.bodyMedium,
              ),
            ),
          ],
        ),
      ),
    ),
    actions: [
      if (message != null) Text(message!),
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('닫기'),
      ),
      FilledButton(
        onPressed: copying ? null : copy,
        child: const Text('클립보드에 복사'),
      ),
    ],
  );
}
