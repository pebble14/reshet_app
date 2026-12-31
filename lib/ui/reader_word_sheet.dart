import 'strong_number_display.dart';
import 'package:flutter/material.dart';
import 'scripture_reading.dart';
import 'readability.dart';
import 'reader_book_names.dart';
import 'translation_research.dart';
import '../data/repositories/reader_word_repository.dart';
import '../data/repositories/research_approval_repository.dart';
import '../data/repositories/scripture_repository.dart';
import '../domain/home/home_search_result_display_item.dart';
import 'approval_summary_screen.dart';
import 'mobile_word_search_screen.dart';
import 'strong_source_section.dart';
import 'occurrence_screen.dart';
import 'word_graph_screen.dart';
import 'word_info_panel.dart';
import 'word_search_query.dart';

class ReaderWordSheet extends StatefulWidget {
  const ReaderWordSheet({
    super.key,
    required this.book,
    required this.row,
    required this.position,
    this.link,
    this.repository,
  });
  final ReadingBook book;
  final int row, position;
  final String? link;
  final ReaderWordRepository? repository;
  @override
  State<ReaderWordSheet> createState() => _ReaderWordSheetState();
}

class _ReaderWordSheetState extends State<ReaderWordSheet> {
  late final repo = widget.repository ?? ReaderWordRepository();
  final _matches = <String, Future<List<HomeSearchResultDisplayItem>>>{};
  final _grammar = <TokenAnalysis, Future<String>>{};
  @override
  void initState() {
    super.initState();
    ResearchApprovalRepository.revision.addListener(_refresh);
  }

  void _refresh() {
    if (mounted) setState(_matches.clear);
  }

  @override
  void dispose() {
    ResearchApprovalRepository.revision.removeListener(_refresh);
    super.dispose();
  }

