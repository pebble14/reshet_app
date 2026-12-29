import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:reshet_app/data/models/translation.dart';
import 'package:reshet_app/data/models/translation_export.dart';
import 'package:reshet_app/data/models/translation_progress.dart';
import 'package:reshet_app/ui/readability.dart';
import 'package:reshet_app/ui/readability_controller.dart';
import 'package:reshet_app/ui/reader_book_names.dart';
import 'package:reshet_app/ui/translation_controller.dart';
import 'package:reshet_app/ui/translation_export_dialog.dart';
import 'package:reshet_app/ui/translation_presentation.dart';
import 'package:reshet_app/ui/translation_review.dart';
import 'translation_review_test.dart' show repo, span, sample;

const draft = TranslationStatus.draft, confirmed = TranslationStatus.confirmed;
TranslationState work(
  TranslationText text, {
  int head = 3,
  int? valid = 2,
  bool pending = false,
}) => (
  unit: 'trial',
  generation: 3,
  head: head,
  confirmed: valid,
  text: text,
  cursor: 0,
  anchor: 0,
  pending: pending,
  status: !pending && valid == head ? confirmed : draft,
);
TranslationRevision rev(int n, TranslationText text) => (
  seq: n,
  id: 'r$n',
  status: n == 2 ? confirmed : draft,
  text: text,
  restoredFrom: null,
  saved: '2026-12-29T01:23:00Z',
);

Future<BuildContext> mount(
  WidgetTester t, {
  bool narrow = false,
  Widget? child,
}) async {
  await t.binding.setSurfaceSize(
    narrow ? const Size(390, 700) : const Size(1366, 768),
  );
  addTearDown(() => t.binding.setSurfaceSize(null));
  final sizes = narrow
      ? const ReadingSizes(general: 150, translation: 32)
      : const ReadingSizes();
  final controller = ReadabilityController(sizes);
  addTearDown(controller.dispose);
  await t.pumpWidget(
    Readability(
      controller: controller,
      child: MaterialApp(
        theme: Readability.theme(
          narrow ? const ColorScheme.dark() : const ColorScheme.light(),
          sizes,
        ),
        home: Scaffold(body: child ?? const SizedBox.shrink()),
      ),
    ),
  );
  return t.element(find.byType(Scaffold));
}

Future<void> press(WidgetTester t, Finder finder) async {
  await t.ensureVisible(finder);
  await t.pumpAndSettle();
  expect(finder.hitTestable(), findsOneWidget);
  await t.tap(finder);
  await t.pumpAndSettle();
  expect(t.takeException(), isNull);
}

