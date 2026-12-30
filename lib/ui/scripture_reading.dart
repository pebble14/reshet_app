import 'package:flutter/material.dart';
import '../data/repositories/scripture_repository.dart';
import 'readability.dart';

TextDirection editionDirection(String edition) =>
    edition == 'OSHB' ? TextDirection.rtl : TextDirection.ltr;

// 원자료 문자열에 공백이나 방향 제어 문자를 넣지 않는다.
TextStyle originalStyle(BuildContext context, {double? size, Color? color}) =>
    TextStyle(
      fontSize: size ?? Readability.of(context).original.toDouble(),
      height: 1.65,
      leadingDistribution: TextLeadingDistribution.even,
      fontFamilyFallback: const ['Segoe UI', 'Arial'],
      color: color ?? Theme.of(context).colorScheme.onSurface,
    );

class OriginalText extends StatelessWidget {
  const OriginalText(
    this.value,
    this.edition, {
    super.key,
    this.size,
    this.color,
  });
  final String value, edition;
  final double? size;
  final Color? color;

  @override
  Widget build(BuildContext context) => Text(
    value,
    textDirection: editionDirection(edition),
    style: originalStyle(context, size: size, color: color),
  );
}

enum TokenMark { none, selected, related }

class PassageToken extends StatelessWidget {
  const PassageToken(
    this.value,
    this.edition, {
    super.key,
    required this.mark,
    this.size,
    this.onTap,
    this.tapKey,
  });
  final String value, edition;
  final TokenMark mark;
  final double? size;
  final VoidCallback? onTap;
  final Key? tapKey;

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    final active = mark == TokenMark.selected;
    final marked = mark != TokenMark.none;
    final content = Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: OriginalText(
        value,
        edition,
        size: size,
        color: active
            ? c.onPrimary
            : marked
            ? c.onSecondaryContainer
            : c.onSurface,
      ),
    );
    if (!marked && onTap == null) return content;
    return Material(
      color: active
          ? c.primary
          : marked
          ? c.secondaryContainer
          : Colors.transparent,
      shape: RoundedRectangleBorder(
        side: marked
            ? BorderSide(
                width: active ? 2 : 1,
                color: active ? c.onPrimary : c.outline,
              )
            : BorderSide.none,
        borderRadius: BorderRadius.circular(4),
      ),
      child: onTap == null
          ? content
          : InkWell(key: tapKey, onTap: onTap, child: content),
    );
  }
}

class PassageStatus extends StatelessWidget {
  const PassageStatus(this.label, {super.key});
  final String label;
  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Align(
      alignment: AlignmentDirectional.centerStart,
      child: Container(
        margin: const EdgeInsets.symmetric(vertical: 4),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        decoration: BoxDecoration(
          color: colors.surfaceContainerHigh,
          border: Border(left: BorderSide(color: colors.primary, width: 3)),
        ),
        child: Text(label, style: Theme.of(context).textTheme.titleSmall),
      ),
    );
  }
}

class EditionSource extends StatelessWidget {
  const EditionSource(this.book, {super.key});
  final ReadingBook book;
  @override
  Widget build(BuildContext context) {
    final heading = Theme.of(context).textTheme.titleMedium;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text('판본과 이용 조건', style: heading),
        const SizedBox(height: 6),
        SelectableText(credits(book.edition, book.schema)),
        const SizedBox(height: 12),
        Text('원자료', style: heading),
        Container(
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            color: Theme.of(context).colorScheme.surfaceContainerLowest,
            borderRadius: BorderRadius.circular(8),
          ),
          child: SelectableText(
            book.source,
            style: Readability.technical(context),
          ),
        ),
        ExpansionTile(
          tilePadding: EdgeInsets.zero,
          title: const Text('기술 정보'),
          expandedCrossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SelectableText(
              RegExp(r'^[a-fA-F0-9]{64}$').hasMatch(book.version)
                  ? '원자료 SHA-256\n${book.version}'
                  : '자료 버전\n${book.version}',
              style: Readability.technical(context),
            ),
            if (book.analysisInfo.isNotEmpty)
              SelectableText(
                book.analysisInfo,
                style: Readability.technical(context),
              ),
          ],
        ),
      ],
    );
  }
}