  Future<void> _push(Widget view) async {
    final session = ResearchScope.of(context);
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => ResearchScope(session: session, child: view),
      ),
    );
    _refresh();
  }

  Future<void> _detail(String id) async {
    try {
      final item = await repo.words
          .getWordDetailLikeDisplayItemByIdForDetailScreen(id);
      if (!mounted) return;
      if (item == null) throw StateError('등록 해제');
      await _push(
        Scaffold(
          appBar: AppBar(title: const Text('단어 상세')),
          body: WordInfoPanel(
            wordId: id,
            displayItem: item,
            onShowGraph: () => _push(WordGraphScreen(centerWordId: id)),
          ),
        ),
      );
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('단어 상세 조회 실패')));
      }
    }
  }

  Future<void> _search() async {
    final item = await Navigator.of(context).push<WordSearchSelection>(
      MaterialPageRoute(builder: (_) => const MobileWordSearchScreen()),
    );
    if (!mounted || item == null) return;
    if (item.destination == WordSearchDestination.graph) {
      await _push(WordGraphScreen(centerWordId: item.wordId));
    } else {
      await _detail(item.wordId);
    }
  }

  Widget _number(String number, [TokenAnalysis? analysis]) => Card(
    child: Padding(
      padding: const EdgeInsets.all(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(
                displayStrong(number),
                style: Theme.of(context).textTheme.titleMedium,
              ),
              OccurrenceButton(
                number,
                edition: widget.link == null ? widget.book.edition : null,
              ),
              TextButton(
                onPressed: () =>
                    _push(ApprovalSummaryScreen(initialQuery: number)),
                child: const Text('승인 현황'),
              ),
            ],
          ),
          FutureBuilder<List<HomeSearchResultDisplayItem>>(
            key: ValueKey(
              _matches.putIfAbsent(number, () => repo.candidates(number)),
            ),
            future: _matches[number],
            builder: (context, snapshot) {
              if (snapshot.hasError) {
                return TextButton(
                  onPressed: _refresh,
                  child: const Text('조회 실패 · 다시 조회'),
                );
              }
              final rows = snapshot.data;
              if (rows == null) return const LinearProgressIndicator();
              if (rows.isEmpty) return const Text('DB 미등록');
              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (rows.length > 1) Text('등록 후보 ${rows.length}개 · 직접 선택'),
                  for (final (i, row) in rows.indexed) ...[
                    if (i > 0) const Divider(),
                    if (rows.length > 1)
                      Text('후보 ${i + 1}', style: Readability.status(context)),
                    if (row.representativeSpelling case final String spelling)
                      _field(
                        'Reshet 등록 표기',
                        OriginalText(
                          spelling,
                          number.startsWith('H') ? 'OSHB' : 'RP',
                        ),
                      ),
                    if (row.representativeTransliteration
                        case final String text)
                      _field('음역', Text(text)),
                    if (row.representativePronunciation case final String text)
                      _field('발음', Text(text)),
                    Text(
                      '현재 의미  ${row.subtitleMeaning?.trim().isNotEmpty == true ? row.subtitleMeaning : "표시할 의미 없음"}',
                    ),
                    Text('의미 승인  ${row.approvalStatus?.label ?? "조회 불가"}'),
                    Wrap(
                      children: [
                        TextButton(
                          onPressed: () => _detail(row.wordId),
                          child: const Text('단어 상세'),
                        ),
                        TextButton(
                          onPressed: () =>
                              _push(WordGraphScreen(centerWordId: row.wordId)),
                          child: const Text('관계 그래프'),
                        ),
                        if (ResearchScope.of(context) case final session?)
                          TextButton.icon(
                            icon: const Icon(Icons.bookmark_add_outlined),
                            label: const Text('관련 어휘 추가'),
                            onPressed: () => session.record(
                              context,
                              relatedWord(
                                row.wordId,
                                number,
                                row.representativeSpelling ?? number,
                                book: analysis == null ? null : widget.book,
                                row: widget.row,
                                token: widget.position,
                                analysis: analysis,
                                loose: widget
                                    .book
                                    .rows[widget.row]
                                    .looseReadings
                                    .contains(analysis),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ],
                ],
              );
            },
          ),
          StrongSourceSection(
            wordId: '',
            strong: number,
            key: ValueKey(number),
            onReference: (key) => _push(
              Scaffold(
                appBar: AppBar(title: Text('${displayStrong(key)} · 원자료 연결')),
                body: ReaderWordSheet(
                  book: widget.book,
                  row: widget.row,
                  position: widget.position,
                  link: key,
                  repository: repo,
                ),
              ),
            ),
            detailBuilder: (id, item) =>
                WordInfoPanel(wordId: id, displayItem: item),
          ),
        ],
      ),
    ),
  );
  Widget _field(String label, Widget content) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 3),
    child: Wrap(
      spacing: 12,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        Text(label, style: Readability.status(context)),
        content,
      ],
    ),
  );

  Widget _analysis(TokenAnalysis a) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      const Divider(height: 24),
      _field(a.reading, OriginalText(a.surface, widget.book.edition)),
      if (a.lemma.isNotEmpty)
        _field('기본형', OriginalText(a.lemma, widget.book.edition))
      else
        const Text('원문 분석에 기본형 표기 없음'),
      if (a.simpleStrong == null)
        _field('원자료 표지', Text(a.raw, textDirection: TextDirection.ltr))
      else ...[
        _field('세분 번호', Text(a.raw, textDirection: TextDirection.ltr)),
        _field(
          '표준 번호 원자료',
          Text(a.simpleStrong!, textDirection: TextDirection.ltr),
        ),
        _field('판본 표지', Text(a.editions ?? '표지 없음')),
      ],
      const SizedBox(height: 8),
      Text('형태와 문법', style: Theme.of(context).textTheme.titleMedium),
      FutureBuilder<String>(
        future: _grammar.putIfAbsent(a, () => repo.grammar(a)),
        builder: (context, s) =>
            Text(s.hasError ? '문법 조회 실패' : s.data ?? '문법 조회 중'),
      ),
      _field(
        widget.book.edition == 'OSHB' ? 'OSHB' : 'RMAC 대조',
        Text(
          a.code,
          textDirection: TextDirection.ltr,
          style: Readability.technical(context),
        ),
      ),
      if (a.numbers.isEmpty)
        if (a.warnings.isEmpty)
          const Text('번호 없음')
        else
          Text('번호 미확정 · ${a.raw}', style: Readability.warning(context)),
      if (a.numbers.length > 1) const Text('복수 번호 · 개별 확인'),
      for (final n in a.numbers) _number(n, a),
    ],
  );
  @override
  Widget build(BuildContext context) {
    final p = widget.book.rows[widget.row];
    final entries = p.at(widget.position);
    return SafeArea(
      child: ListView(
        padding: const EdgeInsets.all(18),
        children: [
          if (widget.link != null)
            _number(widget.link!)
          else ...[
            Text(
              '${readingNames[widget.book.edition]} · ${readerBookName(widget.book.code)} · ${widget.book.code} ${p.ref} · ${widget.position + 1}번째',
              style: Theme.of(context).textTheme.labelLarge,
            ),
            OriginalText(p.units[widget.position], widget.book.edition),
            if (p.references.isNotEmpty)
              Text('원문 위치  ${p.references[widget.position]}'),
            if (entries.isEmpty)
              Text(
                widget.book.edition == 'RP'
                    ? '분석 대응 미확인'
                    : '해당 읽기에 검증된 분석이 없습니다.',
              ),
            if (entries.length > 1) Text('분석·읽기 ${entries.length}개'),
            for (final a in entries) _analysis(a),
            if (p.looseReadings.isNotEmpty)
              ExpansionTile(
                title: const Text('절 단위 낭독형 · 단어 대응 미확인'),
                children: [for (final a in p.looseReadings) _analysis(a)],
              ),
            if (widget.book.parsing.isNotEmpty)
              ExpansionTile(
                tilePadding: EdgeInsets.zero,
                title: const Text('분석 자료와 출처'),
                expandedCrossAxisAlignment: CrossAxisAlignment.stretch,
                children: [EditionSource(widget.book)],
              ),
          ],
          OutlinedButton.icon(
            onPressed: _search,
            icon: const Icon(Icons.search),
            label: const Text('직접 검색'),
          ),
        ],
      ),
    );
  }
}
