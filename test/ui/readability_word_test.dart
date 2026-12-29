import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:reshet_app/ui/word_reading.dart';
import 'package:reshet_app/ui/word_info_panel.dart';
import 'package:reshet_app/ui/readability.dart';
import 'package:reshet_app/ui/relation_approval_section.dart';
import '../../tool/readability_word_trial.dart';

Future<void> press(WidgetTester t, Finder f) async {
  await t.ensureVisible(f);
  await t.pumpAndSettle();
  expect(f.hitTestable(), findsOneWidget);
  await t.tap(f);
  await t.pumpAndSettle();
  expect(t.takeException(), isNull);
}

Future<void> frame(WidgetTester t, Size size) async {
  await t.binding.setSurfaceSize(size);
  addTearDown(() => t.binding.setSurfaceSize(null));
}

Widget screen(Widget body, {int general = 100, bool dark = false}) =>
    MaterialApp(
      theme: Readability.theme(
        dark ? const ColorScheme.dark() : const ColorScheme.light(),
        ReadingSizes(general: general),
      ),
      themeAnimationDuration: Duration.zero,
      home: Scaffold(body: body),
    );
void main() {
  testWidgets('긴 검색 결과를 펼치고 접어도 선택 또는 상세 진입을 실행하지 않는다', (t) async {
    var opened = 0;
    await frame(t, const Size(390, 700));
    await t.pumpWidget(
      screen(
        ListView(
          children: [
            ListTile(
              title: WordResultSummary.search(demoSearch),
              onTap: () => opened++,
              trailing: const Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.article_outlined),
                  Icon(Icons.hub_outlined),
                ],
              ),
            ),
          ],
        ),
      ),
    );
    final summary = find.byType(WordResultSummary);
    final start = t.getSize(summary).height;
    expect(find.text('재검토 필요'), findsOneWidget);
    expect(find.text('H0000'), findsOneWidget);
    expect(find.text('음역  가상 음역', findRichText: true), findsOneWidget);
    expect(find.text('발음  가상 발음', findRichText: true), findsOneWidget);
    await press(t, find.byTooltip('전체 내용 보기'));
    expect(t.getSize(summary).height, greaterThan(start));
    expect(
      find.textContaining('마지막 문장입니다.', findRichText: true),
      findsOneWidget,
    );
    await press(t, find.byTooltip('내용 접기'));
    expect(opened, 0);
    await press(t, find.text('가상 표기 A'));
    expect(opened, 1);
  });
  testWidgets('번호 없는 항목의 기술 정보는 펼칠 때만 보인다', (t) async {
    await t.pumpWidget(
      screen(
        ListView(
          children: [ListTile(title: WordResultSummary.approval(demoApproval))],
        ),
      ),
    );
    expect(find.text('가상 표기 B'), findsOneWidget);
    expect(find.text('언어  시험 언어', findRichText: true), findsOneWidget);
    expect(find.text(demoId), findsNothing);
    await press(t, find.byTooltip('전체 내용 보기'));
    expect(find.text(demoId), findsNothing);
    await press(t, find.text('기술 정보'));
    expect(find.text(demoId), findsOneWidget);
  });
  testWidgets('탐색 중심과 선택의 역할, 동일·미선택·정보 없음과 ID 보존', (t) async {
    for (final (id, label) in <(String?, String)>[
      (null, '선택 없음'),
      (demoId, '중심 단어와 동일'),
      (demoOther, '표시 정보 없음'),
    ]) {
      await t.pumpWidget(
        screen(
          ExplorerWordContext(
            center: '대표 A',
            selected: id == demoId ? '대표 A' : label,
            centerId: demoId,
            selectedId: id,
          ),
        ),
      );
      expect(find.text('중심 단어'), findsOneWidget);
      expect(find.text('선택 단어'), findsOneWidget);
      expect(find.text(label), findsOneWidget);
      expect(find.text(demoOther), findsNothing);
    }
    await press(t, find.text('기술 정보'));
    expect(find.text(demoOther), findsOneWidget);
  });
  testWidgets('가상 후보 두 개를 구분하고 개별 ID를 확인한 뒤 취소한다', (t) async {
    await t.pumpWidget(const WordPreview());
    await press(t, find.text('중복 경고'));
    expect(find.text('후보 1'), findsOneWidget);
    expect(find.text('후보 2'), findsOneWidget);
    expect(find.text('Strong 번호 없음'), findsNWidgets(2));
    expect(find.text(demoId), findsNothing);
    await press(t, find.text('기술 정보').last);
    expect(find.text(demoOther), findsOneWidget);
    expect(find.text(demoId), findsNothing);
    await press(t, find.text('취소'));
    await t.drag(find.byType(ListView).first, const Offset(0, 500));
    await t.pumpAndSettle();
    expect(find.text('취소 · 저장 없음'), findsOneWidget);
  });
  testWidgets('판단 보류 이력을 펼쳐 출처·사유·재개 조건과 이전 승인 비교를 확인한다', (t) async {
    await frame(t, const Size(480, 800));
    await t.pumpWidget(const WordPreview());
    await press(t, find.text('관계 이력'));
    await press(t, find.text('2026-12-29 13:10'));
    for (final name in ['기록 출처', '판단 사유', '시험 사유', '재개 조건', '자료 확인 후 다시 검토']) {
      expect(find.text(name), findsOneWidget);
    }
    await press(t, find.text('2026-12-29 13:10'));
    await press(t, find.text('2026-12-29 12:00'));
    await press(t, find.text('현재와 비교'));
    expect(find.text('승인 당시'), findsWidgets);
    expect(find.text('현재'), findsWidgets);
  });
  testWidgets('Windows 가상 자료에서 상세·비교·취소를 거쳐도 저장하지 않는다', (t) async {
    await frame(t, const Size(1000, 760));
    await t.pumpWidget(const WordPreview());
    await press(t, find.text('다크'));
    await press(t, find.text('150%'));
    await press(t, find.text('단어 상세'));
    expect(find.text('네 번째 의미'), findsOneWidget);
    await press(t, find.text('닫기'));
    await press(t, find.text('의미 비교'));
    expect(find.text('의미 5 · 삭제'), findsOneWidget);
    await press(t, find.text('닫기'));
    await press(t, find.text('중복 경고'));
    await press(t, find.text('계속 저장'));
    await t.drag(find.byType(ListView).first, const Offset(0, 500));
    await t.pumpAndSettle();
    expect(find.text('계속 저장 선택 · 실제 저장 없음'), findsOneWidget);
  });
  for (final size in const [
    Size(1920, 1080),
    Size(1600, 900),
    Size(1366, 768),
    Size(1280, 720),
    Size(1024, 600),
    Size(800, 480),
    Size(390, 844),
    Size(340, 560),
  ]) {
    for (final dark in [false, true]) {
      testWidgets('$size ${dark ? "다크" : "라이트"} 5단계 검색·상세·의미 비교', (t) async {
        await frame(t, size);
        for (final n in ReadingSizes.levels) {
          Future<void> view(Widget child) async {
            await t.pumpWidget(screen(child, general: n, dark: dark));
            await t.pumpAndSettle();
            expect(t.takeException(), isNull);
          }

          await view(
            ListView(
              children: [
                ListTile(
                  title: WordResultSummary.search(demoSearch),
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      IconButton(
                        onPressed: () {},
                        icon: const Icon(Icons.article_outlined),
                      ),
                      IconButton(
                        onPressed: () {},
                        icon: const Icon(Icons.hub_outlined),
                      ),
                    ],
                  ),
                ),
                ListTile(title: WordResultSummary.approval(demoApproval)),
              ],
            ),
          );
          expect(
            find.byTooltip('전체 내용 보기').first.hitTestable(),
            findsOneWidget,
          );
          await view(
            const WordInfoPanel(
              displayItem: demoDetail,
              showItemCopyActions: true,
            ),
          );
          for (final text in demoDetail.meanings) {
            expect(find.text(text), findsOneWidget);
          }
          final c = t.element(find.byType(Scaffold));
          showDialog<void>(context: c, builder: (_) => demoComparison);
          await t.pumpAndSettle();
          expect(t.takeException(), isNull);
          final vertical = size.width < 600 || n == 150;
          expect(find.byType(Table), vertical ? findsNothing : findsOneWidget);
          for (final (i, status) in [
            '동일',
            '변경',
            '순서 변경',
            '순서 변경',
            '삭제',
            '추가',
          ].indexed) {
            expect(
              find.text(vertical ? '의미 ${i + 1} · $status' : status),
              findsWidgets,
            );
          }
          expect(find.text('이전 문장'), findsOneWidget);
          expect(find.text('현재 문장'), findsOneWidget);
          await press(t, find.text('닫기'));
        }
      });
    }
  }
  testWidgets('좁은 창에서도 승인 이력과 중복 경고의 닫기·취소를 사용할 수 있다', (t) async {
    await frame(t, const Size(340, 560));
    await t.pumpWidget(screen(const SizedBox.shrink(), general: 150));
    final c = t.element(find.byType(Scaffold));
    showRelationHistory(c, demoHistory, demoNames);
    await t.pumpAndSettle();
    await press(t, find.text('닫기'));
    showDialog<bool>(context: c, builder: (_) => demoDuplicates);
    await t.pumpAndSettle();
    await press(t, find.text('취소'));
  });
}
