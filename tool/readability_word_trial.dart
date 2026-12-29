// Windows 시험 전용 진입점. 가상 예시에서는 DB 초기화와 저장을 호출하지 않는다.
import 'package:flutter/material.dart';
import 'package:reshet_app/main.dart' as app;
import 'package:reshet_app/domain/home/home_search_result_display_item.dart';
import 'package:reshet_app/domain/word/approval_caption.dart';
import 'package:reshet_app/domain/word/approval_summary.dart';
import 'package:reshet_app/domain/word/duplicate_candidate_display_item.dart';
import 'package:reshet_app/domain/word/meaning_approval.dart';
import 'package:reshet_app/domain/word/relation_approval.dart';
import 'package:reshet_app/domain/word/word_detail_like_display_item.dart';
import 'package:reshet_app/ui/meaning_approval_section.dart';
import 'package:reshet_app/ui/readability.dart';
import 'package:reshet_app/ui/relation_approval_section.dart';
import 'package:reshet_app/ui/relation_presentation.dart';
import 'package:reshet_app/ui/word_info_panel.dart';
import 'package:reshet_app/ui/word_reading.dart';

Future<void> main(List<String> args) async {
  if (args.contains('--r5-preview')) {
    runApp(const WordPreview());
    return;
  }
  await app.main();
}

const demoId = '00000000-0000-4000-8000-000000000001';
const demoOther = '00000000-0000-4000-8000-000000000002';
const demoSearch = HomeSearchResultDisplayItem(
  wordId: demoId,
  displayStrongNumber: 'H0000',
  representativeSpelling: '가상 표기 A',
  representativeTransliteration: '가상 음역',
  representativePronunciation: '가상 발음',
  approvalStatus: MeaningStatus.review,
  subtitleMeaning:
      '이 문장은 검색에서 일부만 보이는 긴 내용을 확인하기 위한 가상 자료입니다. 두 줄을 넘는 내용도 목록 안에서 읽을 수 있는지 살펴보세요. 내용을 펼치고 접어도 이전 검색어와 선택한 단어가 유지됩니다. 여기까지가 마지막 문장입니다.',
);
const demoApproval = ApprovalWord(
  demoId,
  null,
  MeaningStatus.held,
  '가상 의미 하나',
  caption: ApprovalCaption(
    spelling: '가상 표기 B',
    language: '시험 언어',
    pronunciation: '가상 발음 B',
  ),
);
const demoDetail = WordDetailLikeDisplayItem(
  representativeSpelling: '가상 표기 B',
  language: '시험 언어',
  spellings: ['가상 표기 B', '추가 표기'],
  transliterations: ['가상 음역'],
  pronunciations: ['가상 발음'],
  meanings: ['첫 번째 의미', '두 번째 의미', '세 번째 의미', '네 번째 의미'],
  note: '가상 자료입니다. 좁은 창에서는 항목명 아래에 값이 표시됩니다.',
);
const demoDuplicates = DuplicateWordDialog(
  byStrong: false,
  continueLabel: '계속 저장',
  candidates: [
    DuplicateCandidateDisplayItem(
      wordId: demoId,
      language: '시험 언어',
      strongNumber: '',
      representativeSpelling: '가상 표기 B',
      primaryMeaning: '가상 의미 하나',
    ),
    DuplicateCandidateDisplayItem(
      wordId: demoOther,
      language: '시험 언어',
      strongNumber: '',
      representativeSpelling: '가상 표기 B',
      primaryMeaning: '가상 의미 둘',
    ),
  ],
);
const demoComparison = MeaningComparison(
  approved: [
    (seq: 1, text: '가상 항목 하나'),
    (seq: 2, text: '이전 문장'),
    (seq: 3, text: '앞에 있던 항목'),
    (seq: 4, text: '뒤에 있던 항목'),
    (seq: 5, text: '제외한 항목'),
  ],
  current: [
    (seq: 1, text: '가상 항목 하나'),
    (seq: 2, text: '현재 문장'),
    (seq: 3, text: '뒤에 있던 항목'),
    (seq: 4, text: '앞에 있던 항목'),
    (seq: 6, text: '새로 넣은 항목'),
  ],
);
const _value = RelationValue(
  id: 1,
  a: demoId,
  b: demoOther,
  direction: 'w1_to_w2',
  note: '현재 기록',
);
const _old = RelationValue(
  id: 1,
  a: demoId,
  b: demoOther,
  direction: 'w1_to_w2',
  note: '이전 기록',
);
const _hold = RelationDecision(
  '2',
  RelationAction.hold,
  _value,
  '가상 자료',
  '2026-12-29 13:10',
  '시험 사유',
  '자료 확인 후 다시 검토',
);
const demoHistory = RelationApproval(
  _value,
  null,
  null,
  [
    RelationDecision(
      '1',
      RelationAction.approve,
      _old,
      '가상 자료',
      '2026-12-29 12:00',
      '이전 판단 기록',
      null,
    ),
    _hold,
  ],
  _hold,
  true,
  captionA: ApprovalCaption(spelling: '표기 A'),
  captionB: ApprovalCaption(spelling: '표기 B'),
);
const demoNames = RelationPresentation(categories: {}, types: {}, statuses: {});

