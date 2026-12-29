import 'package:flutter/material.dart';
import 'readability.dart';

// 설명서에서 사용하는 서식만 읽는다. 알 수 없는 형식은 본문으로 남긴다.
enum ManualKind { paragraph, heading, caution, danger, example, bullet, table }

final _inline = RegExp(r'\*\*([^*\n]+)\*\*|`([^`\n]+)`');
final _notice = RegExp(r'^> \*\*(주의|경고|예시)\*\* ');

class ManualBlock {
  const ManualBlock(this.kind, this.source);
  final ManualKind kind;
  final String source;
  String get text => source.replaceAllMapped(_inline, (m) => m[1] ?? m[2]!);
  String get label => switch (kind) {
    ManualKind.danger => '경고',
    ManualKind.caution => '주의',
    ManualKind.example => '예시',
    _ => '',
  };
  String get searchable => '$label $text';

  static List<ManualBlock> parse(String body) {
    final blocks = <ManualBlock>[];
    for (var part in body.replaceAll('\r\n', '\n').split(RegExp(r'\n\n+'))) {
      if (part.startsWith('## ')) {
        final lines = part.split('\n');
        blocks.add(ManualBlock(ManualKind.heading, lines.first.substring(3)));
        part = lines.skip(1).join('\n');
      }
      if (part.trim().isEmpty) continue;
      final rows = part.split('\n');
      final notice = _notice.firstMatch(part);
      if (notice != null) {
        final kind = switch (notice[1]) {
          '경고' => ManualKind.danger,
          '주의' => ManualKind.caution,
          _ => ManualKind.example,
        };
        blocks.add(
          ManualBlock(
            kind,
            part.substring(notice.end).replaceAll('\n> ', '\n'),
          ),
        );
      } else if (rows.every((r) => r.startsWith('- '))) {
        for (final r in rows) {
          blocks.add(ManualBlock(ManualKind.bullet, r.substring(2)));
        }
      } else if (rows.length > 1 &&
          rows.every((r) => r.split('|').length == 3)) {
        blocks.add(ManualBlock(ManualKind.table, part));
      } else {
        blocks.add(ManualBlock(ManualKind.paragraph, part));
      }
    }
    return blocks;
  }
}

class ManualSection extends StatelessWidget {
  const ManualSection(this.block, {required this.highlight, super.key});
  final ManualBlock block;
  final bool highlight;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final sizes = Readability.of(context);
    final body = Readability.article(sizes).copyWith(color: colors.onSurface);
    final heading = body.copyWith(
      fontSize: 20 * sizes.factor,
      height: 1.4,
      fontWeight: FontWeight.w700,
    );
    final label = body.copyWith(
      fontSize: 15 * sizes.factor,
      fontWeight: FontWeight.w700,
    );
    final file = body.copyWith(
      fontSize: 16 * sizes.factor,
      fontWeight: FontWeight.w600,
      backgroundColor: colors.surfaceContainerHighest,
    );
    final action = body.copyWith(
      color: colors.onSecondaryContainer,
      backgroundColor: colors.secondaryContainer,
      fontWeight: FontWeight.w700,
    );
    final content = SelectableText.rich(
      TextSpan(children: block.source.splitMapJoinSpans(action, file)),
      style: body,
    );
    Widget callout() {
      final (icon, tint) = switch (block.kind) {
        ManualKind.danger => (Icons.warning_amber_rounded, colors.error),
        ManualKind.caution => (Icons.info_outline, colors.tertiary),
        _ => (Icons.lightbulb_outline, colors.primary),
      };
      return Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: Color.alphaBlend(tint.withValues(alpha: .06), colors.surface),
          border: Border.all(color: tint.withValues(alpha: .5)),
          borderRadius: BorderRadius.circular(10),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Icon(icon, color: tint, size: 21),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    block.label,
                    style: body.copyWith(
                      fontWeight: FontWeight.w700,
                      color: tint,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            content,
          ],
        ),
      );
    }

    final section = switch (block.kind) {
      ManualKind.heading => Semantics(
        header: true,
        child: SelectableText(block.text, style: heading),
      ),
      ManualKind.table => _Comparison(block.source, body, label, file),
      ManualKind.bullet => Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('•  ', style: body.copyWith(color: colors.primary)),
          Expanded(child: content),
        ],
      ),
      ManualKind.caution ||
      ManualKind.danger ||
      ManualKind.example => callout(),
      ManualKind.paragraph => content,
    };
    return Padding(
      padding: EdgeInsets.only(
        top: switch (block.kind) {
          ManualKind.heading => 28,
          ManualKind.bullet => 6,
          _ => 12,
        },
      ),
      child: highlight
          ? Container(
              key: const ValueKey('manual-hit'),
              padding: const EdgeInsets.only(left: 10, top: 4, bottom: 4),
              decoration: BoxDecoration(
                color: colors.primary.withValues(alpha: .08),
                border: Border(
                  left: BorderSide(color: colors.primary, width: 4),
                ),
              ),
              child: section,
            )
          : section,
    );
  }
}

extension on String {
  List<TextSpan> splitMapJoinSpans(TextStyle action, TextStyle file) {
    final spans = <TextSpan>[];
    var start = 0;
    for (final m in _inline.allMatches(this)) {
      if (start < m.start) spans.add(TextSpan(text: substring(start, m.start)));
      spans.add(
        TextSpan(text: m[1] ?? m[2]!, style: m[1] != null ? action : file),
      );
      start = m.end;
    }
    if (start < length) spans.add(TextSpan(text: substring(start)));
    return spans;
  }
}

class _Comparison extends StatelessWidget {
  const _Comparison(this.source, this.body, this.label, this.file);
  final String source;
  final TextStyle body, label, file;
  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final rows = source
        .split('\n')
        .map((r) => r.split('|').map((c) => c.trim()).toList())
        .toList();
    final header = rows.first;
    return LayoutBuilder(
      builder: (context, box) {
        final size = MediaQuery.textScalerOf(context).scale(body.fontSize!);
        if (box.maxWidth < 30 * size) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (final row in rows.skip(1))
                Card.outlined(
                  margin: const EdgeInsets.only(bottom: 10),
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        for (final (i, value) in row.indexed) ...[
                          if (i > 0) const SizedBox(height: 8),
                          Text(
                            header[i],
                            style: label.copyWith(
                              color: colors.onSurfaceVariant,
                            ),
                          ),
                          SelectableText(value, style: i == 1 ? file : body),
                        ],
                      ],
                    ),
                  ),
                ),
            ],
          );
        }
        return Table(
          columnWidths: const {
            0: FlexColumnWidth(3),
            1: FlexColumnWidth(2),
            2: FlexColumnWidth(6),
          },
          border: TableBorder.all(color: colors.outlineVariant),
          children: [
            for (final (i, row) in rows.indexed)
              TableRow(
                decoration: i == 0
                    ? BoxDecoration(color: colors.surfaceContainerHighest)
                    : null,
                children: [
                  for (final (j, value) in row.indexed)
                    Padding(
                      padding: const EdgeInsets.all(10),
                      child: SelectableText(
                        value,
                        style: i == 0
                            ? label
                            : j == 1
                            ? file
                            : body,
                      ),
                    ),
                ],
              ),
          ],
        );
      },
    );
  }
}
