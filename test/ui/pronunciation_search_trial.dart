import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:reshet_app/data/repositories/word_repository.dart';
import 'package:reshet_app/database/database_service.dart';
import 'package:reshet_app/ui/approval_summary_screen.dart';
import 'package:reshet_app/ui/home_screen.dart';
import 'package:reshet_app/ui/mobile_word_search_screen.dart';
import 'package:reshet_app/ui/word_search_query.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common/sqlite_api.dart';
import 'translation_workspace_test.dart' show until;

// --dart-define=PORTABLE_TRIAL=... 로 종료된 8-3 시험본을 지정한다.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const root = String.fromEnvironment('PORTABLE_TRIAL');
  late Directory dir;
  late Database db;
  late String target;
  const term = 'ben-chayil';
  setUp(() async {
    SharedPreferences.setMockInitialValues({
      'first_run_brand_intro_seen': true,
    });
    final source = File('$root/user_data/reshet_work.db');
    expect(
      Directory(root).isAbsolute && File('$root/reshet.portable').existsSync(),
      isTrue,
    );
    for (final suffix in ['-wal', '-shm', '-journal']) {
      expect(File('${source.path}$suffix').existsSync(), isFalse);
    }
    await DatabaseService.initialize();
    dir = await Directory.systemTemp.createTemp('pronunciation-');
    await source.copy('${dir.path}/reshet_work.db');
    DatabaseService.setDataRootOverrideForTest(dir.path);
    db = await DatabaseService.openDatabaseFile();
    expect(
      await FileSystemEntity.identical(File(db.path).parent.path, dir.path),
      isTrue,
    );
    target =
        (await db.rawQuery(
              'SELECT w.id FROM WORD_TABLE w JOIN word_expression_set e ON e.word_id=w.id WHERE w.스트롱넘버=? AND e.pronunciation=?',
              ['H1134', term],
            )).single['id']
            as String;
  });
  tearDown(() async {
    await DatabaseService.closeDatabase();
    DatabaseService.setDataRootOverrideForTest(null);
    await dir.delete(recursive: true);
  });

  test('기존 순위 뒤 발음 정확·앞부분·부분 일치, 7번째 표현 및 중복 제거', () async {
    const q = 'rx84gprobe';
    String id(int n) => '78123000-4444-4000-8000-00000000000$n';
    for (var i = 1; i <= 7; i++) {
      await db.insert('WORD_TABLE', {'id': id(i), '언어': '테스트'});
      await db.insert('word_meaning_set', {
        'word_id': id(i),
        'seq': 1,
        'meaning': i == 3 ? q : '시험',
      });
      for (var seq = 1; seq <= (i == 5 ? 7 : 1); seq++) {
        final value = switch (i) {
          1 || 4 => q,
          5 => seq == 7 ? q : '$q-s$seq',
          6 => '$q-tail',
          7 => 'pre-$q',
          _ => null,
        };
        await db.insert('word_expression_set', {
          'word_id': id(i),
          'seq': seq,
          'is_representative': seq == 1 ? 1 : 0,
          'spelling': i == 1 ? q : '표기$i-$seq',
          'transliteration': i == 2 ? q : null,
          'pronunciation': value,
          'pronunciation_notation': value == null ? null : 'unknown',
        });
      }
    }
    final repo = WordRepository();
    final hits = await runWordSearchQuery(
      repository: repo,
      query: ' RX84GPROBE ',
    );
    expect(hits.map((e) => e.wordId), [for (var n = 1; n <= 7; n++) id(n)]);
    expect(hits[4].representativeSpelling, '표기5-1');
    expect((await repo.searchWordsMap(q, limit: 4)).map((e) => e.wordId), [
      for (var n = 1; n <= 4; n++) id(n),
    ]);
  });
  test('실제 발음 단서와 번호 검색은 같은 단어를 한 번씩 반환한다', () async {
    for (final q in [term, term.toUpperCase(), 'H1134']) {
      final hits = await runWordSearchQuery(
        repository: WordRepository(),
        query: q,
      );
      expect(hits.single.wordId, target);
    }
  });
  testWidgets('Windows 통합 검색에서 발음으로 대상 선택', (t) async {
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = const Size(1440, 900);
    addTearDown(t.view.resetDevicePixelRatio);
    addTearDown(t.view.resetPhysicalSize);
    await t.pumpWidget(const MaterialApp(home: HomeScreen()));
    final box = find.widgetWithText(TextField, '검색 (표기·음역·발음·의미·스트롱)');
    await until(t, box);
    await t.enterText(box, term);
    await t.tap(find.byTooltip('검색'));
    final result = find.byKey(
      ValueKey('large-screen-transient-search-result-$target'),
    );
    await until(t, result);
    await t.tap(result);
    await until(t, find.byKey(ValueKey('graph-center-node:$target')));
    await t.pumpWidget(const SizedBox.shrink());
    await t.pump();
    var done = false;
    final read = db.rawQuery('SELECT 1').whenComplete(() => done = true);
    for (var i = 0; !done && i < 100; i++) {
      await t.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 40)),
      );
      await t.pump();
    }
    expect(done, isTrue);
    await read;
    await t.pump(const Duration(seconds: 11));
  });
  testWidgets('모바일 검색에서 동일한 발음으로 결과 한 건', (t) async {
    await t.pumpWidget(const MaterialApp(home: MobileWordSearchScreen()));
    await t.enterText(find.byType(TextField), term);
    await t.tap(find.byKey(const Key('mobile-global-search-submit')));
    await until(t, find.byKey(ValueKey('mobile-global-search-result-$target')));
    expect(find.byType(ListTile), findsOneWidget);
    await t.pumpWidget(const SizedBox.shrink());
  });
  testWidgets('승인 현황 검색에서 동일한 발음으로 결과 한 건', (t) async {
    await t.pumpWidget(
      const MaterialApp(home: ApprovalSummaryScreen(initialQuery: term)),
    );
    await until(t, find.text('1개'));
    expect(find.text('H1134'), findsOneWidget);
    await t.pumpWidget(const SizedBox.shrink());
  });
}