class WordPreview extends StatefulWidget {
  const WordPreview({super.key});
  @override
  State<WordPreview> createState() => _WordPreviewState();
}

class _WordPreviewState extends State<WordPreview> {
  bool dark = false, large = false;
  String result = '예시에서는 입력이나 저장이 필요 없습니다.';
  @override
  Widget build(BuildContext context) => MaterialApp(
    debugShowCheckedModeBanner: false,
    theme: Readability.theme(
      ColorScheme.fromSeed(
        seedColor: Colors.teal,
        brightness: dark ? Brightness.dark : Brightness.light,
      ),
      ReadingSizes(general: large ? 150 : 100),
    ),
    home: Builder(
      builder: (ctx) => Scaffold(
        appBar: AppBar(title: const Text('R-5 미리보기')),
        body: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 820),
            child: ListView(
              padding: const EdgeInsets.all(16),
              children: [
                Text(
                  '가상 자료 · DB 연결 없음',
                  style: Theme.of(ctx).textTheme.titleMedium,
                ),
                Wrap(
                  spacing: 12,
                  children: [
                    FilterChip(
                      label: const Text('다크'),
                      selected: dark,
                      onSelected: (v) => setState(() => dark = v),
                    ),
                    FilterChip(
                      label: const Text('150%'),
                      selected: large,
                      onSelected: (v) => setState(() => large = v),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Text(result),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 10,
                  runSpacing: 8,
                  children: [
                    OutlinedButton(
                      onPressed: () => showDialog<void>(
                        context: ctx,
                        builder: (_) => AlertDialog(
                          insetPadding: const EdgeInsets.all(12),
                          title: const Text('단어 상세'),
                          content: const SizedBox(
                            width: 600,
                            height: 540,
                            child: WordInfoPanel(displayItem: demoDetail),
                          ),
                          actions: [
                            TextButton(
                              onPressed: () => Navigator.pop(ctx),
                              child: const Text('닫기'),
                            ),
                          ],
                        ),
                      ),
                      child: const Text('단어 상세'),
                    ),
                    OutlinedButton(
                      onPressed: () async {
                        final ok = await showDialog<bool>(
                          context: ctx,
                          builder: (_) => demoDuplicates,
                        );
                        if (mounted) {
                          setState(
                            () => result = ok == true
                                ? '계속 저장 선택 · 실제 저장 없음'
                                : '취소 · 저장 없음',
                          );
                        }
                      },
                      child: const Text('중복 경고'),
                    ),
                    OutlinedButton(
                      onPressed: () => showDialog<void>(
                        context: ctx,
                        builder: (_) => demoComparison,
                      ),
                      child: const Text('의미 비교'),
                    ),
                    OutlinedButton(
                      onPressed: () =>
                          showRelationHistory(ctx, demoHistory, demoNames),
                      child: const Text('관계 이력'),
                    ),
                  ],
                ),
                const Divider(height: 32),
                Text('검색 결과', style: Theme.of(ctx).textTheme.titleMedium),
                WordResultSummary.search(demoSearch),
                const Divider(height: 24),
                Text(
                  '승인 현황 · 번호 없는 단어',
                  style: Theme.of(ctx).textTheme.titleMedium,
                ),
                WordResultSummary.approval(demoApproval),
                const Divider(height: 24),
                const ExplorerWordContext(
                  center: '가상 표기 A · H0000',
                  selected: '가상 표기 B',
                  centerId: demoId,
                  selectedId: demoOther,
                ),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}
