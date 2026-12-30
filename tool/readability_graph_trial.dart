// Windows 격리 시험용 진입점. 미리보기는 앱과 DB 초기화를 건너뛴다.
import 'package:flutter/material.dart';
import 'package:reshet_app/main.dart' as app;
import 'package:reshet_app/domain/graph/graph_meanings.dart';
import 'package:reshet_app/domain/graph/graph_center_word_display_item.dart';
import 'package:reshet_app/domain/graph/graph_word_label_display_item.dart';
import 'package:reshet_app/domain/graph/layout/graph_layout_options.dart';
import 'package:reshet_app/ui/graph_node_labels.dart';
import 'package:reshet_app/ui/readability.dart';

Future<void> main(List<String> args) async {
  if (args.contains('--r7-preview')) {
    runApp(const GraphPreview());
    return;
  }
  await app.main();
}

const samples = <String, List<String>>{
  '0개': [],
  '1개': ['첫째'],
  '2개': ['첫째', '둘째'],
  '3개': ['첫째', '둘째', '셋째'],
  '5개': ['첫째', '둘째', '셋째', '넷째', '다섯째'],
  '8개': ['첫째', '둘째', '셋째', '넷째', '다섯째', '여섯째', '일곱째', '여덟째'],
  '긴 의미': ['가·나, 다', '아주 긴 두 번째 의미가 여기까지 이어집니다', '셋째', '넷째'],
  '공백과 반복': ['같은 표현', '  ', '같은 표현', '끝'],
};

class GraphPreview extends StatefulWidget {
  const GraphPreview({super.key});
  @override
  State<GraphPreview> createState() => _GraphPreviewState();
}

class _GraphPreviewState extends State<GraphPreview> {
  bool dark = false;
  bool enlarged = false;
  String sample = '5개';
  @override
  Widget build(BuildContext context) => MaterialApp(
    debugShowCheckedModeBanner: false,
    theme: Readability.theme(
      ColorScheme.fromSeed(
        seedColor: const Color(0xff166062),
        brightness: dark ? Brightness.dark : Brightness.light,
      ),
      const ReadingSizes(),
    ),
    home: Scaffold(
      appBar: AppBar(title: const Text('R-7 미리보기')),
      body: Builder(builder: page),
    ),
  );

  Widget page(BuildContext context) {
    final t = Theme.of(context);
    final list = samples[sample]!;
    final values = GraphMeanings(list);
    final first = values.lines.firstOrNull ?? '';
    final center = GraphCenterWordDisplayItem(
      wordId: 'center',
      language: '시험',
      displayStrongNumber: 'H0000',
      representativeSpelling: '가상 표기',
      representativeTransliteration: '가상 음역',
      representativePronunciation: '',
      primaryMeaning: first,
      nodeMeanings: values,
    );
    final other = GraphWordLabelDisplayItem(
      wordId: 'other',
      language: '시험',
      displayStrongNumber: 'G0000',
      representativeSpelling: '가상 표기',
      representativeTransliteration: '가상 음역',
      primaryMeaning: first,
      nodeMeanings: values,
    );
    Widget circle(String title, double size, Widget labels, double scale) =>
        Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(title, style: t.textTheme.titleMedium),
            const SizedBox(height: 12),
            SizedBox.square(
              dimension: size * scale,
              child: FittedBox(
                child: Container(
                  width: size,
                  height: size,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: const Color(0xffe7f3f0),
                    border: Border.all(
                      color: const Color(0xff357674),
                      width: 2,
                    ),
                  ),
                  child: labels,
                ),
              ),
            ),
          ],
        );
    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 940),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('가상 자료 · DB 연결 없음', style: t.textTheme.titleMedium),
              const Text('표시할 예시를 고르세요. 두 원은 실제 노드와 같은 글자 배치 코드를 사용합니다.'),
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 6,
                children: [
                  for (final label in samples.keys)
                    ChoiceChip(
                      label: Text(label),
                      selected: sample == label,
                      onSelected: (_) => setState(() => sample = label),
                    ),
                ],
              ),
              Wrap(
                spacing: 10,
                children: [
                  FilterChip(
                    label: const Text('다크'),
                    selected: dark,
                    onSelected: (v) => setState(() => dark = v),
                  ),
                  FilterChip(
                    label: const Text('확대'),
                    selected: enlarged,
                    onSelected: (v) => setState(() => enlarged = v),
                  ),
                ],
              ),
              const Divider(height: 32),
              LayoutBuilder(
                builder: (context, box) => Wrap(
                  alignment: WrapAlignment.center,
                  spacing: 44,
                  runSpacing: 22,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    circle(
                      '중심',
                      GraphNodeSize.center,
                      graphCenterLabels(center, Colors.black87),
                      (enlarged ? 1.6 : 1.0)
                          .clamp(0, box.maxWidth / GraphNodeSize.center)
                          .toDouble(),
                    ),
                    circle(
                      '주변 · 상세 단계',
                      GraphNodeSize.first,
                      graphPeripheralLabels(
                        other,
                        level: PeripheralNodeLodLevel.lod3,
                        diameter: GraphNodeSize.first,
                        primaryLabelStyle: const TextStyle(
                          fontSize: 9,
                          height: 1.3,
                          fontWeight: FontWeight.w600,
                          color: Colors.black87,
                        ),
                        secondaryLabelStyle: const TextStyle(
                          fontSize: 8,
                          height: 1.16,
                          fontWeight: FontWeight.w500,
                          color: Colors.black87,
                        ),
                      ),
                      enlarged ? 1.8 : 1.35,
                    ),
                  ],
                ),
              ),
              const Divider(height: 32),
              Text('등록한 필드 전체', style: t.textTheme.titleMedium),
              if (list.isEmpty) const Text('등록된 의미 없음'),
              for (final (i, value) in list.indexed)
                Text('${i + 1}. ${value.trim().isEmpty ? "(공백)" : value}'),
              const SizedBox(height: 10),
              const Text(
                '‘의미 +N’은 표시하지 않은 필드 수입니다. 실제 그래프에서는 단어를 선택하고 상세에서 전체 의미를 확인하세요.',
              ),
            ],
          ),
        ),
      ),
    );
  }
}
