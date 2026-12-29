import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:reshet_app/data/repositories/word_repository.dart';
import 'package:reshet_app/database/database_service.dart';
import 'package:reshet_app/ui/home_screen.dart';
import 'package:reshet_app/ui/word_detail_screen.dart';
import 'package:reshet_app/ui/word_explorer_screen.dart';
import 'package:reshet_app/ui/word_graph_screen.dart';
import 'package:reshet_app/ui/word_info_panel.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _graphCommandOverflowKey = Key('mobile-graph-command-overflow');
const _graphCommandLabels = [
  '전체보기',
  '보기 초기화',
  '선택 노드 중앙 맞춤',
  '관계 추가',
  '선택 단어 삭제',
  '단어 추가',
];

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late String repoRootPath;
  late String sourceWorkDbPath;
  Directory? isolatedRoot;

  setUpAll(() async {
    repoRootPath = Directory.current.path;
    sourceWorkDbPath = p.join(repoRootPath, 'data', 'reshet_work.db');

    expect(
      File(sourceWorkDbPath).existsSync(),
      isTrue,
      reason: 'Phase 20-C runtime guardrail needs the current work DB.',
    );

    await DatabaseService.closeDatabase();
    await DatabaseService.initialize();
  });

  setUp(() async {
    await DatabaseService.closeDatabase();
    isolatedRoot = await _createIsolatedWorkspace(sourceWorkDbPath);
    Directory.current = isolatedRoot!.path;
    DatabaseService.setDataRootOverrideForTest(
      p.join(isolatedRoot!.path, 'data'),
    );
    SharedPreferences.setMockInitialValues({
      'first_run_brand_intro_seen': true,
    });
  });

  tearDown(() async {
    await Future<void>.delayed(const Duration(milliseconds: 100));
    await DatabaseService.closeDatabase();
    DatabaseService.setDataRootOverrideForTest(null);
    Directory.current = repoRootPath;

    if (isolatedRoot != null && isolatedRoot!.existsSync()) {
      await _deleteIsolatedWorkspace(isolatedRoot!);
    }
  });

  group('Phase 20-C transient search result surface runtime guardrail', () {
    testWidgets(
      'large-screen search returns to the Rail word after changing graph center',
      (tester) async {
        final adamWordId = await _strongWordId(tester, 'H120');
        final adamNameWordId = await _strongWordId(tester, 'H121');
        _setSurfaceSize(tester, const Size(1440, 1000));
        await tester.pumpWidget(const MaterialApp(home: HomeScreen()));
        final rail = _strongRailListFinder();
        final explorer = find.byType(WordExplorerScreen);
        final graph = find.byType(WordGraphScreen);
        final detail = find.byType(WordInfoPanel);
        bool showsGraphCenter(String wordId) => find
            .byKey(ValueKey('graph-center-node:$wordId'))
            .evaluate()
            .isNotEmpty;
        String detailStrong() => detail.evaluate().isEmpty
            ? ''
            : formatWordDisplayStrong(
                tester
                        .widget<WordInfoPanel>(detail)
                        .displayItem
                        .displayStrongNumber ??
                    '',
              );

        await _pumpUntil(
          tester,
          () => rail.evaluate().isNotEmpty,
          reason: 'Strong Rail must load before jumping to H120.',
        );
        final strongField = find.widgetWithText(TextField, 'Strong/스트롱');
        await tester.enterText(strongField, 'H120');
        await _pumpStrongJumpAnimation(tester);
        await tester.tap(
          find.descendant(of: rail, matching: find.text('H120')),
        );

        final adamNameNode = find.byKey(
          ValueKey('graph-peripheral-node:$adamNameWordId'),
        );
        await _pumpUntil(
          tester,
          () =>
              showsGraphCenter(adamWordId) &&
              detailStrong() == 'H120' &&
              adamNameNode.hitTestable().evaluate().isNotEmpty,
          reason:
              'Rail selection must open H120 with H121 visible in the graph.',
        );
        final explorerElement = tester.element(explorer);
        await tester.tap(adamNameNode);
        final centerAction = find.byKey(
          const Key('selected-node-center-action'),
        );
        await _pumpUntil(
          tester,
          () =>
              centerAction.hitTestable().evaluate().isNotEmpty &&
              detailStrong() == 'H121',
          reason: 'Selecting H121 must expose the graph center action.',
        );
        await tester.tap(centerAction);
        await _pumpUntil(
          tester,
          () => showsGraphCenter(adamNameWordId) && detailStrong() == 'H121',
          reason:
              'Graph center action must open H121 in the existing Explorer.',
        );

        final searchField = find.widgetWithText(
          TextField,
          '검색 (표기·음역·발음·의미·스트롱)',
        );
        final candidate = find.byKey(
          ValueKey('large-screen-transient-search-result-$adamWordId'),
        );
        await tester.enterText(searchField, '아담');

        Future<void> selectAdamResult() async {
          await tester.tap(find.byTooltip('검색'));
          // 확장 가능한 행으로 인해 대상이 첫 화면 아래에 있을 수 있다.
          await _pumpUntil(
            tester,
            () => _transientCandidateTiles().evaluate().isNotEmpty,
            reason: '검색 목록이 열려야 한다.',
          );
          await tester.scrollUntilVisible(
            candidate,
            100,
            scrollable: _scrollableInside(_transientSurfaceFinder()),
          );
          await tester.pumpAndSettle();
          await _pumpUntil(
            tester,
            () => candidate.evaluate().isNotEmpty,
            reason: 'The integrated search must show the H120 result for 아담.',
          );
          expect(showsGraphCenter(adamNameWordId), isTrue);
          await tester.tap(candidate);
          await tester.pump();
          expect(_transientSurfaceFinder(), findsNothing);
          await _pumpUntil(
            tester,
            () => showsGraphCenter(adamWordId) && detailStrong() == 'H120',
            reason: 'Selecting H120 must update both the graph and the detail.',
          );
          expect(tester.element(explorer), same(explorerElement));
        }

        await selectAdamResult();

        final back = find.descendant(
          of: graph,
          matching: find.widgetWithIcon(IconButton, Icons.arrow_back),
        );
        final forward = find.descendant(
          of: graph,
          matching: find.widgetWithIcon(IconButton, Icons.arrow_forward),
        );
        await tester.tap(back);
        await _pumpUntil(
          tester,
          () =>
              showsGraphCenter(adamNameWordId) &&
              tester.widget<IconButton>(forward).onPressed != null,
          reason: 'History must return to H121 and offer forward navigation.',
        );
        expect(tester.widget<IconButton>(back).onPressed, isNotNull);
        await tester.tap(forward);
        await _pumpUntil(
          tester,
          () => showsGraphCenter(adamWordId),
          reason: 'History must go forward to the H120 search result.',
        );

        await tester.tap(back);
        await _pumpUntil(
          tester,
          () => showsGraphCenter(adamNameWordId),
          reason: 'The previous graph center must remain available.',
        );
        await selectAdamResult();

        await tester.tap(
          find.descendant(of: rail, matching: find.text('H121')),
        );
        await _pumpUntil(
          tester,
          () => showsGraphCenter(adamNameWordId) && detailStrong() == 'H121',
          reason: 'Strong Rail must still open H121 after search navigation.',
        );
        expect(tester.element(explorer), isNot(same(explorerElement)));
        await _disposeRuntimeApp(tester);
      },
    );

    testWidgets(
      'large-screen submit, dismiss, Strong, clear, and candidate tap keep boundaries',
      (tester) async {
        _setSurfaceSize(tester, const Size(1440, 1000));
        await tester.pumpWidget(const MaterialApp(home: HomeScreen()));
        await _pumpUntil(
          tester,
          () => find.byType(WordExplorerScreen).evaluate().length == 1,
          reason: 'large-screen Explorer pane must mount after DB bootstrap.',
        );
        await _waitForExplorerBootstrap(tester);

        final explorerFinder = find.byType(WordExplorerScreen);
        final initialExplorerElement = tester.element(explorerFinder);
        final initialExplorer = tester.widget<WordExplorerScreen>(
          explorerFinder,
        );
        final searchField = find.widgetWithText(
          TextField,
          '검색 (표기·음역·발음·의미·스트롱)',
        );
        final strongField = find.widgetWithText(TextField, 'Strong/스트롱');

        expect(_strongRailListFinder(), findsOneWidget);
        expect(_defaultStrongListFinder(), findsNothing);
        expect(tester.getSize(_strongRailListFinder()).width, 160.0);
        expect(tester.getSize(strongField).width, 136.0);
        final initialStrongRailRect = tester.getRect(_strongRailListFinder());
        final initialExplorerRect = tester.getRect(explorerFinder);
        expect(
          tester
              .widget<TextField>(strongField)
              .decoration
              ?.floatingLabelBehavior,
          FloatingLabelBehavior.always,
        );

        await tester.enterText(strongField, 'H7225');
        await _pumpStrongJumpAnimation(tester);

        expect(tester.widget<TextField>(strongField).controller?.text, 'H7225');
        expect(tester.takeException(), isNull);
        expect(_strongRailListFinder(), findsOneWidget);
        expect(_defaultStrongListFinder(), findsNothing);

        await tester.enterText(searchField, 'H2');
        await tester.tap(find.byTooltip('검색'));
        await _pumpUntil(
          tester,
          () => _transientCandidateTiles().evaluate().isNotEmpty,
          reason: 'large-screen H2 submit must show transient candidates.',
        );

        expect(_transientSurfaceFinder(), findsOneWidget);
        expect(tester.element(explorerFinder), same(initialExplorerElement));
        expect(tester.getRect(_strongRailListFinder()), initialStrongRailRect);
        expect(tester.getRect(explorerFinder), initialExplorerRect);
        expect(
          tester.widget<WordExplorerScreen>(explorerFinder).initialWordId,
          initialExplorer.initialWordId,
        );
        expect(_strongRailListFinder(), findsOneWidget);
        expect(_leftSearchCandidateTiles(), findsNothing);

        await tester.tap(
          find.byKey(
            const Key('dismiss-large-screen-transient-search-result-surface'),
          ),
        );
        await tester.pump();

        expect(_transientSurfaceFinder(), findsNothing);
        expect(_strongRailListFinder(), findsOneWidget);
        expect(_leftSearchCandidateTiles(), findsNothing);
        expect(tester.getRect(_strongRailListFinder()), initialStrongRailRect);
        expect(tester.getRect(explorerFinder), initialExplorerRect);
        expect(tester.element(explorerFinder), same(initialExplorerElement));
        expect(
          tester.widget<WordExplorerScreen>(explorerFinder).initialWordId,
          initialExplorer.initialWordId,
        );

        await tester.enterText(strongField, 'G26');
        await _pumpStrongJumpAnimation(tester);

        expect(_transientSurfaceFinder(), findsNothing);
        expect(_strongRailListFinder(), findsOneWidget);
        expect(_leftSearchCandidateTiles(), findsNothing);
        expect(tester.getRect(_strongRailListFinder()), initialStrongRailRect);
        expect(tester.getRect(explorerFinder), initialExplorerRect);
        expect(tester.element(explorerFinder), same(initialExplorerElement));
        expect(
          tester.widget<WordExplorerScreen>(explorerFinder).initialWordId,
          initialExplorer.initialWordId,
        );

        await tester.tap(find.byTooltip('검색'));
        await _pumpUntil(
          tester,
          () => _transientCandidateTiles().evaluate().isNotEmpty,
          reason: 'repeated H2 submit must reopen transient candidates.',
        );

        await tester.enterText(strongField, 'H85');
        await _pumpStrongJumpAnimation(tester);

        expect(_transientSurfaceFinder(), findsOneWidget);
        expect(_strongRailListFinder(), findsOneWidget);
        expect(_leftSearchCandidateTiles(), findsNothing);
        expect(tester.getRect(_strongRailListFinder()), initialStrongRailRect);
        expect(tester.getRect(explorerFinder), initialExplorerRect);
        expect(tester.element(explorerFinder), same(initialExplorerElement));
        expect(
          tester.widget<WordExplorerScreen>(explorerFinder).initialWordId,
          initialExplorer.initialWordId,
        );

        await tester.tap(find.byTooltip('초기화'));
        await tester.pump();
        await _pumpUntil(
          tester,
          () => _strongRailListFinder().evaluate().length == 1,
          reason: 'clear must restore the Strong Rail.',
        );

        expect(_transientSurfaceFinder(), findsNothing);
        expect(_strongRailListFinder(), findsOneWidget);
        expect(_defaultStrongListFinder(), findsNothing);
        expect(tester.getRect(_strongRailListFinder()), initialStrongRailRect);
        expect(tester.getRect(explorerFinder), initialExplorerRect);
        expect(tester.element(explorerFinder), same(initialExplorerElement));
        expect(
          tester.widget<WordExplorerScreen>(explorerFinder).initialWordId,
          initialExplorer.initialWordId,
        );

        await tester.enterText(searchField, 'H2');
        await tester.testTextInput.receiveAction(TextInputAction.done);
        await _pumpUntil(
          tester,
          () => _transientCandidateTiles().evaluate().isNotEmpty,
          reason: 'H2 submit must show a selectable transient candidate.',
        );

        final railPosition = tester
            .state<ScrollableState>(_scrollableInside(_strongRailListFinder()))
            .position;
        final railOffsetBeforeSelection = railPosition.pixels;
        final h2WordId = await _strongWordId(tester, 'H2');
        await tester.tap(
          find.byKey(Key('large-screen-transient-search-result-$h2WordId')),
        );
        final detail = find.byType(WordInfoPanel);
        await _pumpUntil(
          tester,
          () =>
              find
                  .byKey(Key('graph-center-node:$h2WordId'))
                  .evaluate()
                  .isNotEmpty &&
              detail.evaluate().isNotEmpty,
          reason:
              'explicit transient candidate tap must retarget the Explorer.',
        );

        expect(_transientSurfaceFinder(), findsNothing);
        expect(
          formatWordDisplayStrong(
            tester
                    .widget<WordInfoPanel>(detail)
                    .displayItem
                    .displayStrongNumber ??
                '',
          ),
          'H2',
        );
        expect(tester.element(explorerFinder), same(initialExplorerElement));
        expect(railPosition.pixels, railOffsetBeforeSelection);

        await _disposeRuntimeApp(tester);
      },
    );

    testWidgets('large-screen no-result state is shown inside the panel', (
      tester,
    ) async {
      _setSurfaceSize(tester, const Size(1440, 1000));
      await tester.pumpWidget(const MaterialApp(home: HomeScreen()));
      await _pumpUntil(
        tester,
        () => find.byType(WordExplorerScreen).evaluate().length == 1,
        reason: 'large-screen Explorer pane must mount after DB bootstrap.',
      );
      await _waitForExplorerBootstrap(tester);

      final explorerFinder = find.byType(WordExplorerScreen);
      final initialExplorer = tester.widget<WordExplorerScreen>(explorerFinder);
      final searchField = find.widgetWithText(
        TextField,
        '검색 (표기·음역·발음·의미·스트롱)',
      );

      await tester.enterText(searchField, 'PHASE20C_RESULT_NOT_FOUND_20260606');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await _pumpUntil(
        tester,
        () =>
            find
                .byKey(const Key('large-screen-transient-search-result-empty'))
                .evaluate()
                .length ==
            1,
        reason: 'large-screen no-result state must render inside the panel.',
      );

      expect(_transientSurfaceFinder(), findsOneWidget);
      expect(
        tester.widget<WordExplorerScreen>(explorerFinder).initialWordId,
        initialExplorer.initialWordId,
      );

      await _disposeRuntimeApp(tester);
    });

    testWidgets(
      'large-screen outside click, empty input, and bounds keep polish contracts',
      (tester) async {
        _setSurfaceSize(tester, const Size(1440, 1000));
        await tester.pumpWidget(const MaterialApp(home: HomeScreen()));
        await _pumpUntil(
          tester,
          () => find.byType(WordExplorerScreen).evaluate().length == 1,
          reason: 'large-screen Explorer pane must mount after DB bootstrap.',
        );
        await _waitForExplorerBootstrap(tester);

        final explorerFinder = find.byType(WordExplorerScreen);
        final searchField = find.byType(TextField).first;
        final initialExplorer = tester.widget<WordExplorerScreen>(
          explorerFinder,
        );
        final initialExplorerRect = tester.getRect(explorerFinder);
        final initialStrongRailRect = tester.getRect(_strongRailListFinder());
        final initialStrongRailScrollOffset = tester
            .state<ScrollableState>(_scrollableInside(_strongRailListFinder()))
            .position
            .pixels;
        const panelQuery = 'H';

        Future<void> openPanelWithSubmit() async {
          await tester.enterText(searchField, panelQuery);
          await tester.testTextInput.receiveAction(TextInputAction.done);
          await _pumpUntil(
            tester,
            () => _transientCandidateTiles().evaluate().isNotEmpty,
            reason:
                '$panelQuery submit must open the transient candidate panel.',
          );
        }

        void expectBaseLayoutAndTargetUnchanged() {
          expect(
            tester.getRect(_strongRailListFinder()),
            initialStrongRailRect,
          );
          expect(tester.getRect(explorerFinder), initialExplorerRect);
          expect(
            tester.widget<WordExplorerScreen>(explorerFinder).initialWordId,
            initialExplorer.initialWordId,
          );
        }

        await openPanelWithSubmit();

        expect(
          tester.getSize(_transientSurfaceFinder()).height,
          lessThanOrEqualTo(320.0),
        );
        final resultScrollable = _scrollableInside(
          find.byKey(const Key('large-screen-transient-search-result-list')),
        );
        expect(
          tester
              .state<ScrollableState>(resultScrollable)
              .position
              .maxScrollExtent,
          greaterThan(0.0),
        );
        expect(_outsideDismissLayerFinder(), findsOneWidget);

        await tester.tapAt(
          Offset(
            initialExplorerRect.center.dx,
            initialExplorerRect.bottom - 20,
          ),
        );
        await tester.pump();

        expect(_transientSurfaceFinder(), findsNothing);
        expectBaseLayoutAndTargetUnchanged();

        await openPanelWithSubmit();
        await tester.tapAt(
          Offset(
            initialStrongRailRect.center.dx,
            initialStrongRailRect.bottom - 20,
          ),
        );
        await tester.pump();

        expect(_transientSurfaceFinder(), findsNothing);
        expectBaseLayoutAndTargetUnchanged();
        expect(
          tester
              .state<ScrollableState>(
                _scrollableInside(_strongRailListFinder()),
              )
              .position
              .pixels,
          initialStrongRailScrollOffset,
        );

        await openPanelWithSubmit();
        await tester.enterText(searchField, '');
        await tester.pump();

        expect(_transientSurfaceFinder(), findsNothing);
        expect(tester.widget<TextField>(searchField).controller?.text, isEmpty);
        expectBaseLayoutAndTargetUnchanged();

        await _disposeRuntimeApp(tester);
      },
    );

    testWidgets(
      'large-screen Enter submit supports immediate escape without search refocus click',
      (tester) async {
        _setSurfaceSize(tester, const Size(1440, 1000));
        await tester.pumpWidget(const MaterialApp(home: HomeScreen()));
        await _pumpUntil(
          tester,
          () => find.byType(WordExplorerScreen).evaluate().length == 1,
          reason: 'large-screen Explorer pane must mount after DB bootstrap.',
        );
        await _waitForExplorerBootstrap(tester);

        final explorerFinder = find.byType(WordExplorerScreen);
        final initialExplorerWordId = tester
            .widget<WordExplorerScreen>(explorerFinder)
            .initialWordId;
        final searchField = find.byType(TextField).first;

        await tester.enterText(searchField, 'H2');
        await tester.testTextInput.receiveAction(TextInputAction.done);
        await _pumpUntil(
          tester,
          () => _transientCandidateTiles().evaluate().isNotEmpty,
          reason: 'Enter submit must open the transient candidate panel.',
        );

        expect(
          tester.widget<TextField>(searchField).focusNode?.hasFocus,
          isTrue,
        );

        await tester.sendKeyEvent(LogicalKeyboardKey.escape);
        await tester.pump();

        expect(_transientSurfaceFinder(), findsNothing);
        expect(tester.widget<TextField>(searchField).controller?.text, 'H2');
        expect(
          tester.widget<WordExplorerScreen>(explorerFinder).initialWordId,
          initialExplorerWordId,
        );

        await _disposeRuntimeApp(tester);
      },
    );

    testWidgets(
      'large-screen search button and panel scroll support immediate escape',
      (tester) async {
        _setSurfaceSize(tester, const Size(1440, 1000));
        await tester.pumpWidget(const MaterialApp(home: HomeScreen()));
        await _pumpUntil(
          tester,
          () => find.byType(WordExplorerScreen).evaluate().length == 1,
          reason: 'large-screen Explorer pane must mount after DB bootstrap.',
        );
        await _waitForExplorerBootstrap(tester);

        final explorerFinder = find.byType(WordExplorerScreen);
        final initialExplorerWordId = tester
            .widget<WordExplorerScreen>(explorerFinder)
            .initialWordId;
        final searchField = find.byType(TextField).first;
        final resultList = find.byKey(
          const Key('large-screen-transient-search-result-list'),
        );

        await tester.enterText(searchField, 'H');
        await tester.tap(find.byTooltip('검색'));
        await _pumpUntil(
          tester,
          () => _transientCandidateTiles().evaluate().isNotEmpty,
          reason: 'search button must open the transient candidate panel.',
        );

        expect(
          tester.widget<TextField>(searchField).focusNode?.hasFocus,
          isTrue,
        );

        await tester.drag(resultList, const Offset(0, -120));
        await tester.pump();

        expect(
          tester.widget<TextField>(searchField).focusNode?.hasFocus,
          isTrue,
        );

        await tester.sendKeyEvent(LogicalKeyboardKey.escape);
        await tester.pump();

        expect(_transientSurfaceFinder(), findsNothing);
        expect(tester.widget<TextField>(searchField).controller?.text, 'H');
        expect(
          tester.widget<WordExplorerScreen>(explorerFinder).initialWordId,
          initialExplorerWordId,
        );

        await _disposeRuntimeApp(tester);
      },
    );

    testWidgets('small-screen keeps search result detail route flow', (
      tester,
    ) async {
      _setSurfaceSize(tester, const Size(800, 900));
      await tester.pumpWidget(const MaterialApp(home: HomeScreen()));
      await _pumpUntil(
        tester,
        () => _defaultStrongListFinder().evaluate().length == 1,
        reason: 'small-screen default Strong list must render after bootstrap.',
      );

      expect(_defaultStrongListFinder(), findsOneWidget);
      expect(_strongRailListFinder(), findsNothing);

      final searchField = find.widgetWithText(
        TextField,
        '검색 (표기·음역·발음·의미·스트롱)',
      );
      await tester.enterText(searchField, 'H2');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await _pumpUntil(
        tester,
        () => find.byType(ListTile).evaluate().isNotEmpty,
        reason: 'small-screen search must render at least one candidate.',
      );

      expect(_transientSurfaceFinder(), findsNothing);
      expect(find.byType(WordExplorerScreen), findsNothing);

      await tester.tap(find.byType(ListTile).first);
      await _pumpUntil(
        tester,
        () => find.byType(WordDetailScreen).evaluate().length == 1,
        reason: 'small-screen search result tap must open the detail route.',
      );

      expect(_transientSurfaceFinder(), findsNothing);
      expect(find.byType(WordExplorerScreen), findsNothing);
      expect(find.byType(WordDetailScreen), findsOneWidget);

      final graphAction = find.text('그래프 보기');
      await tester.ensureVisible(graphAction);
      await tester.tap(graphAction);
      await _pumpUntil(
        tester,
        () => find.byType(WordGraphScreen).evaluate().length == 1,
        reason: 'small-screen detail graph action must open the graph route.',
      );

      expect(find.byType(WordGraphScreen), findsOneWidget);
      expect(find.byType(WordExplorerScreen), findsNothing);

      await _disposeRuntimeApp(tester);
    });

    testWidgets(
      'large-screen detail focus widens the pane without route or owner changes',
      (tester) async {
        SharedPreferences.setMockInitialValues({
          'first_run_brand_intro_seen': true,
          'explorer_graph_detail_split_fraction': 0.60,
        });
        final preferences = await SharedPreferences.getInstance();

        _setSurfaceSize(tester, const Size(1440, 1000));
        await tester.pumpWidget(const MaterialApp(home: HomeScreen()));
        await _pumpUntil(
          tester,
          () => find.byType(WordExplorerScreen).evaluate().length == 1,
          reason: 'large-screen Explorer pane must mount after DB bootstrap.',
        );
        await _waitForExplorerBootstrap(tester);
        await _pumpUntil(
          tester,
          () => find.text('상세 영역 넓게 보기').evaluate().length == 1,
          reason: 'Explorer detail focus action must render after bootstrap.',
        );
        await _pumpUntil(
          tester,
          () => find.byTooltip('전체보기').evaluate().length == 1,
          reason: 'wide embedded graph must expose direct graph commands.',
        );

        final explorerFinder = find.byType(WordExplorerScreen);
        final graphFinder = find.byType(WordGraphScreen);
        final detailFinder = find.byType(WordInfoPanel);
        final focusAction = find.text('상세 영역 넓게 보기');
        await tester.ensureVisible(focusAction);
        await tester.pump();
        expect(
          tester.takeException(),
          isNull,
          reason:
              'focus action precondition must not contain an earlier error.',
        );

        final initialExplorerElement = tester.element(explorerFinder);
        final initialExplorerWidget = tester.widget<WordExplorerScreen>(
          explorerFinder,
        );
        final initialGraphElement = tester.element(graphFinder);
        final initialGraphWidget = tester.widget<WordGraphScreen>(graphFinder);
        final initialGraphWidth = tester.getSize(graphFinder).width;
        final initialDetailWidth = tester.getSize(detailFinder).width;
        final initialAppBarCount = find.byType(AppBar).evaluate().length;
        final initialHistoryAvailability = initialGraphWidget.appBarActionPrefix
            .whereType<IconButton>()
            .map((action) => action.onPressed != null)
            .toList();

        expect(initialGraphWidget.onChangeCenterWordId, isNotNull);
        expect(initialGraphWidget.onDeletedSelectedWord, isNotNull);
        expect(find.byKey(_graphCommandOverflowKey), findsNothing);
        for (final label in _graphCommandLabels) {
          expect(find.byTooltip(label), findsOneWidget);
        }

        await tester.tap(focusAction);
        await tester.pump();
        expect(
          tester.takeException(),
          isNull,
          reason: 'pane-local focus must not produce a layout or route error.',
        );

        final focusedGraphWidget = tester.widget<WordGraphScreen>(graphFinder);
        final focusedGraphWidth = tester.getSize(graphFinder).width;
        final focusedDetailWidth = tester.getSize(detailFinder).width;
        final focusedHistoryAvailability = focusedGraphWidget.appBarActionPrefix
            .whereType<IconButton>()
            .map((action) => action.onPressed != null)
            .toList();

        expect(find.byType(WordDetailScreen), findsNothing);
        expect(find.byType(AppBar), findsNWidgets(initialAppBarCount));
        expect(find.byKey(_graphCommandOverflowKey), findsOneWidget);
        for (final label in _graphCommandLabels) {
          expect(find.byTooltip(label), findsNothing);
        }
        expect(focusedGraphWidth, lessThan(initialGraphWidth));
        expect(focusedGraphWidth, moreOrLessEquals(360.0, epsilon: 0.1));
        expect(focusedDetailWidth, greaterThan(initialDetailWidth));
        expect(tester.element(explorerFinder), same(initialExplorerElement));
        expect(tester.element(graphFinder), same(initialGraphElement));
        expect(
          tester.widget<WordExplorerScreen>(explorerFinder).key,
          initialExplorerWidget.key,
        );
        expect(
          tester.widget<WordExplorerScreen>(explorerFinder).initialWordId,
          initialExplorerWidget.initialWordId,
        );
        expect(
          focusedGraphWidget.centerWordId,
          initialGraphWidget.centerWordId,
        );
        expect(
          focusedGraphWidget.selectedWordId,
          initialGraphWidget.selectedWordId,
        );
        expect(focusedHistoryAvailability, initialHistoryAvailability);
        expect(
          preferences.getDouble('explorer_graph_detail_split_fraction'),
          0.60,
        );

        await tester.tap(find.byKey(_graphCommandOverflowKey));
        await tester.pumpAndSettle();
        for (final label in _graphCommandLabels) {
          expect(find.text(label), findsOneWidget);
        }
        await tester.tap(find.text('보기 초기화'));
        await tester.pump();

        await tester.tap(focusAction);
        await tester.pump();

        final repeatedGraphWidget = tester.widget<WordGraphScreen>(graphFinder);
        expect(tester.getSize(graphFinder).width, focusedGraphWidth);
        expect(tester.getSize(detailFinder).width, focusedDetailWidth);
        expect(tester.element(explorerFinder), same(initialExplorerElement));
        expect(tester.element(graphFinder), same(initialGraphElement));
        expect(
          repeatedGraphWidget.centerWordId,
          initialGraphWidget.centerWordId,
        );
        expect(
          repeatedGraphWidget.selectedWordId,
          initialGraphWidget.selectedWordId,
        );
        expect(
          preferences.getDouble('explorer_graph_detail_split_fraction'),
          0.60,
        );
        expect(
          tester.takeException(),
          isNull,
          reason: 'repeated pane-local focus must remain error-free.',
        );

        final dividerFinder = find.byWidgetPredicate(
          (widget) =>
              widget is MouseRegion &&
              widget.cursor == SystemMouseCursors.resizeColumn,
          description: 'Explorer graph/detail resize divider',
        );
        expect(dividerFinder, findsOneWidget);

        await tester.drag(dividerFinder, const Offset(300, 0));
        await tester.pump();
        expect(tester.getSize(graphFinder).width, greaterThan(360.0));
        expect(find.byKey(_graphCommandOverflowKey), findsNothing);
        expect(tester.takeException(), isNull);

        await tester.drag(dividerFinder, const Offset(-1000, 0));
        await tester.pump();
        expect(
          tester.getSize(graphFinder).width,
          moreOrLessEquals(360.0, epsilon: 0.1),
        );
        expect(find.byKey(_graphCommandOverflowKey), findsOneWidget);
        expect(tester.takeException(), isNull);
        await _pumpUntil(
          tester,
          () =>
              preferences.getDouble('explorer_graph_detail_split_fraction') !=
              0.60,
          reason: 'manual divider drag must persist its own minimum fraction.',
        );
        final manuallyStoredFraction = preferences.getDouble(
          'explorer_graph_detail_split_fraction',
        );
        expect(manuallyStoredFraction, isNotNull);

        await _disposeRuntimeApp(tester);
        await tester.pumpWidget(const MaterialApp(home: HomeScreen()));
        await _pumpUntil(
          tester,
          () => find.byType(WordExplorerScreen).evaluate().length == 1,
          reason: 'remounted Explorer must restore the manual split fraction.',
        );
        await _waitForExplorerBootstrap(tester);
        await _pumpUntil(
          tester,
          () => find.byKey(_graphCommandOverflowKey).evaluate().length == 1,
          reason: 'restored minimum graph pane must keep compact commands.',
        );

        expect(
          tester.getSize(find.byType(WordGraphScreen)).width,
          moreOrLessEquals(360.0, epsilon: 0.1),
        );
        expect(
          preferences.getDouble('explorer_graph_detail_split_fraction'),
          manuallyStoredFraction,
        );
        expect(tester.takeException(), isNull);

        await _disposeRuntimeApp(tester);
      },
    );
  });
}

