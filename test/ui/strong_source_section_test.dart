import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:reshet_app/database/word_id_migration.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:reshet_app/data/repositories/strong_source_repository.dart';
import 'package:reshet_app/data/repositories/word_repository.dart';
import 'package:reshet_app/database/database_service.dart';
import 'package:reshet_app/domain/word/word_detail_like_display_item.dart';
import 'package:reshet_app/ui/word_detail_screen.dart';
import 'package:reshet_app/ui/word_explorer_screen.dart';
import 'package:reshet_app/ui/word_info_panel.dart';
import 'package:shared_preferences/shared_preferences.dart';

Future<void> waitFor(WidgetTester tester, Finder finder) async {
  for (var i = 0; i < 100; i++) {
    await tester.pump(const Duration(milliseconds: 50));
    if (finder.evaluate().isNotEmpty) return;
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 25)),
    );
  }
  expect(finder, findsWidgets);
}

final heading = find.text('Strong 원자료');
final original = find.byWidgetPredicate(
  (widget) =>
      widget is RichText &&
      widget.text
          .toPlainText(includeSemanticsLabels: false)
          .contains('corresponding to 1'),
);

Future<void> expand(WidgetTester tester) async {
  await waitFor(tester, heading);
  expect(original, findsNothing);
  await tester.ensureVisible(heading);
  await tester.tap(heading);
  await waitFor(tester, original);
  await tester.pump(const Duration(milliseconds: 350));
  await tester.ensureVisible(original);
  await tester.pump();
}

