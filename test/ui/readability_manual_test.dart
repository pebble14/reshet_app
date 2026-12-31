import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:reshet_app/ui/manual_blocks.dart';
import 'package:reshet_app/ui/readability.dart';
import 'package:reshet_app/ui/readability_controller.dart';
import 'package:reshet_app/ui/user_manual.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _base = 'docs/manual/ko/';
final _index = File('${_base}index.txt').readAsLinesSync();

// 각 위젯 시험의 가상 시간 영역 안에서 같은 원문을 새로 읽는다.
// 실제 앱 번들은 user_manual_test.dart에서 파일과 직접 대조한다.
class _Files extends CachingAssetBundle {
  @override
  Future<ByteData> load(String key) async =>
      ByteData.sublistView(File(key).readAsBytesSync());
}

Future<ReadabilityController> showManual(
  WidgetTester t, {
  int? chapter,
  Size size = const Size(1200, 800),
  int general = 100,
  double scale = 1,
  bool dark = false,
}) async {
  SharedPreferences.setMockInitialValues({});
  await t.binding.setSurfaceSize(size);
  addTearDown(() => t.binding.setSurfaceSize(null));
  final c = ReadabilityController(ReadingSizes(general: general));
  addTearDown(c.dispose);
  await t.pumpWidget(
    Readability(
      controller: c,
      child: ListenableBuilder(
        listenable: c,
        builder: (_, child) => MaterialApp(
          theme: Readability.theme(
            dark ? const ColorScheme.dark() : const ColorScheme.light(),
            c.sizes,
          ),
          themeAnimationDuration: Duration.zero,
          home: Builder(
            builder: (context) => MediaQuery(
              data: MediaQuery.of(
                context,
              ).copyWith(textScaler: TextScaler.linear(scale)),
              child: Scaffold(body: child),
            ),
          ),
        ),
        child: UserManual(bundle: _Files(), chapter: chapter),
      ),
    ),
  );
  await t.pump();
  await t.pumpAndSettle();
  expect(t.takeException(), isNull);
  return c;
}

