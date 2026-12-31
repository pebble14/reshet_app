import 'strong_number_display.dart';
import 'package:flutter/material.dart';
import '../domain/graph/graph_center_word_display_item.dart';
import '../domain/graph/graph_word_label_display_item.dart';
import '../domain/graph/layout/graph_layout_options.dart';

enum PeripheralNodeLodLevel { lod1, lod2, lod3 }

final _nodeMeaningMiddleDot = RegExp(r'[\p{Zs}\t]*·[\p{Zs}\t]*', unicode: true);

String _formatNodeMeaning(String meaning) =>
    meaning.replaceAll(_nodeMeaningMiddleDot, '\u2009·\u2009');

// 말줄임은 각 필드 안에서만 한다. 지름에 맞춘 내부 직사각형에
// 실제 줄 높이가 넘칠 때만 전체 표시를 축소한다.
Widget _circleContent(double diameter, Widget child, {bool center = false}) {
  final width = diameter * (center ? 0.66 : .64);
  return SizedBox(
    width: width,
    height: diameter * (center ? 0.59 : .66),
    child: FittedBox(
      fit: BoxFit.scaleDown,
      child: SizedBox(width: width, child: child),
    ),
  );
}

Widget _meaningLine(String prefix, int index, String value, TextStyle style) {
  final role = index == 0 ? 'meaning' : 'meaning-${index + 1}';
  return Text(
    _formatNodeMeaning(value),
    key: ValueKey<String>('$prefix:$role'),
    textAlign: TextAlign.center,
    maxLines: 1,
    overflow: TextOverflow.ellipsis,
    style: style,
  );
}

Widget _extra(String prefix, int count, TextStyle style) => Text(
  '의미 +$count',
  key: ValueKey<String>('$prefix:remaining'),
  textAlign: TextAlign.center,
  maxLines: 1,
  overflow: TextOverflow.ellipsis,
  style: style.copyWith(fontWeight: FontWeight.w600),
);

Widget graphCenterLabels(
  GraphCenterWordDisplayItem displayItem,
  Color graphForeground,
) {
  final language = displayItem.language.trim();
  final strongNumber = displayStrong(displayItem.displayStrongNumber);
  final representativeSpelling = displayItem.representativeSpelling.trim();
  final spelling = representativeSpelling.isNotEmpty
      ? representativeSpelling
      : displayItem.wordId.trim();
  final transliteration = displayItem.representativeTransliteration.trim();
  final meanings = displayItem.nodeMeanings;
  final children = <Widget>[];

  void addNodeText(Widget child, {double gap = 6}) {
    if (children.isNotEmpty) {
      children.add(SizedBox(height: gap));
    }
    children.add(child);
  }

  if (language.isNotEmpty || strongNumber.isNotEmpty) {
    addNodeText(
      Text.rich(
        TextSpan(
          text: language,
          children: [
            if (strongNumber.isNotEmpty) ...[
              if (language.isNotEmpty) const TextSpan(text: ' · '),
              TextSpan(
                text: strongNumber,
                style: const TextStyle(fontWeight: FontWeight.w600),
              ),
            ],
          ],
        ),
        key: ValueKey<String>(
          'graph-center-node-line:${displayItem.wordId}:metadata',
        ),
        textAlign: TextAlign.center,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(fontSize: 12, height: 1.2, color: graphForeground),
      ),
      gap: 4,
    );
  }

  if (spelling.isNotEmpty) {
    addNodeText(
      Text(
        spelling,
        key: ValueKey<String>(
          'graph-center-node-line:${displayItem.wordId}:spelling',
        ),
        textAlign: TextAlign.center,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(
          fontSize: 20,
          height: 1.35,
          fontWeight: FontWeight.bold,
          color: graphForeground,
        ),
      ),
    );
  }

  if (transliteration.isNotEmpty) {
    addNodeText(
      Text(
        transliteration,
        key: ValueKey<String>(
          'graph-center-node-line:${displayItem.wordId}:transliteration',
        ),
        textAlign: TextAlign.center,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(fontSize: 13, height: 1.2, color: graphForeground),
      ),
      gap: 5,
    );
  }

  for (final (i, value) in meanings.lines.indexed) {
    addNodeText(
      _meaningLine(
        'graph-center-node-line:${displayItem.wordId}',
        i,
        value,
        TextStyle(
          fontSize: 13,
          height: 1.22,
          fontWeight: FontWeight.w600,
          color: graphForeground,
        ),
      ),
      gap: i == 0 ? (transliteration.isNotEmpty ? 6 : 4) : 2,
    );
  }
  if (meanings.remaining > 0) {
    addNodeText(
      _extra(
        'graph-center-node-line:${displayItem.wordId}',
        meanings.remaining,
        TextStyle(fontSize: 11, height: 1.2, color: graphForeground),
      ),
      gap: 3,
    );
  }
  return _circleContent(
    GraphNodeSize.center,
    Column(
      key: ValueKey<String>(
        'graph-center-node-semantic-anchor:${displayItem.wordId}',
      ),
      mainAxisSize: MainAxisSize.min,
      mainAxisAlignment: MainAxisAlignment.center,
      children: children,
    ),
    center: true,
  );
}

