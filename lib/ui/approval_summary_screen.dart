import 'package:flutter/material.dart';
import '../domain/word/approval_summary.dart';
import '../domain/word/meaning_approval.dart';
import '../domain/word/relation_approval.dart';
import 'approval_summary_controller.dart';
import 'relation_approval_section.dart';
import 'relation_presentation.dart';
import 'word_detail_screen.dart';

class ApprovalSummaryScreen extends StatefulWidget {
  final String? initialQuery;
  const ApprovalSummaryScreen({super.key, this.initialQuery});
  @override
  State<ApprovalSummaryScreen> createState() => _ApprovalSummaryScreenState();
}

enum _Page { overview, words, relations, decisions }

enum _Record {
  rejected('비생성 결정'),
  held('미생성 후보 보류'),
  deleted('삭제 승인'),
  ordinary('일반 삭제');

  const _Record(this.label);
  final String label;
}

class _ApprovalSummaryScreenState extends State<ApprovalSummaryScreen> {
  late final controller = ApprovalSummaryController(
    widget.initialQuery?.trim() ?? '',
  );
  late final input = TextEditingController(text: controller.query);
  late final names = RelationPresentation.korean(controller.words);
  late _Page page = widget.initialQuery == null ? _Page.overview : _Page.words;
  WordScope scope = WordScope.strong;
  MeaningStatus? status;
  RelationScope relationScope = RelationScope.general;
  String? category, relationStatus;
  _Record record = _Record.rejected;

  @override
  void dispose() {
    input.dispose();
    controller.dispose();
    super.dispose();
  }