Finder blockWith(String text) => find.byWidgetPredicate(
  (w) => w is ManualSection && w.block.text.contains(text),
);
Future<void> press(WidgetTester t, Finder f) async {
  await t.ensureVisible(f);
  await t.pumpAndSettle();
  expect(f.hitTestable(), findsOneWidget);
  await t.tap(f);
  await t.pumpAndSettle();
  expect(t.takeException(), isNull);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('11개 장의 문장·제목·서식·경로를 순서대로 보존한다', () {
    expect(_index, hasLength(11));
    var headings = 0;
    final kinds = <ManualKind>{};
    for (final row in _index) {
      final source = File(
        '$_base${row.split("  ").first}',
      ).readAsLinesSync().skip(1).join('\n');
      final blocks = ManualBlock.parse(source);
      final original = source
          .replaceAll(RegExp(r'^(?:## |> |- )', multiLine: true), '')
          .replaceAll('**', '')
          .replaceAll('`', '')
          .replaceAll(RegExp(r'\s+'), '');
      final visible = blocks
          .map((b) => b.searchable)
          .join()
          .replaceAll(RegExp(r'\s+'), '');
      expect(visible, original, reason: row);
      for (final b in blocks) {
        kinds.add(b.kind);
        if (b.kind == ManualKind.heading) headings++;
      }
    }
    expect(headings, 28);
    expect(kinds, containsAll(ManualKind.values));
  });
  test('단독 소제목과 알 수 없는 서식은 사라지지 않는다', () {
    final parts = ManualBlock.parse('## 제목\r\n\r\n기호 | 하나\r\n\r\n> 다른 형식');
    expect(parts.map((b) => b.text), ['제목', '기호 | 하나', '> 다른 형식']);
  });
  for (final n in List.generate(11, (i) => i + 1)) {
    testWidgets('$n장 원문과 선택 가능한 본문 대조 및 닫기 버튼', (t) async {
      await showManual(t, chapter: n, dark: n.isEven);
      final file = _index[n - 1].split('  ').first;
      final parts = ManualBlock.parse(
        File('$_base$file').readAsLinesSync().skip(1).join('\n'),
      );
      final visible = t
          .widgetList<SelectableText>(find.byType(SelectableText))
          .map((w) => w.data ?? w.textSpan!.toPlainText())
          .join();
      String compact(String s) => s.replaceAll(RegExp(r'[\s|]'), '');
      expect(compact(visible), compact(parts.map((b) => b.text).join()));
      expect(find.byTooltip('설명서 닫기').hitTestable(), findsOneWidget);
      if (n == 10) expect(find.byType(Table), findsOneWidget);
    });
  }
  testWidgets('파일 경로와 메뉴 이름은 서식 기호 없이 선택해 복사한다', (t) async {
    await showManual(t, chapter: 1);
    final f = blockWith('Portable');
    final editable = find.descendant(
      of: f,
      matching: find.byType(EditableText),
    );
    final editor = t.state<EditableTextState>(editable);
    final value = editor.widget.controller.text;
    const path = r'Portable\user_data\reshet_work.db';
    expect(value, contains('홈 오른쪽 위 ⋮ → 데이터베이스 정보'));
    expect(value, contains(path));
    expect(value, isNot(contains('**')));
    String? clipboard;
    final messenger = t.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.setData') {
        clipboard = call.arguments['text'] as String;
      }
      return null;
    });
    addTearDown(
      () => messenger.setMockMethodCallHandler(SystemChannels.platform, null),
    );
    final index = value.indexOf(path);
    editor.widget.controller.selection = TextSelection(
      baseOffset: index,
      extentOffset: index + path.length,
    );
    editor.copySelection(SelectionChangedCause.keyboard);
    await t.pump();
    expect(clipboard, path);
  });
  for (final narrow in [false, true]) {
    testWidgets('검색과 관계 안내를 2장에서 3장으로 찾아간다 · 좁은 창 $narrow', (t) async {
      await showManual(
        t,
        size: narrow ? const Size(390, 740) : const Size(1200, 800),
        general: narrow ? 150 : 100,
        dark: narrow,
      );
      Future<void> open(String query, String chapter) async {
        await t.enterText(find.byType(TextField), query);
        await t.pumpAndSettle();
        await press(t, find.text(chapter));
        final hit = find.byKey(const ValueKey('manual-hit'));
        expect(
          find.descendant(of: hit, matching: find.text(query)),
          findsOneWidget,
        );
        expect(hit.hitTestable(), findsOneWidget);
      }

      await open('원하는 항목 열기', '2. 화면과 검색');
      expect(blockWith('넓은 창에서는 검색 결과 행'), findsOneWidget);
      expect(blockWith('‘상세’로 단어 정보를, ‘그래프’로'), findsOneWidget);
      await press(t, find.byTooltip('목차로 돌아가기'));
      await open('관계 정보 열기', '3. 단어 상세와 관계 그래프');
      expect(blockWith('‘관계 보기’를 누르세요'), findsOneWidget);
      expect(blockWith('관계 이름'), findsOneWidget);
      expect(blockWith('선을 선택하면'), findsNothing);
      expect(t.takeException(), isNull);
    });
  }
  testWidgets('검색 결과 문단으로 이동하고 확대와 2단·1단 전환 후 위치를 지킨다', (t) async {
    final c = await showManual(t, size: const Size(1000, 600));
    await t.enterText(find.byType(TextField), '월요일과 수요일');
    await t.pumpAndSettle();
    await press(t, find.text('10. 백업하거나 되돌리기'));
    final hit = find.byKey(const ValueKey('manual-hit'));
    expect(
      find.descendant(of: hit, matching: find.text('월요일과 수요일 예시')),
      findsOneWidget,
    );
    final scroller = find
        .ancestor(of: hit, matching: find.byType(SingleChildScrollView))
        .first;
    void check() {
      expect(t.takeException(), isNull);
      expect(t.getRect(scroller).overlaps(t.getRect(hit)), isTrue);
    }

    check();
    await t.binding.setSurfaceSize(const Size(480, 620));
    await t.pumpAndSettle();
    check();
    await c.apply(const ReadingSizes(general: 150));
    await t.pumpAndSettle();
    check();
    await press(t, find.byTooltip('목차로 돌아가기'));
    expect(
      t.widget<TextField>(find.byType(TextField)).controller!.text,
      '월요일과 수요일',
    );
  });
  testWidgets('좁은 창에서 목차의 스크롤을 복원한다', (t) async {
    await showManual(t, size: const Size(390, 640));
    final contents = find.byKey(const PageStorageKey('manual-contents'));
    await t.drag(contents, const Offset(0, -1400));
    await t.pumpAndSettle();
    final entry = find.text('11. 문제가 생겼을 때');
    final top = t.getTopLeft(entry).dy;
    await t.tap(entry);
    await t.pumpAndSettle();
    await press(t, find.byTooltip('목차로 돌아가기'));
    expect(t.getTopLeft(entry).dy, closeTo(top, 1));
    expect(entry.hitTestable(), findsOneWidget);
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
      testWidgets('$size ${dark ? "다크" : "라이트"} 경고·표·목차와 글자 크기 5단계', (t) async {
        final c = await showManual(
          t,
          chapter: 10,
          size: size,
          dark: dark,
          general: 90,
          scale: size.width <= 390 ? 1.65 : 1,
        );
        for (final general in ReadingSizes.levels) {
          if (general != 90) {
            expect(await c.apply(ReadingSizes(general: general)), isTrue);
            await t.pumpAndSettle();
          }
          expect(t.takeException(), isNull);
          expect(find.byTooltip('설명서 닫기').hitTestable(), findsOneWidget);
          expect(find.byTooltip('목차로 돌아가기').hitTestable(), findsOneWidget);
          expect(find.text('경고'), findsOneWidget);
          expect(find.text('예시'), findsOneWidget);
          expect(find.text('교체 직전 보존본 B'), findsOneWidget);
          if (size.width <= 390) {
            expect(find.byType(Table), findsNothing);
            expect(find.text('파일 종류'), findsNWidgets(3));
          }
          if (size.width == 800 && general == 100) {
            expect(find.byType(TextField), findsOneWidget);
          }
          final section = blockWith('암호화되지');
          final text = t.widget<SelectableText>(
            find.descendant(of: section, matching: find.byType(SelectableText)),
          );
          expect(text.style!.fontSize, closeTo(17 * general / 100, .01));
        }
        await press(t, find.byTooltip('목차로 돌아가기'));
        expect(find.text('설명서 검색'), findsOneWidget);
        await t.scrollUntilVisible(
          find.text('문제가 생겼을 때'),
          120,
          scrollable: find
              .descendant(
                of: find.byType(ListView),
                matching: find.byType(Scrollable),
              )
              .first,
        );
        await t.pumpAndSettle();
        await press(t, find.text('문제가 생겼을 때'));
        expect(find.text('경고'), findsOneWidget);
        expect(find.byTooltip('설명서 닫기').hitTestable(), findsOneWidget);
      });
    }
  }
}
