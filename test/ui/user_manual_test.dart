import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:reshet_app/ui/user_manual.dart';
import 'package:reshet_app/ui/home_screen.dart';
import 'package:reshet_app/database/database_service.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'translation_workspace_test.dart' show open, start, until, input, field;
import 'translation_research_test.dart' show current;

class _Missing extends CachingAssetBundle {
  _Missing(this.suffix);
  final String suffix;
  @override
  Future<ByteData> load(String key) => throw UnsupportedError(key);
  @override
  Future<String> loadString(String key, {bool cache = true}) async {
    if (key.endsWith(suffix)) throw FlutterError('missing');
    return rootBundle.loadString(key);
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const prefix = 'docs/manual/ko/';
  test('11개 문서와 앱 목차, 실제 번들 원문이 일치한다', () async {
    final index = await rootBundle.loadString('${prefix}index.txt');
    final rows = index.trim().split(RegExp(r'\r?\n'));
    expect(rows, hasLength(11));
    for (int i = 0; i < rows.length; i++) {
      final row = rows[i].split('  ');
      final key = prefix + row.first;
      final body = await rootBundle.loadString(key);
      expect(body, File(key).readAsStringSync());
      expect(body.split('\n').first.trim(), '# ${i + 1}. ${row.last}');
    }
  });
  Future<void> view(
    WidgetTester t, {
    AssetBundle? bundle,
    int? chapter,
    double scale = 1,
  }) async {
    await t.pumpWidget(
      MaterialApp(
        home: MediaQuery(
          data: MediaQueryData(textScaler: TextScaler.linear(scale)),
          child: Scaffold(
            body: UserManual(bundle: bundle ?? rootBundle, chapter: chapter),
          ),
        ),
      ),
    );
    await t.pump();
    await until(t, find.byType(CircularProgressIndicator), gone: true);
    await t.pumpAndSettle();
  }

  testWidgets('검색·동의어·결과 없음·지우기', (t) async {
    await view(t);
    for (final pair in {
      '개정 번호': '8.',
      '확정했는데 초안': '8.',
      '보존본': '10.',
      '복원 실패': '11.',
    }.entries) {
      await t.enterText(find.byType(TextField), pair.key);
      await t.pumpAndSettle();
      final target = find.byWidgetPredicate(
        (w) => w is Text && (w.data ?? '').startsWith(pair.value),
      );
      await t.tap(target.first);
      await t.pumpAndSettle();
      expect(find.byType(SelectableText), findsWidgets);
    }
    await t.enterText(find.byType(TextField), 'ZZZX');
    await t.pump();
    expect(find.textContaining('검색 결과가 없'), findsOneWidget);
    await t.tap(find.byTooltip('검색 지우기'));
    await t.pumpAndSettle();
    expect(find.text('하던 번역 이어 쓰기'), findsOneWidget);
  });
  testWidgets('좁은 창 큰 글자에서 목차와 본문 왕복', (t) async {
    await t.binding.setSurfaceSize(const Size(340, 560));
    addTearDown(() => t.binding.setSurfaceSize(null));
    await view(t, scale: 1.65);
    await t.tap(find.text('하던 번역 이어 쓰기'));
    await t.pumpAndSettle();
    expect(find.text('7. 문단 작성과 이어 쓰기'), findsOneWidget);
    await t.tap(find.byTooltip('목차로 돌아가기'));
    await t.pumpAndSettle();
    expect(find.byType(TextField), findsOneWidget);
  });
  for (final file in ['index.txt', '11.md']) {
    testWidgets('$file 누락 시 앱 밖 경로 제공', (t) async {
      await view(t, bundle: _Missing(file), chapter: 11);
      expect(
        find.textContaining('Manual/11.md', findRichText: true),
        findsOneWidget,
      );
    });
  }
  group('격리 화면', () {
    late Directory dir;
    setUp(() async {
      SharedPreferences.setMockInitialValues({
        'first_run_brand_intro_seen': true,
      });
      await DatabaseService.initialize();
      dir = await Directory.systemTemp.createTemp('manual82-');
      await File('data/reshet_seed.db').copy('${dir.path}/reshet_work.db');
      DatabaseService.setDataRootOverrideForTest(dir.path);
    });
    tearDown(() async {
      await DatabaseService.closeDatabase();
      DatabaseService.setDataRootOverrideForTest(null);
      await dir.delete(recursive: true);
    });
    testWidgets('좁은 창의 프로그램 정보에서 설명서 열기', (t) async {
      t.view.devicePixelRatio = 1;
      t.view.physicalSize = const Size(390, 650);
      addTearDown(t.view.resetPhysicalSize);
      addTearDown(t.view.resetDevicePixelRatio);
      await t.pumpWidget(const MaterialApp(home: HomeScreen()));
      await until(t, find.byType(TextField));
      expect(find.byTooltip('사용 설명서'), findsNothing);
      await t.tap(find.byTooltip('프로그램 정보'));
      await until(t, find.text('사용 설명서'));
      await t.tap(find.text('사용 설명서'));
      await t.pump();
      await until(t, find.byType(UserManual));
      await until(t, find.byType(CircularProgressIndicator), gone: true);
      expect(find.text('처음 실행하기'), findsOneWidget);
      await t.pumpWidget(const SizedBox.shrink());
    });
    testWidgets('홈 검색어와 포커스 유지, 프로그램 정보 진입', (t) async {
      await t.pumpWidget(const MaterialApp(home: HomeScreen()));
      await until(t, find.byType(TextField));
      final box = find.byType(TextField).first;
      await t.enterText(box, 'H1');
      final edit = t.state<EditableTextState>(find.byType(EditableText).first);
      await t.tap(find.byTooltip('사용 설명서'));
      await t.pump();
      await until(t, find.byType(CircularProgressIndicator), gone: true);
      await t.pumpAndSettle();
      await t.tap(find.byTooltip('설명서 닫기'));
      await t.pumpAndSettle();
      expect(edit.widget.controller.text, 'H1');
      expect(edit.widget.focusNode.hasFocus, isTrue);
      await t.tap(find.byTooltip('프로그램 정보'));
      await t.pumpAndSettle();
      await t.tap(find.text('사용 설명서'));
      await t.pump();
      await until(t, find.byType(CircularProgressIndicator), gone: true);
      await t.pumpAndSettle();
      expect(find.byType(UserManual), findsOneWidget);
      await t.pumpWidget(const SizedBox.shrink());
    });
    testWidgets('DB 준비 중 버튼과 초기화 실패 시 복구 안내', (t) async {
      final invalid = File('${dir.path}/invalid')..writeAsStringSync('invalid');
      DatabaseService.setDataRootOverrideForTest(invalid.path);
      await t.pumpWidget(const MaterialApp(home: HomeScreen()));
      expect(
        t
            .widget<IconButton>(
              find.widgetWithIcon(IconButton, Icons.help_outline),
            )
            .onPressed,
        isNotNull,
      );
      await until(t, find.text('복구 안내'));
      await t.tap(find.text('복구 안내'));
      await t.pump();
      await until(t, find.byType(CircularProgressIndicator), gone: true);
      await t.pumpAndSettle();
      expect(find.text('11. 문제가 생겼을 때'), findsWidgets);
      await t.pumpWidget(const SizedBox.shrink());
    });
    testWidgets('번역 본문·커서·판본 유지, 도움말로 새 개정 없음', (t) async {
      final reader = await open(t);
      await start(t);
      await t.enterText(field, '가상 문장');
      await until(t, find.text('자동 저장됨'));
      input(t).selection = const TextSelection.collapsed(offset: 2);
      final value = input(t).value;
      final panes = reader.state.panes;
      final before = await current(t);
      await t.tap(find.byTooltip('읽기·번역 도움말'));
      await t.pump();
      await until(t, find.byType(CircularProgressIndicator), gone: true);
      await t.pumpAndSettle();
      expect(find.text('5. 원문 읽기와 판본 대조'), findsWidgets);
      await t.tap(find.byTooltip('설명서 닫기'));
      await t.pumpAndSettle();
      expect(input(t).value, value);
      expect(reader.state.panes, panes);
      expect((await current(t)).head, before.head);
      await t.pumpWidget(const SizedBox.shrink());
    });
  });
}
