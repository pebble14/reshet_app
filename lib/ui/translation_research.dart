import 'package:flutter/material.dart';
import '../data/models/translation.dart';
import '../data/repositories/occurrence_repository.dart';
import '../data/repositories/scripture_repository.dart';
import '../data/repositories/word_repository.dart';
import 'reader_book_names.dart';

/// 현재 번역에서 명시적으로 연 화면에만 전달한다.
class TranslationResearch {
  const TranslationResearch({
    required this.prepare,
    required this.read,
    required this.save,
    required this.scripture,
  });
  final Future<bool> Function() prepare;
  final TranslationText Function() read;
  final Future<bool> Function(TranslationText) save;
  final ScriptureRepository scripture;

  Future<void> recordWord(BuildContext context, String id) async {
    final item = await WordRepository()
        .getWordDetailLikeDisplayItemByIdForDetailScreen(id)
        .catchError((Object _) => null);
    if (!context.mounted) return;
    if (item == null) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('선택한 어휘를 확인할 수 없습니다.')));
      return;
    }
    await record(
      context,
      relatedWord(
        id,
        item.displayStrongNumber ?? '',
        item.representativeSpelling ?? item.displayStrongNumber ?? '등록 어휘',
      ),
    );
  }

  Future<void> record(
    BuildContext context, [
    TranslationEvidence? proposal,
  ]) async {
    if (!await prepare() || !context.mounted) return;
    final original = read();
    final next = await showDialog<TranslationText>(
      context: context,
      barrierDismissible: false,
      builder: (_) => _Notes(original, proposal, scripture),
    );
    if (next == null || !context.mounted) return;
    final saved = await save(next);
    if (!context.mounted || proposal == null) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(saved ? '번역 근거를 저장했습니다.' : '저장 실패 · 작성 화면에서 재시도하세요.'),
          duration: const Duration(seconds: 2),
        ),
      );
  }
}

class ResearchScope extends InheritedWidget {
  const ResearchScope({super.key, required this.session, required super.child});
  final TranslationResearch? session;
  static TranslationResearch? of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<ResearchScope>()?.session;
  @override
  bool updateShouldNotify(ResearchScope old) => old.session != session;
}

TranslationEvidence occurrenceEvidence(
  String code,
  Occurrence hit,
  ReadingBook b,
) {
  final position = hit.token == null
      ? '절 단위 · 단어 위치 미확인'
      : '${hit.token! + 1}번째';
  final order = hit.alignment == 'source' ? ' · 판본 어순 미확인' : '';
  return (
    kind: 'occurrence',
    range: null,
    wordId: null,
    strong: code,
    source: '${hit.profile} · ${hit.book} · ${b.sourceInfo}',
    version: b.version,
    location:
        '${readerBookName(hit.book)} (${hit.book}) ${hit.address} · $position$order\n${hit.ref} · 원자료 순번 ${hit.rawPosition}',
    reading: hit.reading,
    form: hit.forms,
    reason: '',
  );
}

TranslationEvidence relatedWord(
  String id,
  String number,
  String spelling, {
  ReadingBook? book,
  int? row,
  int? token,
  TokenAnalysis? analysis,
  bool loose = false,
}) {
  final v = book?.rows[row!];
  final pos = loose ? '절 단위 · 단어 위치 미확인' : '${(token ?? 0) + 1}번째';
  final ref = loose || v == null || v.references.isEmpty
      ? ''
      : ' · ${v.references[token!]}';
  return (
    kind: 'word',
    range: null,
    wordId: id,
    strong: occurrenceCode(number) ?? (number.isEmpty ? null : number),
    source: book == null
        ? 'Reshet 어휘'
        : '${book.edition} · ${book.code} · ${book.sourceInfo}',
    version: book?.version ?? '어휘 등록 정보 · 판본 없음',
    location: book == null
        ? spelling
        : '$spelling · ${readerBookName(book.code)} (${book.code}) ${v!.ref} · $pos$ref',
    reading: analysis?.reading ?? '',
    form: analysis?.code ?? '',
    reason: '',
  );
}

String _address(TranslationRange r) {
  final repeat = r.occurrence > 1 ? ' (${r.occurrence})' : '';
  final token = r.start == null ? '' : ' [${r.start! + 1}–${r.end}]';
  return '${r.reading} · ${readerBookName(r.book)} ${r.chapter}:${r.verse}$repeat$token';
}

Future<String> evidenceWarning(
  TranslationEvidence e,
  ScriptureRepository repo,
) async {
  final warnings = <String>[];
  if (e.wordId case final id?) {
    try {
      final item = await WordRepository()
          .getWordDetailLikeDisplayItemByIdForDetailScreen(id);
      if (item == null) {
        warnings.add('등록 어휘 연결 불가');
      } else if ((occurrenceCode(item.displayStrongNumber) ??
              item.displayStrongNumber) !=
          e.strong) {
        warnings.add('등록 번호 변경');
      }
    } catch (_) {
      warnings.add('등록 어휘 확인 불가');
    }
  }
  if (e.source != 'Reshet 어휘') {
    final parts = e.source.split(' · ');
    try {
      final book = await repo.load(parts.first, parts[1]);
      if (book.version != e.version) warnings.add('자료 버전 변경');
    } catch (_) {
      warnings.add('원문 자료 연결 불가');
    }
  }
  return warnings.isEmpty ? '' : '${warnings.join(' · ')} — 저장 당시 근거를 표시합니다.';
}

class _Notes extends StatefulWidget {
  const _Notes(this.base, this.proposal, this.scripture);
  final ScriptureRepository scripture;
  final TranslationText base;
  final TranslationEvidence? proposal;
  @override
  State<_Notes> createState() => _NotesState();
}

