import 'strong_number_display.dart';
import 'package:flutter/material.dart';
import '../domain/home/home_search_result_display_item.dart';
import '../domain/word/approval_summary.dart';
import '../domain/word/duplicate_candidate_display_item.dart';
import 'readability.dart';

/// 펼침은 행의 열기·선택 동작과 별개로 처리한다.
class WordResultSummary extends StatefulWidget {
  const WordResultSummary._(
    this.title,
    this.strong,
    this.status,
    this.fields, {
    required super.key,
    this.technicalId,
    this.candidate,
  });
  final String title;
  final String? strong, status, technicalId;
  final int? candidate;
  final List<(String, String?)> fields;
  factory WordResultSummary.search(HomeSearchResultDisplayItem item) {
    final name = item.representativeSpelling?.trim() ?? '';
    return WordResultSummary._(
      name.isEmpty ? '대표 표기 없음' : name,
      item.displayStrongNumber,
      item.approvalStatus?.label,
      [
        ('음역', item.representativeTransliteration),
        ('발음', item.representativePronunciation),
        ('의미', item.subtitleMeaning),
      ],
      key: ValueKey(item),
      technicalId: name.isEmpty ? item.wordId : null,
    );
  }
  factory WordResultSummary.approval(ApprovalWord row, {int? candidate}) {
    final caption = row.caption;
    return WordResultSummary._(
      caption == null
          ? (row.strong == null ? row.title : displayStrong(row.title))
          : (caption.spelling?.trim().isNotEmpty == true
                ? caption.spelling!
                : '표기 없음'),
      caption == null ? null : row.strong,
      row.status.label,
      row.missing
          ? [('', row.notUsed ? 'DB 미등록 · Not Used' : 'DB 미등록')]
          : [
              ('언어', caption?.language),
              ('음역', caption?.transliteration),
              ('발음', caption?.pronunciation),
              (
                '의미',
                row.preview.isNotEmpty
                    ? row.preview
                    : caption?.meaning ?? '의미 없음',
              ),
            ],
      key: ValueKey(row),
      technicalId: caption != null || candidate != null ? row.id : null,
      candidate: candidate,
    );
  }
  @override
  State<WordResultSummary> createState() => _WordResultSummaryState();
}

class _WordResultSummaryState extends State<WordResultSummary> {
  bool expanded = false;
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    Widget line(String value, TextStyle? style, {int lines = 1}) => Text(
      value,
      style: style,
      maxLines: expanded ? null : lines,
      overflow: expanded ? TextOverflow.visible : TextOverflow.ellipsis,
    );
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: line(
                  widget.title,
                  theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
              IconButton(
                tooltip: expanded ? '내용 접기' : '전체 내용 보기',
                onPressed: () => setState(() => expanded = !expanded),
                icon: Icon(expanded ? Icons.expand_less : Icons.expand_more),
              ),
            ],
          ),
          Wrap(
            spacing: 10,
            runSpacing: 4,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              if (widget.strong?.trim().isNotEmpty == true)
                Text(
                  displayStrong(widget.strong!),
                  style: Readability.status(context),
                ),
              if (widget.candidate != null)
                Text(
                  '후보 ${widget.candidate}',
                  style: theme.textTheme.labelLarge,
                ),
              if (widget.status != null)
                DecoratedBox(
                  decoration: BoxDecoration(
                    color: colors.secondaryContainer,
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 3,
                    ),
                    child: Text(
                      widget.status!,
                      style: theme.textTheme.labelLarge?.copyWith(
                        color: colors.onSecondaryContainer,
                      ),
                    ),
                  ),
                ),
            ],
          ),
          for (final (label, value) in widget.fields)
            if (value != null && value.trim().isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 3),
                child: Text.rich(
                  TextSpan(
                    children: [
                      if (label.isNotEmpty)
                        TextSpan(
                          text: '$label  ',
                          style: Readability.technical(
                            context,
                          ).copyWith(fontWeight: FontWeight.w600),
                        ),
                      TextSpan(text: value),
                    ],
                  ),
                  style: theme.textTheme.bodyMedium,
                  maxLines: expanded
                      ? null
                      : label == '의미'
                      ? 2
                      : 1,
                  overflow: expanded
                      ? TextOverflow.visible
                      : TextOverflow.ellipsis,
                ),
              ),
          if (expanded && widget.technicalId != null)
            WordTechnicalId(widget.technicalId!),
        ],
      ),
    );
  }
}