Finder _transientSurfaceFinder() {
  return find.byKey(const Key('large-screen-transient-search-result-surface'));
}

Finder _transientCandidateTiles() {
  return find.descendant(
    of: _transientSurfaceFinder(),
    matching: find.byType(ListTile),
  );
}

Finder _outsideDismissLayerFinder() {
  return find.byKey(
    const Key('large-screen-transient-search-result-outside-dismiss-layer'),
  );
}

Finder _scrollableInside(Finder parent) {
  return find.descendant(of: parent, matching: find.byType(Scrollable)).first;
}

Future<String> _strongWordId(WidgetTester tester, String strong) async {
  final matches = await tester.runAsync(
    () => WordRepository().searchStrongExactMap(strong),
  );
  return matches!.single.wordId;
}

Finder _leftSearchCandidateTiles() {
  // 왼쪽 Strong 입력란과 목록을 함께 감싼 열만 검사한다.
  // Explorer 상세의 Strong 원자료 펼침 항목도 ListTile을 사용한다.
  final leftPane = find
      .ancestor(
        of: find.widgetWithText(TextField, 'Strong/스트롱'),
        matching: find.byType(Column),
      )
      .first;
  expect(
    find.descendant(of: leftPane, matching: _strongRailListFinder()),
    findsOneWidget,
  );
  return find.descendant(of: leftPane, matching: find.byType(ListTile));
}

