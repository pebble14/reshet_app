import 'strong_number_display.dart';
import 'package:flutter/material.dart';
import '../data/models/translation.dart';
import 'readability.dart';
import 'reader_book_names.dart';

String _position(TranslationRange r) {
  final part = r.start == null ? '' : ' [${r.start! + 1}–${r.end}]';
  final repeat = r.occurrence > 1 ? ' (반복 ${r.occurrence})' : '';
  return '${r.chapter}:${r.verse}$repeat$part';
}

bool _continues(TranslationRange a, TranslationRange b) {
  if (a.book != b.book ||
      a.edition != b.edition ||
      a.reading != b.reading ||
      a.version != b.version ||
      a.parsing != b.parsing ||
      a.chapter != b.chapter ||
      a.citation != b.citation ||
      a.start != null ||
      b.start != null ||
      a.occurrence != 1 ||
      b.occurrence != 1) {
    return false;
  }
  final n = int.tryParse(a.verse);
  return n != null && n.toString() == a.verse && (n + 1).toString() == b.verse;
}

/// 저장된 순서를 지킨다. 같은 판본의 연속된 절 전체만 한 범위로 표시한다.
List<({String address, String edition})> passageGroups(
  List<TranslationRange> ranges,
) {
  final result = <({String address, String edition})>[];
  for (var i = 0; i < ranges.length; i++) {
    final r = ranges[i];
    final start = i;
    while (i + 1 < ranges.length && _continues(ranges[i], ranges[i + 1])) {
      i++;
    }
    final last = i == start ? '' : '–${ranges[i].verse}';
    result.add((
      address:
          '${r.citation ? "인용 · " : ""}${readerBookName(r.book)} ${_position(r)}$last',
      edition: r.reading,
    ));
  }
  return result;
}

class PassageHeading extends StatelessWidget {
  const PassageHeading(this.ranges, {super.key});
  final List<TranslationRange> ranges;
  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      for (final group in passageGroups(ranges))
        Padding(
          padding: const EdgeInsets.only(bottom: 6),
          child: Wrap(
            spacing: 12,
            runSpacing: 2,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(
                group.address,
                style: Theme.of(context).textTheme.titleMedium,
              ),
              Text(group.edition, style: Readability.technical(context)),
            ],
          ),
        ),
    ],
  );
}

class PassageDetails extends StatelessWidget {
  const PassageDetails(this.ranges, {super.key});
  final List<TranslationRange> ranges;
  @override
  Widget build(BuildContext context) {
    final bySource =
        <(String, String, String, String), List<TranslationRange>>{};
    for (final r in ranges) {
      bySource
          .putIfAbsent((r.edition, r.reading, r.version, r.parsing), () => [])
          .add(r);
    }
    return ExpansionTile(
      key: const PageStorageKey('passage-details'),
      tilePadding: EdgeInsets.zero,
      title: const Text('원문 및 버전 정보'),
      expandedCrossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final (index, group) in bySource.values.indexed) ...[
          Text(
            '${group.first.reading} · ${group.first.edition}',
            style: Readability.status(context),
          ),
          for (final r in group)
            Text(
              '${r.citation ? "인용 · " : ""}${readerBookName(r.book)} ${_position(r)}',
            ),
          DetailField(
            '원문 버전',
            group.first.version,
            key: PageStorageKey(('version', index)),
            technical: true,
          ),
          if (group.first.parsing.isNotEmpty)
            DetailField(
              '분석 버전',
              group.first.parsing,
              key: PageStorageKey(('parsing', index)),
              technical: true,
            ),
          const Divider(),
        ],
      ],
    );
  }
}