class _NotesState extends State<_Notes> {
  late final items = [...widget.base.evidence];
  late final reason = TextEditingController(text: widget.base.reason);
  late final question = TextEditingController(text: widget.base.question);
  final detail = TextEditingController();
  final variant = TextEditingController();
  int at = -1;
  String? error;
  @override
  void dispose() {
    for (final field in [reason, question, detail, variant]) {
      field.dispose();
    }
    super.dispose();
  }

  void submit() {
    final p = widget.proposal;
    final note = detail.text.trim();
    TranslationEvidence? add;
    if (p != null) {
      add = (
        kind: p.kind,
        range: at < 0 ? null : at,
        wordId: p.wordId,
        strong: p.strong,
        source: p.source,
        version: p.version,
        location: p.location,
        reading: p.reading,
        form: p.form,
        reason: note,
      );
    } else if (variant.text.trim().isNotEmpty || note.isNotEmpty) {
      if (variant.text.trim().isEmpty || note.isEmpty || at < 0) {
        setState(() => error = '이문은 해당 구간과 선택한 읽기, 선택 이유를 함께 기록하세요.');
        return;
      }
      final r = widget.base.ranges[at];
      add = (
        kind: 'variant',
        range: at,
        wordId: null,
        strong: null,
        source: '${r.edition} · ${r.book} · ${r.reference}',
        version: r.version,
        location: _address(r),
        reading: variant.text.trim(),
        form: '',
        reason: note,
      );
    }
    if (add != null && items.contains(add)) {
      setState(() => error = '같은 근거가 이미 있습니다.');
      return;
    }
    Navigator.pop(
      context,
      TranslationText(
        body: widget.base.body,
        ranges: widget.base.ranges,
        evidence: [...items, ?add],
        reason: reason.text,
        question: question.text,
      ),
    );
  }

  late final checks = <TranslationEvidence, Future<String>>{};
  Widget info(TranslationEvidence e, {int? index}) {
    final kind = switch (e.kind) {
      'word' => '관련 어휘',
      'variant' => '이문 선택',
      'occurrence' => '용례',
      _ => e.kind,
    };
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    [kind, if (e.strong != null) e.strong!].join(' · '),
                    style: Theme.of(context).textTheme.titleSmall,
                  ),
                ),
                if (index != null)
                  IconButton(
                    tooltip: '근거 목록에서 제외',
                    onPressed: () => setState(() => items.removeAt(index)),
                    icon: const Icon(Icons.remove_circle_outline),
                  ),
              ],
            ),
            Text(e.location),
            if (index != null)
              FutureBuilder<String>(
                key: ValueKey(e),
                future: checks.putIfAbsent(
                  e,
                  () => evidenceWarning(e, widget.scripture),
                ),
                builder: (_, s) => s.data == null || s.data!.isEmpty
                    ? const SizedBox.shrink()
                    : Text(
                        s.data!,
                        style: TextStyle(
                          color: Theme.of(context).colorScheme.error,
                        ),
                      ),
              ),
            if (e.reading.isNotEmpty || e.form.isNotEmpty)
              Text([e.reading, e.form].where((s) => s.isNotEmpty).join(' · ')),
            if (e.range != null)
              Text('연결 구간 · ${_address(widget.base.ranges[e.range!])}'),
            if (e.reason.isNotEmpty) Text('이유 · ${e.reason}'),
            ExpansionTile(
              title: const Text('출처 및 버전'),
              children: [SelectableText('${e.source}\n${e.version}')],
            ),
          ],
        ),
      ),
    );
  }

  Widget field(String title, TextEditingController c) => Padding(
    padding: const EdgeInsets.only(top: 14),
    child: TextField(
      controller: c,
      decoration: InputDecoration(
        labelText: title,
        border: const OutlineInputBorder(),
      ),
      minLines: 1,
      maxLines: 4,
    ),
  );
  @override
  Widget build(BuildContext context) {
    final proposal = widget.proposal;
    return AlertDialog(
      scrollable: true,
      title: Text(proposal == null ? '번역 근거와 질문' : '번역 근거 확인'),
      content: SizedBox(
        width: 560,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (proposal == null) ...[
              for (final (i, e) in items.indexed) info(e, index: i),
              if (items.isEmpty)
                const Text('단어 정보와 용례의 문맥 화면에서 근거를 추가할 수 있습니다.'),
              field('번역 판단 이유', reason),
              field('미해결 질문', question),
              const SizedBox(height: 20),
              Text(
                '이문 기록 · 선택 사항',
                style: Theme.of(context).textTheme.titleSmall,
              ),
            ] else
              info(proposal),
            DropdownButton<int>(
              value: at,
              isExpanded: true,
              items: [
                DropdownMenuItem(
                  value: -1,
                  child: Text(proposal == null ? '이문을 기록할 구간 선택' : '번역 문단 전체'),
                ),
                for (final (i, r) in widget.base.ranges.indexed)
                  DropdownMenuItem(
                    value: i,
                    child: Text(_address(r), overflow: TextOverflow.ellipsis),
                  ),
              ],
              onChanged: (v) => setState(() => at = v!),
            ),
            if (proposal == null) field('선택한 읽기와 대안', variant),
            field(proposal == null ? '이문 선택 이유' : '연결 이유 · 선택 사항', detail),
            if (error != null)
              Text(
                error!,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('취소'),
        ),
        FilledButton(
          onPressed: submit,
          child: Text(proposal == null ? '기록 저장' : '근거 추가'),
        ),
      ],
    );
  }
}
