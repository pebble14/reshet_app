import 'dart:io';
import 'dart:ui' show PointerDeviceKind;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:reshet_app/database/database_service.dart';
import 'package:reshet_app/ui/word_graph_cache.dart';
import 'package:reshet_app/ui/word_graph_screen.dart';

const _centerWordId = '70000021-0000-4000-8000-000000000001';
const _targetWordId = '70000021-0000-4000-8000-000000000002';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late String repoRootPath;
  late String sourceWorkDbPath;
  Directory? isolatedRoot;
  late int relationId;

  setUpAll(() async {
    repoRootPath = Directory.current.path;
    sourceWorkDbPath = p.join(repoRootPath, 'data', 'reshet_work.db');

    expect(File(sourceWorkDbPath).existsSync(), isTrue);
    await DatabaseService.closeDatabase();
    await DatabaseService.initialize();
  });

  setUp(() async {
    await DatabaseService.closeDatabase();
    WordGraphDataCache.clear();
    isolatedRoot = await _createIsolatedWorkspace(sourceWorkDbPath);
    DatabaseService.setDataRootOverrideForTest(
      p.join(isolatedRoot!.path, 'data'),
    );

    final db = await DatabaseService.openDatabaseFile();
    await _insertWord(
      db,
      id: _centerWordId,
      language: '중심 언어',
      spelling: 'Phase39C Center',
      transliteration: '중심 음역',
      meaning: '중심 의미',
    );
    await _insertWord(
      db,
      id: _targetWordId,
      language: '상대 언어',
      spelling: 'Phase39C Target',
      transliteration: '상대 음역',
      meaning: '상대 의미',
    );
    relationId = await _insertRelation(
      db,
      wordId1: _centerWordId,
      wordId2: _targetWordId,
      description: 'Phase39C relation detail',
    );
  });

  tearDown(() async {
    await DatabaseService.closeDatabase();
    WordGraphDataCache.clear();
    DatabaseService.setDataRootOverrideForTest(null);

    if (isolatedRoot != null && isolatedRoot!.existsSync()) {
      await _deleteIsolatedWorkspace(isolatedRoot!);
    }
  });

  testWidgets('inner visual 밖 outer envelope 안쪽 탭도 기존 관계 상세를 연다', (
    tester,
  ) async {
    await _pumpGraph(tester);
    await _setCameraScale(tester, 1.2);
    await _pumpUntil(
      tester,
      () => _edgeChipFinder(relationId).evaluate().length == 1,
      reason: 'visible zoom에서는 edge chip이 렌더링되어야 한다.',
    );
    await tester.pumpAndSettle();

    final outerRect = tester.getRect(_edgeChipFinder(relationId));
    final innerRect = tester.getRect(_edgeChipVisualFinder(relationId));

    expect(outerRect.width, greaterThan(innerRect.width));
    expect(
      outerRect.width * outerRect.height,
      greaterThan(innerRect.width * innerRect.height),
    );

    final tapPoint = Offset(
      (innerRect.right + outerRect.right) / 2,
      outerRect.center.dy,
    );
    expect(innerRect.contains(tapPoint), isFalse);
    expect(outerRect.contains(tapPoint), isTrue);

    await tester.tapAt(tapPoint);
    await _pumpUntil(
      tester,
      () => find.byType(AlertDialog).evaluate().length == 1,
      reason: 'outer envelope 안쪽 탭은 기존 관계 상세 popup을 열어야 한다.',
    );

    expect(find.textContaining('관계:'), findsOneWidget);
    expect(find.textContaining('Phase39C Center'), findsWidgets);
    expect(find.textContaining('Phase39C Target'), findsWidgets);
    expect(find.text('Phase39C relation detail'), findsOneWidget);

    await _disposeRuntimeApp(tester);
  });

  const target = ValueKey<String>('graph-peripheral-node:$_targetWordId');
  for (final scale in [1.15, 1.2, 1.8, 3.5]) {
    testWidgets('R-7 관계 이름 왼쪽·가운데·오른쪽 클릭 배율 $scale', (tester) async {
      await _pumpGraph(tester);
      await _setCameraScale(tester, scale);
      await tester.pumpAndSettle();
      final chip = _edgeChipFinder(relationId);
      final viewer = find.byType(InteractiveViewer);
      final camera = tester
          .widget<InteractiveViewer>(viewer)
          .transformationController!;
      final delta = tester.getCenter(viewer) - tester.getCenter(chip);
      camera.value = Matrix4.translationValues(delta.dx, delta.dy, 0)
        ..multiply(camera.value);
      await tester.pumpAndSettle();
      final rect = tester.getRect(chip);
      expect(rect.overlaps(tester.getRect(find.byKey(target))), isFalse);
      expect(
        rect.overlaps(
          tester.getRect(
            find.byKey(
              const ValueKey<String>('graph-center-node:$_centerWordId'),
            ),
          ),
        ),
        isFalse,
      );
      for (final x in [rect.left + 0.25, rect.center.dx, rect.right - 0.25]) {
        await tester.tapAt(Offset(x, rect.center.dy));
        await _pumpUntil(
          tester,
          () => find.text('Phase39C relation detail').evaluate().isNotEmpty,
          reason: '관계 이름의 세 지점이 모두 같은 상세를 열어야 한다.',
        );
        await tester.pumpAndSettle();
        Navigator.of(tester.element(find.byType(AlertDialog))).pop();
        await tester.pumpAndSettle();
      }
      await _disposeRuntimeApp(tester);
    });
  }

  for (final outside in const [
    Offset(-60, 300),
    Offset(860, 300),
    Offset(400, -60),
    Offset(400, 660),
  ]) {
    testWidgets('R-7 배치 경계 밖 $outside 이동·확대·다시 끌기와 선택', (tester) async {
      await _pumpGraph(tester);
      await tester.pumpAndSettle();
      final viewer = find.byType(InteractiveViewer);
      final camera = tester
          .widget<InteractiveViewer>(viewer)
          .transformationController!;
      final node = find.byKey(target);
      final origin = tester.getTopLeft(viewer);
      final center = tester.getCenter(viewer) - origin;
      camera.value = Matrix4.translationValues(
        center.dx - 400,
        center.dy - 300,
        0,
      );
      await tester.pumpAndSettle();
      final initial = camera.value.clone();
      final drag = await tester.startGesture(
        tester.getCenter(node),
        kind: PointerDeviceKind.mouse,
      );
      await drag.moveBy(const Offset(24, 0));
      await tester.pump();
      await drag.moveBy(
        origin +
            center +
            outside -
            const Offset(400, 300) -
            tester.getCenter(node),
      );
      await tester.pump();
      // 드래그 중에는 배치 경계를 넘을 수 있다. 작은 그래프는 놓을 때
      // 기존 배치 정책대로 안쪽으로 돌아오므로 두 시점을 구분한다.
      final during = camera.toScene(tester.getCenter(node) - origin);
      expect((during - outside).distance, lessThan(1));
      expect(node.hitTestable(), findsOneWidget);
      await drag.up();
      await tester.pumpAndSettle();
      expect(camera.value, initial);
      final scene = camera.toScene(tester.getCenter(node) - origin);
      expect(const Rect.fromLTWH(0, 0, 800, 600).contains(scene), isTrue);
      await _setCameraScale(tester, 1.5);
      camera.value = Matrix4.translationValues(
        center.dx - scene.dx * 1.5,
        center.dy - scene.dy * 1.5,
        0,
      )..scaleByDouble(1.5, 1.5, 1, 1);
      await tester.pumpAndSettle();
      expect(node.hitTestable(), findsOneWidget);
      final before = tester.getCenter(node);
      final zoomed = camera.value.clone();
      final move = await tester.startGesture(
        before,
        kind: PointerDeviceKind.mouse,
      );
      await move.moveBy(const Offset(15, 0));
      await tester.pump();
      await move.moveBy(const Offset(28, 20));
      await tester.pump();
      await move.up();
      await tester.pumpAndSettle();
      expect(camera.value, zoomed);
      expect((tester.getCenter(node) - before).distance, greaterThan(5));
      await tester.tap(node);
      await _pumpUntil(
        tester,
        () => find
            .byKey(
              const ValueKey<String>(
                'graph-peripheral-node-selected-ring:$_targetWordId',
              ),
            )
            .evaluate()
            .isNotEmpty,
        reason: '배치 경계를 넘은 노드도 선택할 수 있어야 한다.',
      );
      await _disposeRuntimeApp(tester);
    });
  }
}