class DetailField extends StatelessWidget {
  const DetailField(
    this.label,
    this.value, {
    this.technical = false,
    this.question = false,
    super.key,
  });
  final String label, value;
  final bool technical, question;
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              if (question)
                Padding(
                  padding: const EdgeInsets.only(right: 6),
                  child: Icon(
                    Icons.help_outline,
                    size: 20,
                    color: theme.colorScheme.primary,
                  ),
                ),
              Expanded(child: Text(label, style: Readability.status(context))),
            ],
          ),
          const SizedBox(height: 4),
          SelectableText(
            value,
            key: PageStorageKey('translation-field-$label'),
            style: technical
                ? Readability.technical(context)
                : theme.textTheme.bodyMedium,
          ),
        ],
      ),
    );
  }
}

class EvidenceCard extends StatelessWidget {
  const EvidenceCard(
    this.evidence,
    this.ranges, {
    super.key,
    this.number,
    this.warning,
    this.remove,
  });
  final TranslationEvidence evidence;
  final List<TranslationRange> ranges;
  final int? number;
  final Widget? warning;
  final VoidCallback? remove;
  @override
  Widget build(BuildContext context) {
    final e = evidence;
    final kind = switch (e.kind) {
      'word' => '관련 어휘',
      'variant' => '이문 선택',
      'occurrence' => '용례',
      _ => e.kind,
    };
    final link = e.range == null
        ? null
        : passageGroups([ranges[e.range!]]).single;
    return Card.outlined(
      margin: const EdgeInsets.symmetric(vertical: 6),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 12, 14, 4),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    [
                      if (number != null) '근거 $number',
                      kind,
                      if (e.strong?.trim().isNotEmpty == true)
                        displayStrong(e.strong!),
                    ].join(' · '),
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                ),
                if (remove != null)
                  IconButton(
                    tooltip: '근거 목록에서 제외',
                    onPressed: remove,
                    icon: const Icon(Icons.remove_circle_outline),
                  ),
              ],
            ),
            ?warning,
            DetailField(e.kind == 'word' ? '등록 어휘와 위치' : '기록 위치', e.location),
            if (e.reading.isNotEmpty)
              DetailField(e.kind == 'variant' ? '선택한 읽기' : '읽기', e.reading),
            if (e.form.isNotEmpty) DetailField('형태', e.form),
            if (link != null)
              DetailField('연결 구간', '${link.address} · ${link.edition}'),
            if (e.reason.isNotEmpty) DetailField('채택 이유', e.reason),
            ExpansionTile(
              tilePadding: EdgeInsets.zero,
              key: const PageStorageKey('evidence-source'),
              title: const Text('출처 및 버전'),
              expandedCrossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                DetailField('출처', e.source, technical: true),
                DetailField('자료 버전', e.version, technical: true),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// 독립된 본문만 선택·복사할 수 있도록 설명과 제목을 본문 밖에 둔다.
class TranslationSnapshot extends StatelessWidget {
  const TranslationSnapshot(this.text, {super.key});
  final TranslationText text;
  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        PassageHeading(text.ranges),
        const SizedBox(height: 6),
        DecoratedBox(
          decoration: BoxDecoration(
            color: colors.surfaceContainerLowest,
            border: Border.all(color: colors.outlineVariant),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text('번역문', style: Readability.status(context)),
                const SizedBox(height: 8),
                if (text.body.isEmpty)
                  Text('빈 초안', style: Readability.technical(context))
                else
                  SelectableText(
                    text.body,
                    key: const PageStorageKey('translation-preview-body'),
                    style: Readability.translation(context),
                  ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 8),
        if (text.reason.isNotEmpty) DetailField('번역 판단 이유', text.reason),
        if (text.question.isNotEmpty)
          DetailField('미해결 질문', text.question, question: true),
        if (text.evidence.isNotEmpty)
          ExpansionTile(
            tilePadding: EdgeInsets.zero,
            key: const PageStorageKey('translation-evidence'),
            title: Text('번역 근거 ${text.evidence.length}건'),
            expandedCrossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (final (i, e) in text.evidence.indexed)
                EvidenceCard(
                  e,
                  text.ranges,
                  key: PageStorageKey(('evidence', i)),
                  number: i + 1,
                ),
            ],
          ),
        PassageDetails(text.ranges),
      ],
    );
  }
}
