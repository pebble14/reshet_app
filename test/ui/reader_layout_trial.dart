// P-4 후속 · 실제 메뉴와 입력 경로를 통해 배치를 바꾼다.
import 'dart:io';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:reshet_app/data/repositories/scripture_repository.dart';
import 'package:reshet_app/ui/reader_controller.dart';
import 'package:reshet_app/ui/reader_layout.dart';
import 'package:reshet_app/ui/scripture_screen.dart';
import 'package:reshet_app/ui/translation_workspace.dart';
import 'reader_address_trial.dart' show repo;

class _Books extends ScriptureRepository {
  _Books() : super(Directory('build'));
  final data = <String, ReadingBook>{};
  Future<void> prepare() async {
    await repo.open();
    for (final (edition, code) in [
      ('SBL', 'Matt'),
      ('RP', 'MAT'),
      ('WEB', 'MAT'),
    ]) {
      final b = await repo.load(edition, code);
      data[edition] = ReadingBook(
        edition,
        code,
        b.version,
        b.source,
        b.rows.take(12).toList(),
        b.parsing,
        b.schema,
      );
    }
  }

  @override
  Future<void> open() async {}
  @override
  List<String> books(String e) => [data[e]!.code];
  @override
  Future<ReadingBook> load(String e, [String? b]) async {
    final item = data[e];
    if (item == null) throw const ReaderError('시험에서 제외한 판본');
    return item;
  }
}

final books = _Books();
final list = find.byTooltip('열린 판본 목록');
final add = find.byTooltip('비교 판본 추가');
final layout = find.byTooltip('화면 배치');
Finder option(int i) => find.byKey(ValueKey('reader-option-$i'));
Finder pane(int i) => find.byKey(ValueKey('reader-pane-$i'));
Finder choice(int n) => find.byKey(ValueKey('reader-columns-$n'));
Future<void> click(WidgetTester t, Finder f) async {
  expect(f, findsOneWidget);
  await t.ensureVisible(f);
  await t.pumpAndSettle();
  expect(f.hitTestable(), findsOneWidget);
  final at = t.getCenter(f);
  final m = await t.createGesture(kind: PointerDeviceKind.mouse);
  await m.addPointer(location: at);
  await m.down(at);
  await m.up();
  await m.removePointer();
  await t.pumpAndSettle();
}

Future<void> resize(WidgetTester t, double w, [double h = 768]) async {
  t.view.physicalSize = Size(w, h);
  await t.pumpAndSettle();
  expect(t.takeException(), isNull);
}

Future<ReaderController> start(WidgetTester t) async {
  t.view.devicePixelRatio = 1;
  t.view.physicalSize = const Size(1366, 768);
  addTearDown(t.view.reset);
  await t.pumpWidget(MaterialApp(home: ScriptureScreen(repository: books)));
  await t.pumpAndSettle();
  final c = t
      .widget<TranslationWorkspace>(find.byType(TranslationWorkspace))
      .reader;
  await c.open(0, 'SBL', 'Matt');
  await c.select(0, 4);
  await t.pumpAndSettle();
  return c;
}

Future<void> append(WidgetTester t, String edition) async {
  expect(add.hitTestable(), findsOneWidget);
  await click(t, add);
  await click(t, find.text(readingNames[edition]!).last);
}

Future<void> show(WidgetTester t, int i) async {
  expect(list.hitTestable(), findsOneWidget);
  await click(t, list);
  await click(t, option(i));
  expect(pane(i), findsOneWidget);
}

Future<void> split(WidgetTester t, int n) async {
  await click(t, layout);
  await click(t, choice(n));
}

