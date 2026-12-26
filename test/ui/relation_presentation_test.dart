import 'package:reshet_app/domain/word/approval_caption.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:reshet_app/domain/word/relation_approval.dart';
import 'package:reshet_app/ui/relation_approval_section.dart';
import 'package:reshet_app/ui/relation_presentation.dart';

void main() {
  const names = RelationPresentation(
    categories: {'translation': '번역 관계'},
    types: {'literal_translation': '직역'},
    statuses: {'asserted': '확정', 'hypothesized': '가설'},
  );
  const old = RelationValue(
    id: 1,
    a: 'a',
    b: 'b',
    direction: 'w2_to_w1',
    category: 'translation',
    type: 'literal_translation',
    status: 'asserted',
    note: '기존 노트',
  );
  const next = RelationValue(
    id: 1,
    a: 'a',
    b: 'b',
    direction: 'w1_to_w2',
    category: 'translation',
    type: 'literal_translation',
    status: 'hypothesized',
    note: '현재 노트',
  );
  const event = RelationDecision(
    'x',
    RelationAction.approve,
    old,
    '기존 연구 승인',
    null,
    null,
    null,
  );
  const state = RelationApproval(next, 'H5315', 'G5590', [event], event, true);
  const app = MaterialApp(
    home: Scaffold(
      body: RelationApprovalSection(
        names: names,
        state: state,
        onChanged: noop,
      ),
    ),
  );
  test('음역이 없으면 발음을 사용하고 표시 정보가 없어도 UUID를 제목에 쓰지 않는다', () {
    expect(
      const ApprovalCaption(
        spelling: 'angel',
        transliteration: ' ',
        pronunciation: '발음',
      ).title,
      'angel · 발음',
    );
    expect(const ApprovalCaption(spelling: 'angel').title, 'angel');
    expect(const ApprovalCaption().title, '표기 없음');
    const noNames = RelationApproval(next, null, null, [], null, false);
    expect(names.direction(noNames, next), '현재 어휘 없음 → 현재 어휘 없음');
  });
  test('변경된 글자와 공백을 분리하고 원문을 보존한다', () {
    final runs = relationChanges('가나 다라 마', '가 다 마');
    expect(runs.where((r) => r.changed).map((r) => r.text), ['나', '라']);
    expect(runs.map((r) => r.text).join(), '가나 다라 마');
    expect(relationChanges('a 👩‍🔬', 'a ').last.text, '👩‍🔬');
  });
  testWidgets('관계 이력에서 당시 방향과 한국어 코드표를 사용한다', (tester) async {
    await tester.pumpWidget(app);
    expect(find.text('H5315 → G5590 · 직역'), findsOneWidget);
    await tester.tap(find.text('승인 이력'));
    await tester.pumpAndSettle();
    await tester.tap(find.textContaining('시각 기록 없음').last);
    await tester.pumpAndSettle();
    for (final t in ['G5590 → H5315', '번역 관계', '직역', '확정', '기존 노트']) {
      expect(find.text(t), findsOneWidget);
    }
  });
  testWidgets('승인 해제 뒤에도 과거 승인과 현재값을 비교한다', (tester) async {
    const released = RelationApproval(
      next,
      'H5315',
      'G5590',
      [event],
      null,
      true,
    );
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: RelationApprovalSection(
            names: names,
            state: released,
            onChanged: noop,
          ),
        ),
      ),
    );
    expect(find.text('변경 내용 비교'), findsNothing);
    await tester.tap(find.text('승인 이력'));
    await tester.pumpAndSettle();
    await tester.tap(find.byType(ExpansionTile));
    await tester.pumpAndSettle();
    await tester.tap(find.text('현재와 비교'));
    await tester.pumpAndSettle();
    expect(find.text('변경 내용 비교'), findsOneWidget);
    for (final text in ['기존 노트', '현재 노트']) {
      expect(
        find.descendant(
          of: find.byType(RelationComparison),
          matching: find.text(text, findRichText: true),
        ),
        findsOneWidget,
      );
    }
  });
  for (final width in [390.0, 1100.0]) {
    testWidgets('비교 창 너비 $width 에서 위치와 변경 항목을 확인한다', (tester) async {
      await tester.binding.setSurfaceSize(Size(width, 800));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(app);
      await tester.tap(find.text('변경 내용 비교'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.text('분류'), findsNothing);
      expect(find.text('노트'), findsOneWidget);
      expect(find.text('확정', findRichText: true), findsOneWidget);
      expect(find.text('가설', findRichText: true), findsOneWidget);
      final a = tester.getTopLeft(find.text('승인 당시').first),
          b = tester.getTopLeft(find.text('현재').first);
      if (width < 560) {
        expect(b.dy, greaterThan(a.dy));
      } else {
        expect(b.dx, greaterThan(a.dx));
      }
    });
  }
}

void noop() {}