Future<void> follow(
  WidgetTester tester, {
  Finder? paragraph,
  String label = '1',
}) async {
  final text = tester.renderObject<RenderParagraph>(paragraph ?? original);
  final index = text.text
      .toPlainText(includeSemanticsLabels: false)
      .indexOf(label);
  final box = text
      .getBoxesForSelection(
        TextSelection(baseOffset: index, extentOffset: index + label.length),
      )
      .first;
  await tester.tapAt(text.localToGlobal(box.toRect().center));
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const source = StrongSourceRepository();
  test('고정 판본의 아람어와 히브리어 원문, 참조 표시와 뒤 문장', () async {
    final parts = (await source.read('h0002'))!;
    expect(
      parts.map((p) => p.text).join(),
      'אַב\n\t\t(Aramaic) corresponding to 1\n\t\tfather.',
    );
    expect(parts[1], (text: '1', target: 'H1'));
    expect((await source.read('H1'))!.first.text, startsWith('אָב'));
    expect(await source.read('H9999'), isNull);
    expect(await source.read('G1x'), isNull);
  });
  test('헬라어 인라인 문자, 순서, 교차 참조 앞자리 0 보존', () async {
    final one = (await source.read('G1'))!;
    expect(one.first.text, contains('ἄν'));
    expect(one.map((e) => e.target).whereType<String>(), ['G427', 'G260']);
    final two = (await source.read('G2'))!;
    expect(two.first.text, contains('Ἀαρών'));
    expect(two[1], (text: '0175', target: 'H175'));
    expect(two.last.text, '); Aaron, the brother of Moses:--Aaron.');
  });

  test('숫자 이외의 원문 표시는 유지하고 대상은 XML src에서 읽는다', () async {
    for (final key in ['H7207', 'H7212', 'H4758']) {
      expect(
        await source.read(key),
        contains((text: '7200a', target: 'H7200')),
      );
    }
  });

  group('격리된 시험 DB', () {
    late Directory root;
    late String h1, h2, h3;
    late WordDetailLikeDisplayItem item;
    late int changes;
    setUpAll(() async {
      SharedPreferences.setMockInitialValues({});
      root = await Directory.systemTemp.createTemp('strong-reader-');
      DatabaseService.setDataRootOverrideForTest(root.path);
      await DatabaseService.initialize();
      DatabaseService.configureWordUuidMigration(
        enabled: true,
        releaseWordIds: ReleaseWordIdCatalog.fromJson(
          await rootBundle.loadString(ReleaseWordIdCatalog.assetPath),
        ),
      );
      await File('data/reshet_seed.db').copy('${root.path}/reshet_work.db');
      final db = await DatabaseService.openDatabaseFile();
      expect(File(db.path).parent.path, root.path);
      final repo = WordRepository();
      h1 = (await repo.searchStrongExactMap('H1')).single.wordId;
      h2 = (await repo.searchStrongExactMap('H2')).single.wordId;
      h3 = (await repo.searchStrongExactMap('H3')).single.wordId;
      expect(h1, hasLength(36));
      item = (await repo.getWordDetailLikeDisplayItemByIdForDetailScreen(h2))!;
      changes =
          (await db.rawQuery('SELECT total_changes() AS n')).single['n'] as int;
    });
    tearDownAll(() async {
      await DatabaseService.closeDatabase();
      DatabaseService.configureWordUuidMigration(enabled: false);
      DatabaseService.setDataRootOverrideForTest(null);
      await root.delete(recursive: true);
    });
    for (final explorer in [false, true]) {
      testWidgets('${explorer ? "Explorer" : "상세"}에서 원문 링크 이동 및 복귀, 쓰기 없음', (
        tester,
      ) async {
        await tester.binding.setSurfaceSize(Size(explorer ? 1600 : 440, 1000));
        addTearDown(() => tester.binding.setSurfaceSize(null));
        await tester.pumpWidget(
          MaterialApp(
            home: explorer
                ? WordExplorerScreen(initialWordId: h2)
                : WordDetailScreen(wordId: h2, initialDisplayItem: item),
          ),
        );
        await expand(tester);
        await follow(tester);
        await waitFor(tester, find.text('H1 · 단어 상세'));
        await tester.pump(const Duration(milliseconds: 450));
        expect(
          tester.widget<WordInfoPanel>(find.byType(WordInfoPanel).last).wordId,
          h1,
        );
        await tester.pageBack();
        await tester.pumpAndSettle();
        // Allow queued graph queries on the SQLite worker to finish.
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 350)),
        );
        await tester.pumpAndSettle();
        expect(original, findsOneWidget);
        await tester.runAsync(() async {
          final db = await DatabaseService.openDatabaseFile();
          expect(
            (await db.rawQuery('SELECT total_changes() AS n')).single['n'],
            changes,
          );
        });
      });
    }
    for (final (key, label, target) in [
      ('G2', '0175', 'H175'),
      ('H2421', '2421', 'H2421'),
    ]) {
      testWidgets('$key 원문 참조 $label 확인', (tester) async {
        final repo = WordRepository();
        final id = (await tester.runAsync(
          () async => (await repo.searchStrongExactMap(key)).single.wordId,
        ))!;
        final detail = (await tester.runAsync(
          () => repo.getWordDetailLikeDisplayItemByIdForDetailScreen(id),
        ))!;
        await tester.pumpWidget(
          MaterialApp(
            home: WordDetailScreen(wordId: id, initialDisplayItem: detail),
          ),
        );
        await tester.scrollUntilVisible(
          heading,
          300,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.ensureVisible(heading);
        await tester.tap(heading);
        final paragraph = find.byWidgetPredicate(
          (w) =>
              w is RichText &&
              w.text
                  .toPlainText(includeSemanticsLabels: false)
                  .contains(
                    key == 'G2' ? 'of Hebrew origin (0175)' : '2331, 2421',
                  ),
        );
        await waitFor(tester, paragraph);
        await tester.pump(const Duration(milliseconds: 350));
        await tester.ensureVisible(paragraph);
        await tester.pump();
        await follow(tester, paragraph: paragraph, label: label);
        await waitFor(
          tester,
          find.text(key == target ? '$target · 현재 단어입니다.' : '$target · 단어 상세'),
        );
      });
    }
    for (final count in [2, 0]) {
      testWidgets('중복·누락 후보 처리 ($count)', (tester) async {
        addTearDown(() async {
          final db = await DatabaseService.openDatabaseFile();
          await db.rawUpdate('UPDATE WORD_TABLE SET 스트롱넘버 = ? WHERE id = ?', [
            'H1',
            h1,
          ]);
          await db.rawUpdate('UPDATE WORD_TABLE SET 스트롱넘버 = ? WHERE id = ?', [
            'H3',
            h3,
          ]);
        });
        await tester.runAsync(() async {
          final db = await DatabaseService.openDatabaseFile();
          await db.rawUpdate('UPDATE WORD_TABLE SET 스트롱넘버 = ? WHERE id = ?', [
            count == 0 ? 'G8000' : 'H1',
            h1,
          ]);
          await db.rawUpdate('UPDATE WORD_TABLE SET 스트롱넘버 = ? WHERE id = ?', [
            count == 2 ? 'H1' : 'H3',
            h3,
          ]);
        });
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: WordInfoPanel(wordId: h2, displayItem: item),
            ),
          ),
        );
        await expand(tester);
        await follow(tester);
        if (count == 2) {
          await waitFor(tester, find.text('H1 · 단어 선택'));
          await tester.pumpAndSettle();
          await tester.tap(find.textContaining(h3));
          await waitFor(tester, find.text('H1 · 단어 상세'));
          expect(
            tester
                .widget<WordInfoPanel>(find.byType(WordInfoPanel).last)
                .wordId,
            h3,
          );
        } else {
          await waitFor(tester, find.textContaining('등록된 단어가 없습니다'));
          expect(original, findsOneWidget);
        }
      });
    }
  });
}