Finder _edgeChipFinder(int relationId) {
  return find.byKey(ValueKey<String>('graph-edge-chip:$relationId'));
}

Finder _edgeChipVisualFinder(int relationId) {
  return find.byKey(ValueKey<String>('graph-edge-chip-visual:$relationId'));
}

Future<void> _pumpGraph(WidgetTester tester) async {
  _setSurfaceSize(tester, const Size(1200, 900));
  await tester.pumpWidget(
    MaterialApp(home: WordGraphScreen(centerWordId: _centerWordId)),
  );

  await _pumpUntil(
    tester,
    () =>
        find.byType(CircularProgressIndicator).evaluate().isEmpty &&
        find
            .byKey(ValueKey<String>('graph-peripheral-node:$_targetWordId'))
            .evaluate()
            .isNotEmpty,
    reason: 'controlled graph fixture must render the target node.',
  );
}

Future<void> _setCameraScale(WidgetTester tester, double scale) async {
  final viewer = tester.widget<InteractiveViewer>(
    find.byType(InteractiveViewer),
  );
  final matrix = Matrix4.identity();
  matrix.scaleByDouble(scale, scale, scale, 1.0);
  viewer.transformationController!.value = matrix;
  viewer.onInteractionUpdate?.call(
    ScaleUpdateDetails(
      focalPoint: Offset.zero,
      localFocalPoint: Offset.zero,
      scale: scale,
    ),
  );
  await tester.pump(const Duration(milliseconds: 250));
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
    if (condition()) return;
  }

  expect(condition(), isTrue, reason: reason);
}

Future<void> _disposeRuntimeApp(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox.shrink());
  await tester.runAsync(
    () => Future<void>.delayed(const Duration(milliseconds: 100)),
  );
  await tester.pump();
}

Future<Directory> _createIsolatedWorkspace(String sourceWorkDbPath) async {
  final isolatedRoot = await Directory.systemTemp.createTemp(
    'reshet_phase39c_edge_chip_',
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

Future<void> _insertWord(
  dynamic db, {
  required String id,
  required String language,
  required String spelling,
  required String transliteration,
  required String meaning,
}) async {
  await db.insert('WORD_TABLE', {'id': id, '\uC5B8\uC5B4': language});
  await db.insert('word_meaning_set', {
    'word_id': id,
    'seq': 1,
    'meaning': meaning,
  });
  await db.insert('word_expression_set', {
    'word_id': id,
    'seq': 1,
    'is_representative': 1,
    'spelling': spelling,
    'transliteration': transliteration,
  });
}

Future<int> _insertRelation(
  dynamic db, {
  required String wordId1,
  required String wordId2,
  required String description,
}) async {
  return await db.insert('WORD_RELATION', {
        'word_id_1': wordId1,
        'word_id_2': wordId2,
        'direction_code': 'unknown',
        'description': description,
        'updated_at': DateTime.now().toIso8601String(),
      })
      as int;
}