  void overview() => setState(() {
    page = _Page.overview;
    input.clear();
    if (controller.query.isNotEmpty) controller.search('');
  });

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: page == _Page.overview,
    onPopInvokedWithResult: (popped, _) {
      if (!popped) overview();
    },
    child: Scaffold(
      appBar: AppBar(
        leading: page == _Page.overview
            ? null
            : BackButton(onPressed: overview),
        title: Text(switch (page) {
          _Page.overview => '연구 승인 현황',
          _Page.words => '의미 승인 검색',
          _Page.relations => '관계 승인 현황',
          _Page.decisions => '관계 판단 기록',
        }),
        actions: [
          IconButton(
            tooltip: '새로고침',
            onPressed: controller.refresh,
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 960),
            child: ListenableBuilder(
              listenable: controller,
              builder: (context, _) {
                if (controller.loading) {
                  return const Center(child: CircularProgressIndicator());
                }
                if (controller.error != null) {
                  return Center(
                    child: Text('현황을 읽지 못했습니다.\n${controller.error}'),
                  );
                }
                final data = controller.data;
                if (data == null) {
                  return const Center(child: Text('승인 관리 자료가 없는 DB입니다.'));
                }
                return Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: switch (page) {
                    _Page.overview => _overview(data),
                    _Page.words => _words(data),
                    _ => FutureBuilder<RelationPresentation>(
                      future: names,
                      builder: (context, snapshot) {
                        if (snapshot.hasError) {
                          return Text('관계 명칭을 읽지 못했습니다. ${snapshot.error}');
                        }
                        if (!snapshot.hasData) {
                          return const Center(
                            child: CircularProgressIndicator(),
                          );
                        }
                        return _relations(data, snapshot.requireData);
                      },
                    ),
                  },
                );
              },
            ),
          ),
        ),
      ),
    ),
  );

  Widget _heading(String title) => Padding(
    padding: const EdgeInsets.only(top: 20, bottom: 8),
    child: Text(title, style: Theme.of(context).textTheme.titleLarge),
  );
  Widget _count(String title, int count, VoidCallback open) =>
      OutlinedButton(onPressed: open, child: Text('$title  $count'));
  Widget _rate(int approved, int total) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text('승인 완료 $approved / $total   ·   ${approvalRate(approved, total)}'),
      const SizedBox(height: 8),
      LinearProgressIndicator(
        value: total == 0 ? 0 : approved / total,
        minHeight: 6,
      ),
      const SizedBox(height: 10),
    ],
  );

  List<RelationApproval> _records(ApprovalSummary data, _Record mode) =>
      switch (mode) {
        _Record.deleted => data.deleted,
        _Record.ordinary => const [],
        _ =>
          data.candidates
              .where(
                (e) =>
                    e.active?.action ==
                    (mode == _Record.held
                        ? RelationAction.hold
                        : RelationAction.reject),
              )
              .toList(),
      };

  Widget _overview(ApprovalSummary data) {
    final approved = data.strong
        .where((e) => e.status == MeaningStatus.approved)
        .length;
    final missing = data.words(WordScope.missing).toList();
    final unused = missing.where((e) => e.notUsed).length;
    final total = data.strong.length + data.duplicateNumbers.length;
    void showWords(WordScope selected, [MeaningStatus? filter]) => setState(() {
      scope = selected;
      status = filter;
      page = _Page.words;
    });
    return ListView(
      key: const PageStorageKey('approval-overview'),
      children: [
        SelectableText(
          '작업 DB   ${data.path}',
          style: Theme.of(context).textTheme.bodySmall,
        ),
        _heading('의미 승인 · 전체 Strong'),
        _rate(approved, total),
        Text(
          '등록 기준  ${approvalRate(approved, total - missing.length)}  ·  등록 ${total - missing.length}개',
        ),
        Text(
          '미등록 ${missing.length}개는 미승인에 포함됩니다. 그중 그리스어 Not Used $unused개, 히브리어 ${missing.where((e) => e.strong!.startsWith("H")).length}개',
        ),
        if (data.duplicateNumbers.isNotEmpty)
          Text(
            '중복 ${data.duplicateNumbers.length}개 번호는 상태 합계에서 제외했습니다. 개별 대상을 확인하세요.',
          ),
        Wrap(
          spacing: 8,
          children: [
            for (final s in MeaningStatus.values)
              _count(
                s.label,
                data.strong.where((e) => e.status == s).length,
                () => showWords(WordScope.strong, s),
              ),
          ],
        ),
        Wrap(
          spacing: 8,
          children: [
            for (final s in WordScope.values)
              if (s != WordScope.ambiguous || data.ambiguous.isNotEmpty)
                TextButton(
                  onPressed: () => showWords(s),
                  child: Text('${s.label} ${data.words(s).length}'),
                ),
          ],
        ),
        const Divider(),
        for (final group in RelationScope.values)
          Builder(
            builder: (context) {
              final list = data.current.where(group.includes).toList();
              void show([String? label]) => setState(() {
                relationScope = group;
                category = null;
                relationStatus = label;
                page = _Page.relations;
              });
              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _heading(group.label),
                  _rate(list.where((e) => e.approved).length, list.length),
                  Wrap(
                    spacing: 8,
                    children: [
                      _count('전체', list.length, show),
                      for (final s in MeaningStatus.values)
                        _count(
                          s.label,
                          list.where((e) => e.label == s.label).length,
                          () => show(s.label),
                        ),
                    ],
                  ),
                ],
              );
            },
          ),
        const Divider(),
        _heading('관계 판단 기록'),
        const Text('현재 관계 승인율에서 제외됩니다. 실행 취소된 삭제는 집계하지 않습니다.'),
        Wrap(
          spacing: 8,
          children: [
            for (final mode in _Record.values)
              _count(
                mode.label,
                mode == _Record.ordinary
                    ? data.ordinary.length
                    : _records(data, mode).length,
                () => setState(() {
                  page = _Page.decisions;
                  record = mode;
                }),
              ),
          ],
        ),
        const SizedBox(height: 24),
      ],
    );
  }

  Future<void> _open(String id) async {
    final item = await controller.words
        .getWordDetailLikeDisplayItemByIdForDetailScreen(id);
    if (!mounted) return;
    if (item == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('대상을 찾을 수 없습니다. 새로고침해 주세요.')),
      );
      return;
    }
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => WordDetailScreen(wordId: id, initialDisplayItem: item),
      ),
    );
  }

  Widget _words(ApprovalSummary data) {
    final list = controller.filtered(scope, status);
    return Column(
      children: [
        TextField(
          controller: input,
          onSubmitted: controller.search,
          decoration: InputDecoration(
            labelText: '표기·음역·발음·의미·Strong',
            suffixIcon: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                IconButton(
                  tooltip: '검색',
                  onPressed: () => controller.search(input.text),
                  icon: const Icon(Icons.search),
                ),
                IconButton(
                  tooltip: '검색어 지우기',
                  onPressed: () {
                    input.clear();
                    controller.search('');
                  },
                  icon: const Icon(Icons.clear),
                ),
              ],
            ),
          ),
        ),
        Wrap(
          spacing: 16,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            DropdownButton<WordScope>(
              value: scope,
              items: [
                for (final s in WordScope.values)
                  DropdownMenuItem(value: s, child: Text(s.label)),
              ],
              onChanged: (v) => setState(() => scope = v!),
            ),
            DropdownButton<MeaningStatus?>(
              value: status,
              hint: const Text('전체 상태'),
              items: [
                const DropdownMenuItem<MeaningStatus?>(
                  value: null,
                  child: Text('전체 상태'),
                ),
                for (final s in MeaningStatus.values)
                  DropdownMenuItem(value: s, child: Text(s.label)),
              ],
              onChanged: (v) => setState(() => status = v),
            ),
            Text('${list.length}개'),
          ],
        ),
        Expanded(
          child: ListView.builder(
            key: ValueKey((scope, status, controller.query)),
            itemCount: list.length,
            itemBuilder: (c, i) {
              final row = list[i];
              return ListTile(
                title: row.caption == null
                    ? Text(row.title)
                    : Tooltip(
                        message: '단어 ID · ${row.id}',
                        child: Text(row.title),
                      ),
                subtitle: Text(
                  row.missing
                      ? (row.notUsed ? 'DB 미등록 · Not Used' : 'DB 미등록')
                      : row.caption?.subtitle(row.preview) ??
                            [
                              if (scope == WordScope.ambiguous) row.id!,
                              row.preview.isEmpty ? '의미 없음' : row.preview,
                            ].join(' · '),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
                trailing: Text(row.status.label),
                onTap: row.missing ? null : () => _open(row.id!),
              );
            },
          ),
        ),
      ],
    );
  }

  Widget _relations(ApprovalSummary data, RelationPresentation names) {
    final decisions = page == _Page.decisions;
    if (decisions && record == _Record.ordinary) {
      return ListView.builder(
        itemCount: data.ordinary.length,
        itemBuilder: (c, i) {
          final row = data.ordinary[i];
          return ListTile(
            title: Text('일반 삭제 · 관계 ${row.id}'),
            subtitle: Tooltip(
              message: '${row.a} · ${row.b}',
              child: Text(
                '${row.date}\n${data.historicalTitle(row.a)} · ${data.historicalTitle(row.b)}',
              ),
            ),
          );
        },
      );
    }
    final rows = decisions
        ? _records(data, record)
        : data.current
              .where(relationScope.includes)
              .where(
                (r) => category == null || (r.value.category ?? '') == category,
              )
              .where((r) => relationStatus == null || r.label == relationStatus)
              .toList();
    return Column(
      children: [
        if (decisions)
          Text('${record.label} · ${rows.length}건')
        else
          Wrap(
            spacing: 12,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              DropdownButton<RelationScope>(
                value: relationScope,
                items: [
                  for (final s in RelationScope.values)
                    DropdownMenuItem(value: s, child: Text(s.label)),
                ],
                onChanged: (v) => setState(() => relationScope = v!),
              ),
              DropdownButton<String?>(
                value: category,
                hint: const Text('전체 분류'),
                items: [
                  const DropdownMenuItem<String?>(
                    value: null,
                    child: Text('전체 분류'),
                  ),
                  for (final code in {
                    ...names.categories.keys,
                    ...data.current.map((e) => e.value.category ?? ''),
                    ?category,
                  })
                    DropdownMenuItem(
                      value: code,
                      child: Text(
                        names.categories[code] ?? (code.isEmpty ? '미지정' : code),
                      ),
                    ),
                ],
                onChanged: (v) => setState(() => category = v),
              ),
              DropdownButton<String?>(
                value: relationStatus,
                hint: const Text('전체 상태'),
                items: [
                  const DropdownMenuItem<String?>(
                    value: null,
                    child: Text('전체 상태'),
                  ),
                  for (final s in MeaningStatus.values)
                    DropdownMenuItem(value: s.label, child: Text(s.label)),
                ],
                onChanged: (v) => setState(() => relationStatus = v),
              ),
              Text('${rows.length}건'),
            ],
          ),
        Expanded(
          child: ListView.builder(
            key: ValueKey((relationScope, category, relationStatus, record)),
            itemCount: rows.length,
            itemBuilder: (c, i) {
              final row = rows[i];
              return ExpansionTile(
                key: ValueKey(row.value.key),
                title: Text(names.pair(row)),
                subtitle: Text(
                  '${row.label} · ${names.field(row, row.value, "category_code")} · ${names.field(row, row.value, "status_code")}',
                ),
                children: [
                  RelationDetails(names, row, row.value),
                  RelationApprovalSection(
                    state: row,
                    names: names,
                    onChanged: () {},
                  ),
                  Wrap(
                    children: [
                      for (final id in [row.value.a, row.value.b])
                        TextButton(
                          onPressed: () => _open(id),
                          child: Text('${row.endpoint(id)} 상세'),
                        ),
                    ],
                  ),
                ],
              );
            },
          ),
        ),
      ],
    );
  }
}