Future<void> keyboard(WidgetTester t, Finder target) async {
  final element = t.element(target);
  for (int i = 0; i < 45; i++) {
    final focus = FocusManager.instance.primaryFocus?.context;
    bool found = focus == element;
    focus?.visitAncestorElements((e) {
      if (e == element) found = true;
      return !found;
    });
    element.visitAncestorElements((e) {
      if (e.widget is Row || e.widget is Column || e.widget is Scaffold) {
        return false;
      }
      if (e == focus) found = true;
      return !found;
    });
    if (found) {
      await t.sendKeyEvent(LogicalKeyboardKey.enter);
      await t.pumpAndSettle();
      return;
    }
    await t.sendKeyEvent(LogicalKeyboardKey.tab);
    await t.pumpAndSettle();
  }
  fail('키보드 접근 실패 $target');
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(books.prepare);
  test('세 폭 기준 전후와 높이 제한, 출발 창과 숨은 비교 창 구분', () {
    for (final (g, o, min) in [
      (1.0, 21.0, 440),
      (1.3, 21.0, 480),
      (1.0, 29.0, 480),
      (1.5, 21.0, 520),
      (1.0, 35.0, 520),
    ]) {
      for (final (n, boundary) in [(2, 880), (3, 3 * min), (4, 4 * min)]) {
        for (final d in [-1, 0, 1]) {
          final l = ReaderLayout.resolve(
            width: (boundary + d).toDouble(),
            height: 800,
            generalScale: g,
            original: o,
            preferred: 4,
            count: 5,
            tab: 3,
            active: 1,
            recent: [3, 1, 4, 2],
          );
          expect(l.visible.length, d < 0 ? n - 1 : n);
          expect(l.visible, contains(3));
          expect(l.translationIndex, l.visible.length >= 3 ? 1 : 3);
        }
      }
    }
    final small = ReaderLayout.resolve(
      width: 2200,
      height: 390,
      generalScale: 1.5,
      original: 35,
      preferred: 4,
      count: 5,
      tab: 4,
      active: 0,
      recent: [4, 2],
    );
    expect(small.visible, [4]);
    expect(small.translationIndex, 4);
  });
  testWidgets('360 폭에서 마우스로 마지막 판본 전환·추가·닫기와 번역 보호', (t) async {
    final c = await start(t);
    await resize(t, 360, 640);
    await append(t, 'RP');
    await append(t, 'WEB');
    await show(t, 0);
    await show(t, 2);
    expect(c.tab, 2);
    expect(c.state.active, 0);
    await click(t, find.text('마태복음 1:5').first);
    await show(t, 0);
    expect(c.state.active, 2);
    await click(t, find.byTooltip('번역 시작'));
    expect(find.textContaining('번역할 원문 절이나 단어를 직접 선택하세요'), findsOneWidget);
    expect(find.text('채택 원전과 번역 범위'), findsNothing);
    await t.pump(const Duration(seconds: 5));
    await t.pumpAndSettle();
    await show(t, 2);
    await click(t, find.byTooltip('비교 창 닫기'));
    expect(c.state.panes.length, 2);
    expect(c.tab, 0);
  });
  testWidgets('네 칸·최근 본 창·임시 축소와 복귀, 원문 위치와 선택 보존', (t) async {
    final c = await start(t);
    await append(t, 'RP');
    await append(t, 'WEB');
    await append(t, 'SBL');
    final state = c.state;
    await split(t, 4);
    expect(find.byTooltip('자료 정보'), findsNWidgets(3));
    await resize(t, 1920);
    expect(find.byTooltip('자료 정보'), findsNWidgets(4));
    await show(t, 1);
    await show(t, 3);
    await resize(t, 1366);
    expect(pane(0), findsOneWidget);
    expect(pane(1), findsOneWidget);
    expect(pane(2), findsNothing);
    expect(pane(3), findsOneWidget);
    await resize(t, 1024);
    expect(pane(0), findsOneWidget);
    expect(pane(3), findsOneWidget);
    await resize(t, 640);
    expect(pane(0), findsNothing);
    await resize(t, 1920);
    expect(c.state, same(state));
    expect(c.state.panes.first.current.ref, '1:5');
    expect(find.byTooltip('자료 정보'), findsNWidgets(4));
    await split(t, 1);
    expect(pane(3), findsOneWidget);
    expect(pane(0), findsNothing);
    await split(t, 2);
    expect(pane(0), findsOneWidget);
    expect(pane(3), findsOneWidget);
  });
  testWidgets('키보드로 판본 목록·배치·추가 메뉴와 닫기 접근', (t) async {
    final c = await start(t);
    await append(t, 'RP');
    await append(t, 'WEB');
    await resize(t, 640);
    await keyboard(t, list);
    await keyboard(t, option(0));
    expect(c.tab, 0);
    await keyboard(t, list);
    await keyboard(t, option(2));
    expect(c.tab, 2);
    await keyboard(t, layout);
    await keyboard(t, choice(3));
    await keyboard(t, add);
    expect(find.text('WEB · 영어'), findsOneWidget);
    await t.sendKeyEvent(LogicalKeyboardKey.escape);
    await t.pumpAndSettle();
    await keyboard(t, find.byTooltip('비교 창 닫기'));
    expect(c.state.panes.length, 2);
  });
  testWidgets('보이는 출발 창을 우선하고 숨겨진 출발 창으로 번역하지 않는다', (t) async {
    final c = await start(t);
    await append(t, 'RP');
    await append(t, 'WEB');
    await split(t, 3);
    await click(
      t,
      find.descendant(of: pane(1), matching: find.text('마태복음 1:5')).first,
    );
    await show(t, 2);
    expect(c.state.active, 1);
    expect(c.tab, 2);
    final translate = find.text('번역 시작');
    await click(t, translate);
    expect(
      find.descendant(
        of: find.byType(AlertDialog),
        matching: find.textContaining('RP 2018'),
      ),
      findsOneWidget,
    );
    await click(t, find.text('취소'));
    await split(t, 2);
    expect(pane(1), findsNothing);
    await click(t, translate);
    expect(find.textContaining('WEB은 비교용입니다'), findsOneWidget);
    expect(find.text('채택 원전과 번역 범위'), findsNothing);
  });
  testWidgets('같은 칸 폭으로 돌아오면 숨긴 첫 창의 스크롤 위치가 유지된다', (t) async {
    final c = await start(t);
    await append(t, 'RP');
    await append(t, 'WEB');
    await show(t, 2);
    final first = c.state.panes.first;
    final view = find.descendant(
      of: pane(0),
      matching: find.byType(CustomScrollView),
    );
    await t.drag(view, const Offset(0, -125));
    await t.pumpAndSettle();
    final offset = t.widget<CustomScrollView>(view).controller!.offset;
    expect(offset, greaterThan(0));
    expect(c.offsets[first], closeTo(offset, 0.1));
    await split(t, 1);
    expect(pane(0), findsNothing);
    await split(t, 2);
    expect(
      t.widget<CustomScrollView>(view).controller!.offset,
      closeTo(offset, 0.1),
    );
    expect(c.state.panes.first, same(first));
  });
}
