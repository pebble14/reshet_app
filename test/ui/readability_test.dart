import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:reshet_app/data/repositories/readability_preferences.dart';
import 'package:reshet_app/database/database_service.dart';
import 'package:reshet_app/main.dart';
import 'package:reshet_app/ui/readability.dart';
import 'package:reshet_app/ui/readability_controller.dart';
import 'package:reshet_app/ui/readability_settings_dialog.dart';
import 'package:reshet_app/ui/scripture_screen.dart';

import 'translation_workspace_test.dart' show Books, field, input, start, until;

class Failing extends ReadabilityPreferences {
  @override
  Future<bool> save(ReadingSizes s) async => false;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const key = 'scripture.position.v2';
  const defaults = ReadingSizes();
  setUp(
    () => SharedPreferences.setMockInitialValues({
      'first_run_brand_intro_seen': true,
    }),
  );
  test('기본 크기와 손상 설정 처리', () async {
    final store = ReadabilityPreferences();
    for (final bad in [
      null,
      '{',
      '[]',
      jsonEncode({'general': 0, 'original': 999, 'translation': -2}),
    ]) {
      SharedPreferences.setMockInitialValues({
        ReadabilityPreferences.key: ?bad,
      });
      final s = await store.load();
      expect((s.general, s.original, s.translation), (100, 21, 20));
    }
  });
  test('기존 읽기 크기 인수 후 위치 변경에도 새 설정 유지', () async {
    final raw = jsonEncode({
      'size': 29.0,
      'panes': ['keep'],
    });
    SharedPreferences.setMockInitialValues({key: raw, 'theme_mode': 'dark'});
    final store = ReadabilityPreferences();
    final s = await store.load();
    expect(s.original, 29);
    final c = ReadabilityController(s);
    addTearDown(c.dispose);
    expect(
      await c.apply(s.withValues(general: 115, original: 25, translation: 26)),
      true,
    );
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString(key), raw);
    expect(prefs.getString('theme_mode'), 'dark');
    await prefs.setString(key, jsonEncode({'size': 17}));
    final read = await ReadabilityPreferences().load();
    expect((read.general, read.original, read.translation), (115, 25, 26));
  });
  test('저장 실패 시 기존 값 유지', () async {
    final c = ReadabilityController(defaults, preferences: Failing());
    addTearDown(c.dispose);
    expect(await c.apply(const ReadingSizes(general: 150)), false);
    expect(c.sizes.general, 100);
    expect(c.saving, false);
  });
  Future<void> view(WidgetTester t, Size size) async {
    t.view.physicalSize = size;
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
  }

  Widget app(
    ReadabilityController c,
    Widget home, {
    bool dark = false,
    double scale = 1,
  }) => Readability(
    controller: c,
    child: ListenableBuilder(
      listenable: c,
      builder: (_, child) => MaterialApp(
        theme: Readability.theme(
          ColorScheme.fromSeed(
            seedColor: Colors.blueGrey,
            brightness: dark ? Brightness.dark : Brightness.light,
          ),
          c.sizes,
        ),
        builder: (context, ch) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(textScaler: TextScaler.linear(scale)),
          child: ch!,
        ),
        home: home,
      ),
    ),
  );
  Future<void> press(WidgetTester t, Finder f) async {
    await t.ensureVisible(f.first);
    await t.pumpAndSettle();
    await t.tap(f.first);
    await t.pumpAndSettle();
  }

  for (final size in [
    const Size(1920, 1080),
    const Size(1600, 900),
    const Size(1366, 768),
    const Size(1280, 720),
    const Size(1024, 600),
    const Size(800, 480),
    const Size(390, 844),
    const Size(360, 640),
  ]) {
    for (final dark in [false, true]) {
      testWidgets('설정 확대와 취소·적용 $size dark=$dark', (t) async {
        await view(t, size);
        final c = ReadabilityController(
          const ReadingSizes(general: 150, original: 35, translation: 32),
        );
        addTearDown(c.dispose);
        await t.pumpWidget(
          app(
            c,
            Scaffold(
              body: Builder(
                builder: (context) => TextButton(
                  onPressed: () => showDialog<ThemeMode>(
                    context: context,
                    builder: (_) =>
                        const ReadabilitySettingsDialog(ThemeMode.system),
                  ),
                  child: const Text('열기'),
                ),
              ),
            ),
            dark: dark,
            scale: size.width <= 800 ? (dark ? 2 : 1.5) : 1,
          ),
        );
        await press(t, find.text('열기'));
        await press(t, find.text('글자 크기 모두 초기화'));
        expect(find.text('100%'), findsOneWidget);
        await press(t, find.text('취소'));
        expect(c.sizes.general, 150);
        await press(t, find.text('열기'));
        await press(t, find.text('글자 크기 모두 초기화'));
        await press(t, find.byTooltip('일반 화면과 설명서 확대'));
        await press(t, find.byTooltip('성경 원문과 전체 용례 축소'));
        await press(t, find.byTooltip('개인 번역문 확대'));
        await press(t, find.text('적용'));
        final s = await ReadabilityPreferences().load();
        expect((s.general, s.original, s.translation), (115, 19, 22));
        expect(t.takeException(), isNull);
      });
    }
  }
  testWidgets('항목별 초기화·하한과 저장 실패 후 재조정', (t) async {
    await view(t, const Size(1024, 720));
    final c = ReadabilityController(
      const ReadingSizes(general: 90, original: 15, translation: 16),
      preferences: Failing(),
    );
    addTearDown(c.dispose);
    await t.pumpWidget(
      app(c, const Scaffold(body: ReadabilitySettingsDialog(ThemeMode.light))),
    );
    for (final area in ReadingArea.values) {
      final button = find.ancestor(
        of: find.byTooltip('${area.label} 축소'),
        matching: find.byType(IconButton),
      );
      expect(t.widget<IconButton>(button).onPressed, isNull);
    }
    await press(t, find.text('기본값').at(1));
    expect(find.text('21'), findsOneWidget);
    expect(find.text('90%'), findsOneWidget);
    expect(find.text('16'), findsOneWidget);
    await press(t, find.text('적용'));
    expect(find.textContaining('저장하지 못했습니다'), findsOneWidget);
    expect(c.sizes.original, 15);
    await press(t, find.byTooltip('성경 원문과 전체 용례 확대'));
    expect(find.text('23'), findsOneWidget);
  });
  group('격리 화면', () {
    setUpAll(DatabaseService.initialize);
    setUp(() async {
      final dir = await Directory.systemTemp.createTemp('readability-r1-');
      await File('data/reshet_seed.db').copy('${dir.path}/reshet_work.db');
      DatabaseService.setDataRootOverrideForTest(dir.path);
      addTearDown(() async {
        await DatabaseService.closeDatabase();
        DatabaseService.setDataRootOverrideForTest(null);
        await dir.delete(recursive: true);
      });
    });
    testWidgets('설정과 설명서에서 일반 크기 변경 후 홈 검색어 유지', (t) async {
      await view(t, const Size(1366, 768));
      await t.pumpWidget(const ReshetApp());
      await until(t, find.byType(TextField));
      final box = find.byType(TextField).first;
      await t.enterText(box, 'H1');
      await t.tap(find.byTooltip('설정'));
      await until(t, find.text('다크'));
      await until(t, find.byType(CircularProgressIndicator), gone: true);
      await press(t, find.text('다크'));
      await press(t, find.byTooltip('일반 화면과 설명서 확대'));
      await press(t, find.text('적용'));
      expect(
        t.widget<MaterialApp>(find.byType(MaterialApp)).themeMode,
        ThemeMode.dark,
      );
      expect(t.widget<TextField>(box).controller!.text, 'H1');
      await t.tap(find.byTooltip('사용 설명서'));
      await t.pump();
      await until(t, find.text('처음 실행하기'));
      await press(t, find.text('처음 실행하기'));
      await press(t, find.byTooltip('설명서 확대'));
      expect((await ReadabilityPreferences().load()).general, 130);
      expect(find.byType(SelectableText), findsWidgets);
      await press(t, find.byTooltip('설명서 확대'));
      expect((await ReadabilityPreferences().load()).general, 150);
      expect(find.byTooltip('설명서 글자 크기'), findsOneWidget);
      await press(t, find.byTooltip('설명서 닫기'));
      expect(t.widget<TextField>(box).controller!.text, 'H1');
      await t.pumpWidget(const SizedBox.shrink());
      // 홈 그래프의 비동기 SQLite 조회가 종료될 때까지 실제 I/O를 진행한다.
      await t.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 350)),
      );
      await t.pump(const Duration(seconds: 11));
    });
    testWidgets('원문과 번역문 최대 크기에서 간편 조절', (t) async {
      await view(t, const Size(800, 600));
      final c = ReadabilityController(
        const ReadingSizes(general: 150, original: 35, translation: 32),
      );
      addTearDown(c.dispose);
      await t.pumpWidget(
        app(c, ScriptureScreen(repository: Books()), dark: true),
      );
      await t.pumpAndSettle();
      expect(
        t
            .widget<IconButton>(
              find.widgetWithIcon(IconButton, Icons.text_increase),
            )
            .onPressed,
        isNull,
      );
      await start(t);
      await press(t, find.byTooltip('번역문 글자 크기'));
      await press(t, find.text('번역문 축소'));
      expect(t.widget<TextField>(field).style!.fontSize, 30);
      expect(c.sizes.original, 35);
      await t.pumpWidget(const SizedBox.shrink());
    });
    testWidgets('원문·번역문 독립 조절과 입력 위치 보존', (t) async {
      await view(t, const Size(1280, 800));
      final c = ReadabilityController(defaults);
      addTearDown(c.dispose);
      await t.pumpWidget(app(c, ScriptureScreen(repository: Books())));
      await t.pumpAndSettle();
      await press(t, find.byTooltip('글자 확대'));
      expect(c.sizes.original, 23);
      await start(t);
      await t.enterText(field, '가상 문장');
      final caret = input(t).selection;
      await press(t, find.byTooltip('번역문 확대'));
      expect(input(t).text, '가상 문장');
      expect(input(t).selection, caret);
      expect(t.widget<TextField>(field).style!.fontSize, 22);
      expect((c.sizes.original, c.sizes.general), (23, 100));
      await t.pump(const Duration(seconds: 2));
      await until(t, find.text('자동 저장됨'));
      await t.pumpWidget(const SizedBox.shrink());
    });
  });
}