Finder _strongRailListFinder() {
  return find.byWidgetPredicate(
    (widget) => widget is ListView && widget.itemExtent == 46.0,
    description: 'Strong Rail ListView',
  );
}

Finder _defaultStrongListFinder() {
  return find.byWidgetPredicate(
    (widget) => widget is ListView && widget.itemExtent == 56.0,
    description: 'default Strong browse/discovery ListView',
  );
}

void _setSurfaceSize(WidgetTester tester, Size size) {
  tester.view.devicePixelRatio = 1.0;
  tester.view.physicalSize = size;
  addTearDown(tester.view.resetDevicePixelRatio);
  addTearDown(tester.view.resetPhysicalSize);
}

Future<void> _pumpUntil(
  WidgetTester tester,
  bool Function() condition, {
  required String reason,
}) async {
  for (var attempt = 0; attempt < 100; attempt++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 50)),
    );
    await tester.pump(const Duration(milliseconds: 100));
    if (condition()) {
      return;
    }
  }

  expect(condition(), isTrue, reason: reason);
}

Future<void> _waitForExplorerBootstrap(WidgetTester tester) {
  return _pumpUntil(
    tester,
    () => find.byType(CircularProgressIndicator).evaluate().isEmpty,
    reason: 'Explorer bootstrap reads must finish before boundary assertions.',
  );
}