class WordTechnicalId extends StatelessWidget {
  const WordTechnicalId(this.id, {super.key});
  final String id;
  @override
  Widget build(BuildContext context) => ExpansionTile(
    title: Text('기술 정보', style: Readability.technical(context)),
    tilePadding: EdgeInsets.zero,
    expandedCrossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Text('단어 ID', style: Readability.status(context)),
      SelectableText(id, style: Readability.technical(context)),
      const SizedBox(height: 8),
    ],
  );
}

class DuplicateWordDialog extends StatelessWidget {
  const DuplicateWordDialog({
    super.key,
    required this.candidates,
    required this.byStrong,
    required this.continueLabel,
  });
  final List<DuplicateCandidateDisplayItem> candidates;
  final bool byStrong;
  final String continueLabel;
  @override
  Widget build(BuildContext context) => AlertDialog(
    insetPadding: const EdgeInsets.all(14),
    scrollable: true,
    title: const Text('중복 가능성 경고'),
    content: SizedBox(
      width: 560,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            byStrong
                ? '같은 스트롱 번호를 가진 기존 단어가 있습니다.'
                : '같은 언어와 대표 표기를 가진 기존 단어가 있습니다.',
            style: Readability.warning(context),
          ),
          const SizedBox(height: 10),
          for (final (i, c) in candidates.indexed)
            Card.outlined(
              margin: const EdgeInsets.only(bottom: 10),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(14, 12, 14, 4),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text('후보 ${i + 1}', style: Readability.status(context)),
                    Text(
                      c.representativeSpelling.trim().isEmpty
                          ? '표기 없음'
                          : c.representativeSpelling,
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    Wrap(
                      spacing: 16,
                      children: [
                        if (c.language.trim().isNotEmpty) Text(c.language),
                        Text(
                          c.strongNumber.trim().isEmpty
                              ? 'Strong 번호 없음'
                              : displayStrong(c.strongNumber),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Text(
                      c.primaryMeaning.trim().isEmpty
                          ? '등록 의미 없음'
                          : '첫 번째 의미 · ${c.primaryMeaning}',
                    ),
                    WordTechnicalId(c.wordId),
                  ],
                ),
              ),
            ),
        ],
      ),
    ),
    actions: [
      TextButton(
        autofocus: true,
        onPressed: () => Navigator.pop(context, false),
        child: const Text('취소'),
      ),
      ElevatedButton(
        onPressed: () => Navigator.pop(context, true),
        child: Text(continueLabel),
      ),
    ],
  );
}

class ExplorerWordContext extends StatelessWidget {
  const ExplorerWordContext({
    super.key,
    required this.center,
    required this.selected,
    required this.centerId,
    required this.selectedId,
  });
  final String center, selected, centerId;
  final String? selectedId;
  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final same = centerId.isNotEmpty && selectedId == centerId;
    Widget line(String role, String label, String? id) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            spacing: 12,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(role, style: Readability.status(context)),
              Text(label, style: Theme.of(context).textTheme.bodyMedium),
            ],
          ),
          if (id != null && label == '표시 정보 없음') WordTechnicalId(id),
        ],
      ),
    );
    return ColoredBox(
      color: colors.surfaceContainerHighest,
      child: SingleChildScrollView(
        primary: false,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            line('중심 단어', center, centerId),
            line('선택 단어', same ? '중심 단어와 동일' : selected, selectedId),
          ],
        ),
      ),
    );
  }
}
