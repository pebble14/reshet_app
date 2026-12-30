import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'readability.dart';

Future<void> showLegalDocumentDialog(
  BuildContext context, {
  required String title,
  required String assetPath,
}) async {
  final text = await rootBundle.loadString(assetPath);
  if (!context.mounted) return;
  await showDialog<void>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 18),
      title: Text(title),
      content: SizedBox(
        width: 680,
        child: SingleChildScrollView(
          child: SelectableText.rich(_documentText(dialogContext, text)),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(dialogContext).pop(),
          child: const Text('닫기'),
        ),
      ],
    ),
  );
}

// 줄바꿈과 주소를 포함한 모든 문자를 같은 순서로 유지한다.
TextSpan _documentText(BuildContext context, String text) {
  final theme = Theme.of(context);
  final spans = <TextSpan>[];
  final url = RegExp(r'https?://[^\s]+');
  final lines = RegExp(
    r'[^\n]*\n|[^\n]+$',
  ).allMatches(text).map((m) => m[0]!).toList();
  for (var i = 0; i < lines.length; i++) {
    final line = lines[i];
    final value = line.trim();
    final isHeading =
        i == 0 ||
        (value.isNotEmpty &&
            value.length <= 48 &&
            lines[i - 1].trim().isEmpty &&
            (i + 1 == lines.length || lines[i + 1].trim().isEmpty) &&
            !value.contains(RegExp(r'[:/]|[.。]$')));
    if (isHeading) {
      spans.add(
        TextSpan(
          text: line,
          style: theme.textTheme.titleMedium?.copyWith(
            fontWeight: FontWeight.bold,
            color: theme.colorScheme.primary,
          ),
        ),
      );
      continue;
    }
    var start = 0;
    for (final match in url.allMatches(line)) {
      if (start < match.start) {
        spans.add(TextSpan(text: line.substring(start, match.start)));
      }
      spans.add(
        TextSpan(text: match[0], style: Readability.technical(context)),
      );
      start = match.end;
    }
    if (start < line.length) spans.add(TextSpan(text: line.substring(start)));
  }
  return TextSpan(
    style: theme.textTheme.bodyLarge?.copyWith(height: 1.65),
    children: spans,
  );
}