Widget graphPeripheralLabels(
  GraphWordLabelDisplayItem labelDisplay, {
  required PeripheralNodeLodLevel level,
  required double diameter,
  required TextStyle primaryLabelStyle,
  required TextStyle secondaryLabelStyle,
}) {
  final isLod3 = level == PeripheralNodeLodLevel.lod3;
  final prefix = 'graph-peripheral-node-lod-line:${labelDisplay.wordId}';
  final spellingLabel = labelDisplay.peripheralTitleLabel;
  final strongIdentityLabel = displayStrong(labelDisplay.displayStrongNumber);
  final languageLabel = labelDisplay.language.trim();
  final transliterationLabel = labelDisplay.representativeTransliteration
      .trim();
  final meanings = labelDisplay.nodeMeanings;
  final emphasizedLabelStyle = isLod3
      ? secondaryLabelStyle.copyWith(fontWeight: FontWeight.w600)
      : secondaryLabelStyle;

  Widget buildLabelLine(String role, String value, TextStyle style) {
    return Text(
      value,
      key: ValueKey<String>(
        'graph-peripheral-node-lod-line:${labelDisplay.wordId}:$role',
      ),
      textAlign: TextAlign.center,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: style,
    );
  }

  final labelLines = <Widget>[
    if (level == PeripheralNodeLodLevel.lod1) ...[
      if (strongIdentityLabel.isNotEmpty)
        buildLabelLine('strong', strongIdentityLabel, secondaryLabelStyle)
      else if (spellingLabel.isNotEmpty)
        buildLabelLine('spelling', spellingLabel, primaryLabelStyle),
    ] else ...[
      if (languageLabel.isNotEmpty)
        buildLabelLine('language', languageLabel, secondaryLabelStyle),
      if (strongIdentityLabel.isNotEmpty)
        buildLabelLine('strong', strongIdentityLabel, emphasizedLabelStyle),
      if (spellingLabel.isNotEmpty)
        buildLabelLine('spelling', spellingLabel, primaryLabelStyle),
      if (isLod3) ...[
        if (transliterationLabel.isNotEmpty)
          buildLabelLine(
            'transliteration',
            transliterationLabel,
            secondaryLabelStyle,
          ),

        if (meanings.lines.isNotEmpty) ...[
          if (transliterationLabel.isNotEmpty) const SizedBox(height: 2),
          for (final (i, value) in meanings.lines.indexed)
            _meaningLine(prefix, i, value, emphasizedLabelStyle),
          if (meanings.remaining > 0)
            _extra(prefix, meanings.remaining, secondaryLabelStyle),
        ],
      ],
    ],
  ];
  return _circleContent(
    diameter,
    Column(
      key: ValueKey<String>(
        'graph-peripheral-node-lod:${labelDisplay.wordId}:${level.name}',
      ),
      mainAxisSize: MainAxisSize.min,
      mainAxisAlignment: MainAxisAlignment.center,
      children: labelLines,
    ),
  );
}