void main() {
  final brief = TranslationText(body: '작업 중', ranges: [span()]);
  final saved = sample('확정된 문장', [span()]);
  test('연속된 절 전체만 묶고 인용·부분·반복·판본·버전·순서를 보존한다', () {
    final groups = passageGroups([
      span(),
      span(verse: '2'),
      span(verse: '4'),
      span(verse: '5', version: 'v2'),
      span(verse: '6', version: 'v2', edition: 'X'),
      span(verse: '7', partial: true),
      span(verse: '8', occurrence: 2),
      span(verse: '9', citation: true),
      span(verse: '10'),
      span(verse: '3'),
    ]);
    expect(groups.map((g) => g.address), [
      '창세기 1:1–2',
      '창세기 1:4',
      '창세기 1:5',
      '창세기 1:6',
      '창세기 1:7 [1–1]',
      '창세기 1:8 (반복 2)',
      '인용 · 창세기 1:9',
      '창세기 1:10',
      '창세기 1:3',
    ]);
  });
  testWidgets('좁은 다크 화면에서 번역문 공백·행갈이와 크기를 유지하고 긴 버전을 접는다', (t) async {
    const body = '  첫 줄\n\n둘째 줄  ';
    final version = 'a' * 64;
    final text = sample(body, [
      span(version: version),
      span(verse: '2', version: version),
    ]);
    await mount(
      t,
      narrow: true,
      child: ListView(children: [TranslationSnapshot(text)]),
    );
    final entry = t.widget<SelectableText>(
      find.byKey(const PageStorageKey("translation-preview-body")),
    );
    expect(entry.data, body);
    expect(entry.style!.fontSize, 32);
    expect(find.text('번역 판단 이유'), findsOneWidget);
    expect(find.text('미해결 질문'), findsOneWidget);
    expect(find.text(version), findsNothing);
    await press(t, find.text('원문 및 버전 정보'));
    expect(
      t
          .widget<SelectableText>(
            find.byWidgetPredicate(
              (w) => w is SelectableText && w.data == version,
            ),
          )
          .data,
      version,
    );
    expect(find.text('창세기 1:2'), findsOneWidget);
  });
  testWidgets('이전 개정과 근거·출처·버전을 독립적으로 펼치고 복구를 취소한다', (t) async {
    final context = await mount(t);
    final old = sample('이전 본문', [span()]);
    final result = chooseRevision(context, work(brief), [
      rev(3, brief),
      rev(2, saved),
      rev(1, old),
    ]);
    await t.pumpAndSettle();
    expect(find.text('개정 3 · 초안'), findsNothing);
    expect(find.text('유효 확정본 · 개정 2'), findsOneWidget);
    await press(t, find.text('개정 1 · 초안'));
    expect(find.text('이전 본문'), findsOneWidget);
    expect(find.text('가상 질문'), findsOneWidget);
    expect(find.text('근거 1 · 이문 선택'), findsNothing);
    await press(t, find.text('번역 근거 1건'));
    expect(find.text('근거 1 · 이문 선택'), findsOneWidget);
    expect(find.text('채택 이유'), findsOneWidget);
    expect(find.text('자료 버전'), findsNothing);
    await press(t, find.text('출처 및 버전'));
    expect(find.text('자료 버전'), findsOneWidget);
    expect(find.text('원문 버전'), findsNothing);
    await press(t, find.text('원문 및 버전 정보').last);
    expect(find.text('원문 버전'), findsOneWidget);
    await press(t, find.text('개정 1 복구'));
    expect(find.text('기존 확정본 2 유지'), findsOneWidget);
    await press(t, find.text('취소'));
    await press(t, find.text('개정 1 · 초안'));
    await press(t, find.text('개정 1 · 초안'));
    expect(find.text('이전 본문'), findsOneWidget);
    await press(t, find.text('닫기'));
    expect(await result, isNull);
  });
  testWidgets('여러 근거 중 선택한 출처만 열린다', (t) async {
    final evidence = saved.evidence.first;
    final text = TranslationText(
      body: '근거 분리',
      ranges: [span()],
      evidence: [evidence, evidence, evidence],
    );
    await mount(
      t,
      narrow: true,
      child: SingleChildScrollView(child: TranslationSnapshot(text)),
    );
    await press(t, find.text('번역 근거 3건'));
    expect(find.text('출처 및 버전'), findsNWidgets(3));
    await press(t, find.text('출처 및 버전').at(1));
    expect(find.text('자료 버전'), findsOneWidget);
    await press(t, find.text('번역 근거 3건'));
    await press(t, find.text('번역 근거 3건'));
    expect(find.text('자료 버전'), findsOneWidget);
  });
  testWidgets('현재 확정본은 한 번만 표시하고 이후 자동 저장본은 구별한다', (t) async {
    final c = await mount(t);
    for (final pending in [false, true]) {
      final result = chooseRevision(
        c,
        work(pending ? brief : saved, head: 2, pending: pending),
        [rev(2, saved)],
      );
      await t.pumpAndSettle();
      expect(
        find.text('유효 확정본 · 개정 2'),
        pending ? findsOneWidget : findsNothing,
      );
      expect(
        find.text(pending ? '초안 · 개정 2 이후 자동 저장' : '현재 작업본이 유효 확정본입니다.'),
        findsOneWidget,
      );
      expect(find.text('이전 개정'), findsNothing);
      await press(t, find.text('닫기'));
      expect(await result, isNull);
    }
  });
  testWidgets('빈 초안에는 미입력 항목과 복구 버튼이 없다', (t) async {
    final c = await mount(t, narrow: true);
    final result = chooseRevision(
      c,
      work(
        TranslationText(body: '', ranges: [span()]),
        head: 0,
        valid: null,
        pending: true,
      ),
      [],
    );
    await t.pumpAndSettle();
    expect(find.text('빈 초안'), findsOneWidget);
    expect(find.text('번역 판단 이유'), findsNothing);
    expect(find.text('미해결 질문'), findsNothing);
    expect(find.textContaining('번역 근거'), findsNothing);
    expect(find.byIcon(Icons.restore), findsNothing);
    await press(t, find.text('닫기'));
    expect(await result, isNull);
  });
  testWidgets('같은 주소의 문단을 구별하고 전체 미리보기에서 선택한 문단만 연다', (t) async {
    var opened = 0;
    final body = '여러 줄의 번역문\n' * 10;
    await mount(
      t,
      narrow: true,
      child: ListView(
        children: [
          TranslationListEntry(work(brief), number: 1, open: () => opened = 1),
          TranslationListEntry(
            work(sample(body, [span(), span(verse: '4')])),
            number: 2,
            open: () => opened = 2,
          ),
        ],
      ),
    );
    await press(t, find.byTooltip('전체 범위와 번역문 보기').last);
    expect(opened, 0);
    expect(find.text('창세기 1:4'), findsOneWidget);
    expect(
      find.byWidgetPredicate((w) => w is SelectableText && w.data == body),
      findsOneWidget,
    );
    await press(t, find.text('이 문단 열기'));
    expect(opened, 2);
  });
  testWidgets('현재 문단 수와 유효 확정본 및 전체·일부 절 수를 분리한다', (t) async {
    final c = await mount(t, narrow: true);
    final result = chooseBook(c, [
      TranslationProgress('Gen')
        ..add(draft, [span()], [span(), span(verse: '2', partial: true)]),
    ]);
    await t.pumpAndSettle();
    for (final label in ['초안 1', '확정 0', '유효 확정본 1개', '절 전체 1개', '일부만 1개']) {
      expect(find.text(label), findsOneWidget);
    }
    await press(t, find.text('창세기 · Gen'));
    expect(await result, 'Gen');
  });
  testWidgets('좁은 화면에서 저장 대상과 실제 Markdown, 개인 메모 경고가 일치한다', (t) async {
    final controller = TranslationController(repo);
    addTearDown(controller.dispose);
    final units = <ExportUnit>[
      (
        current: (text: brief, status: draft, seq: 3, pending: false),
        confirmed: (text: saved, status: confirmed, seq: 2, pending: false),
      ),
    ];
    await mount(
      t,
      narrow: true,
      child: TranslationExportDialog(
        controller: controller,
        units: units,
        scope: '현재 문단',
      ),
    );
    void check(bool valid, ExportStyle style, bool notes) {
      final preview = renderTranslation(
        units,
        confirmed: valid,
        style: style,
        notes: notes,
        name: readerBookName,
      );
      expect(
        t.widget<SelectableText>(find.byType(SelectableText)).data,
        preview.content,
      );
      expect(find.text(valid ? '확정본 미리보기' : '최신 작업본 미리보기'), findsOneWidget);
    }

    check(true, ExportStyle.plain, false);
    await press(t, find.text('근거 포함'));
    await press(t, find.text('개인 메모 포함'));
    expect(find.text('개인 메모가 포함됩니다.'), findsOneWidget);
    check(true, ExportStyle.evidence, true);
    await press(t, find.text('최신 작업본'));
    check(false, ExportStyle.evidence, true);
  });
}