Future<void> _pumpStrongJumpAnimation(WidgetTester tester) async {
  await tester.pump(const Duration(milliseconds: 350));
  await tester.pump(const Duration(milliseconds: 250));
}

Future<void> _disposeRuntimeApp(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox.shrink());
  await tester.runAsync(
    () => Future<void>.delayed(const Duration(milliseconds: 100)),
  );
  await tester.pump(const Duration(seconds: 11));
}

Future<Directory> _createIsolatedWorkspace(String sourceWorkDbPath) async {
  final isolatedRoot = await Directory.systemTemp.createTemp(
    'reshet_phase20c_runtime_',
  );
  final isolatedDataDir = Directory(p.join(isolatedRoot.path, 'data'));
  await isolatedDataDir.create(recursive: true);
  await File(
    sourceWorkDbPath,
  ).copy(p.join(isolatedDataDir.path, 'reshet_seed.db'));
  await File(
    sourceWorkDbPath,
  ).copy(p.join(isolatedDataDir.path, 'reshet_work.db'));

  return isolatedRoot;
}

Future<void> _deleteIsolatedWorkspace(Directory isolatedRoot) async {
  for (var attempt = 0; attempt < 10; attempt++) {
    try {
      await isolatedRoot.delete(recursive: true);
      return;
    } on FileSystemException {
      await Future<void>.delayed(const Duration(milliseconds: 100));
    }
  }

  await isolatedRoot.delete(recursive: true);
}
