import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:reshet_app/data/repositories/word_repository.dart';
import 'package:reshet_app/database/database_service.dart';
import 'package:reshet_app/domain/graph/graph_edge.dart';
import 'package:reshet_app/domain/graph/graph_node.dart';
import 'package:reshet_app/domain/graph/graph_meanings.dart';
import 'package:reshet_app/domain/graph/graph_view_data.dart';
import 'package:reshet_app/domain/graph/graph_word_label_display_item.dart';
import 'package:reshet_app/domain/graph/layout/graph_layout_options.dart';
import 'package:reshet_app/domain/graph/layout/force_directed_layout_strategy.dart';
import 'package:reshet_app/ui/graph_node_labels.dart';
import 'package:reshet_app/ui/word_graph_cache.dart';
import '../../tool/readability_graph_trial.dart' show GraphPreview, samples;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  for (final count in [0, 1, 2, 3, 4, 5, 8, 11]) {
    test('유효한 필드 $count개와 나머지 수', () {
      final list = [for (int i = 1; i <= count; i++) '항목 $i'];
      final model = GraphMeanings([' ', ...list, '']);
      expect(model.lines, list.take(3));
      expect(model.remaining, count > 3 ? count - 3 : 0);
      expect(() => model.lines.add('x'), throwsUnsupportedError);
    });
  }
  test('공백과 반복, 구두점은 필드 단위로 처리한다', () {
    final data = GraphMeanings(['  가·나, 다 ', ' ', '같은 값', '같은 값', '다음', '']);
    expect(data.lines, ['가·나, 다', '같은 값', '같은 값']);
    expect(data.remaining, 1);
    expect(data, GraphMeanings(['가·나, 다', '같은 값', '같은 값', '마지막']));
    expect(data, isNot(GraphMeanings([...data.lines])));
  });
  test('격리 DB의 순번과 일괄 조회, 읽기 불변과 캐시 갱신', () async {
    await DatabaseService.initialize();
    final dir = await Directory.systemTemp.createTemp('reshet-r7-');
    for (final f in ['seed', 'work']) {
      await File('data/reshet_seed.db').copy('${dir.path}/reshet_$f.db');
    }
    DatabaseService.setDataRootOverrideForTest(dir.path);
    addTearDown(() async {
      WordGraphDataCache.clear();
      await DatabaseService.closeDatabase();
      DatabaseService.setDataRootOverrideForTest(null);
      await dir.delete(recursive: true);
    });
    final db = await DatabaseService.openDatabaseFile();
    expect(
      await FileSystemEntity.identical(db.path, '${dir.path}/reshet_work.db'),
      isTrue,
    );
    final repo = WordRepository();
    const a = '77777777-7777-4777-8777-777777777777';
    const b = '88888888-8888-4888-8888-888888888888';
    for (final id in [a, b]) {
      await db.insert('WORD_TABLE', {'id': id, '언어': '시험'});
      await db.insert('word_expression_set', {
        'word_id': id,
        'seq': 1,
        'is_representative': 1,
        'spelling': '가상 표기',
      });
    }
    for (final i in [8, 6, 2, 4, 1, 3, 7, 5]) {
      await db.insert('word_meaning_set', {
        'word_id': a,
        'seq': i,
        'meaning': '필드 $i',
      });
    }
    await db.insert('WORD_RELATION', {
      'word_id_1': a,
      'word_id_2': b,
      'direction_code': 'unknown',
      'updated_at': DateTime.now().toIso8601String(),
    });
    Future<List<Object>> snapshot() async => [
      await db.query(
        'word_meaning_set',
        where: 'word_id=?',
        whereArgs: [a],
        orderBy: 'seq',
      ),
      await db.query('WORD_RELATION', where: 'word_id_1=?', whereArgs: [a]),
    ];
    final before = await snapshot();
    final center = await repo
        .getGraphCenterWordDisplayItemByIdForGraphCenterSingleWord(a);
    final batch = await repo.getWordLabelDisplayItemsByIdsForGraphBatch([
      b,
      a,
      b,
    ]);
    expect(batch.map((item) => item.wordId), [b, a]);
    expect(batch.first.nodeMeanings.lines, isEmpty);
    expect(batch.last.nodeMeanings.lines, ['필드 1', '필드 2', '필드 3']);
    expect(batch.last.nodeMeanings.remaining, 5);
    expect(center!.nodeMeanings, batch.last.nodeMeanings);
    expect(center.primaryMeaning, '필드 1');
    final page = await repo.getVisibleGraphDataForGraph(b);
    expect(page.relationEdges, hasLength(1));
    expect(page.connectedWords, hasLength(1));
    expect(
      page.wordLabels.singleWhere((label) => label.wordId == a).nodeMeanings,
      center.nodeMeanings,
    );
    WordGraphDataCache.putBaseGraph(
      centerWordId: b,
      connectedWords: page.connectedWords,
      wordLabels: page.wordLabels,
      relationEdges: page.relationEdges,
    );
    WordGraphDataCache.putExpansion(
      centerWordId: b,
      sourceWordId: a,
      connectedWords: page.connectedWords,
      wordLabels: page.wordLabels,
      relationEdges: page.relationEdges,
    );
    expect(
      WordGraphDataCache.getBaseGraph(centerWordId: b)!.wordLabels,
      page.wordLabels,
    );
    expect(
      WordGraphDataCache.getExpansion(
        centerWordId: b,
        sourceWordId: a,
      )!.wordLabels,
      page.wordLabels,
    );
    expect(await snapshot(), before);
    await db.update(
      'word_meaning_set',
      {'meaning': '수정한 둘째'},
      where: 'word_id=? AND seq=2',
      whereArgs: [a],
    );
    WordGraphDataCache.invalidate(b);
    expect(WordGraphDataCache.getBaseGraph(centerWordId: b), isNull);
    expect(
      WordGraphDataCache.getExpansion(centerWordId: b, sourceWordId: a),
      isNull,
    );
    final refreshed = await repo.getWordLabelDisplayItemsByIdsForGraphBatch([
      a,
    ]);
    expect(refreshed.single.nodeMeanings.lines[1], '수정한 둘째');
    expect(refreshed.single, isNot(batch.last));
  });
  for (final level in PeripheralNodeLodLevel.values) {
    testWidgets('번호 없는 주변 노드 $level', (t) async {
      final label = GraphWordLabelDisplayItem(
        wordId: 'private',
        representativeSpelling: '표기',
        representativeTransliteration: '음역',
        displayStrongNumber: '',
        language: '언어',
        primaryMeaning: '첫째',
        nodeMeanings: GraphMeanings(['첫째', '둘째', '셋째', '넷째']),
      );
      await t.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Center(
              child: graphPeripheralLabels(
                label,
                level: level,
                diameter: GraphNodeSize.second,
                primaryLabelStyle: const TextStyle(fontSize: 9),
                secondaryLabelStyle: const TextStyle(fontSize: 8),
              ),
            ),
          ),
        ),
      );
      expect(find.text('표기'), findsOneWidget);
      expect(find.text('private'), findsNothing);
      for (final text in ['첫째', '둘째', '셋째', '의미 +1']) {
        expect(
          find.text(text),
          level == PeripheralNodeLodLevel.lod3 ? findsOneWidget : findsNothing,
        );
      }
      expect(find.text('넷째'), findsNothing);
    });
  }
  for (final size in [
    const Size(1920, 1080),
    const Size(1366, 768),
    const Size(800, 480),
    const Size(390, 844),
    const Size(340, 560),
  ]) {
    testWidgets('미리보기 $size 밝게·어둡게·확대와 내용 대조', (t) async {
      t.view.physicalSize = size;
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.resetPhysicalSize);
      addTearDown(t.view.resetDevicePixelRatio);
      await t.pumpWidget(const GraphPreview());
      Future<void> choose(String text) async {
        final item = find.text(text);
        await t.ensureVisible(item);
        await t.pumpAndSettle();
        await t.tap(item);
        await t.pumpAndSettle();
      }

      for (final mode in [false, true]) {
        if (mode) {
          await choose('다크');
          await choose('확대');
        }
        for (final entry in samples.entries) {
          await choose(entry.key);
          final nonEmpty = entry.value
              .where((x) => x.trim().isNotEmpty)
              .toList();
          for (final prefix in [
            'graph-center-node-line:center',
            'graph-peripheral-node-lod-line:other',
          ]) {
            for (int i = 0; i < 3; i++) {
              final f = find.byKey(
                ValueKey('$prefix:meaning${i == 0 ? '' : '-${i + 1}'}'),
              );
              if (i >= nonEmpty.length) {
                expect(f, findsNothing);
                continue;
              }
              final line = t.widget<Text>(f);
              expect(line.data!.replaceAll('\u2009', ''), nonEmpty[i]);
              expect(line.maxLines, 1);
              expect(line.overflow, TextOverflow.ellipsis);
            }
            final more = find.byKey(ValueKey('$prefix:remaining'));
            if (nonEmpty.length > 3) {
              expect(t.widget<Text>(more).data, '의미 +${nonEmpty.length - 3}');
            } else {
              expect(more, findsNothing);
            }
          }
          expect(t.takeException(), isNull);
        }
      }
    });
  }
  for (final n in [4, 8, 12, 13, 18, 24, 30, 48]) {
    test('방사형 연결 $n개 배치 후 원형 경계 간격', () {
      final data = GraphViewData(
        centerNodeId: '0',
        nodes: [
          for (int i = 0; i <= n; i++)
            GraphNode(
              wordId: '$i',
              label: '$i',
              depth: i == 0 ? 0 : 1,
              isCenter: i == 0,
            ),
        ],
        edges: [
          for (int i = 1; i <= n; i++) GraphEdge(sourceId: '0', targetId: '$i'),
        ],
      );
      for (int seed = 0; seed < 6; seed++) {
        final pos = const ForceDirectedLayoutStrategy()
            .layout(data, layoutSeed: seed)
            .positionedNodes;
        for (int i = 0; i < n; i++) {
          for (int j = i + 1; j <= n; j++) {
            final clearance =
                (pos['$i']! - pos['$j']!).distance -
                (i == 0 ? GraphNodeSize.center : GraphNodeSize.first) / 2 -
                GraphNodeSize.first / 2;
            expect(
              clearance,
              greaterThanOrEqualTo(10),
              reason: 'seed $seed, $i, $j',
            );
          }
        }
      }
    });
  }
}
