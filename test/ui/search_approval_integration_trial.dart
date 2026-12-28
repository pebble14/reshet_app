import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:reshet_app/data/repositories/word_repository.dart';
import 'package:reshet_app/data/repositories/research_approval_repository.dart';
import 'package:reshet_app/database/approved_content_sha256.dart';
import 'package:reshet_app/database/database_service.dart';
import 'package:reshet_app/domain/word/meaning_approval.dart';
import 'package:reshet_app/ui/approval_summary_screen.dart';
import 'package:reshet_app/ui/word_detail_screen.dart';
import 'package:reshet_app/ui/word_graph_screen.dart';
import 'package:reshet_app/ui/word_search_query.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common/sqlite_api.dart';
import 'translation_workspace_test.dart' show until;

// 8-3 시험본을 종료한 뒤 --dart-define=PORTABLE_TRIAL=... 로 지정한다.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const root = String.fromEnvironment('PORTABLE_TRIAL');
  late Database db;
  late Directory temp;
  late Map<String, String> before;
  const approvals = ResearchApprovalRepository();

  Future<Map<String, String>> snapshot() async {
    final result = <String, String>{};
    final tables = await db.rawQuery(
      "SELECT name FROM sqlite_master WHERE type='table' AND (name GLOB 'RESEARCH_*' OR name GLOB 'TRANSLATION_*' OR name IN ('CHANGE_HISTORY','WORD_RELATION','WORD_TABLE','word_expression_set','word_meaning_set'))",
    );
    for (final table in tables) {
      final name = table['name'] as String;
      final rows = await db.query(name, orderBy: 'rowid');
      result[name] = ApprovedContentSha256.bytes(utf8.encode(jsonEncode(rows)));
    }
    expect(result.length, 16);
    return result;
  }

  setUpAll(() async {
    final source = File('$root/user_data/reshet_work.db');
    expect(
      Directory(root).isAbsolute && File('$root/reshet.portable').existsSync(),
      isTrue,
    );
    for (final suffix in ['-wal', '-shm', '-journal']) {
      expect(File('${source.path}$suffix').existsSync(), isFalse);
    }
    await DatabaseService.initialize();
    temp = await Directory.systemTemp.createTemp('reshet84-');
    await source.copy('${temp.path}/reshet_work.db');
    DatabaseService.setDataRootOverrideForTest(temp.path);
    db = await DatabaseService.openDatabaseFile();
    expect(
      await FileSystemEntity.identical(File(db.path).parent.path, temp.path),
      isTrue,
    );
    before = await snapshot();
  });
  setUp(() => SharedPreferences.setMockInitialValues({}));
  tearDownAll(() async {
    try {
      expect(await snapshot(), before);
      expect(
        (await db.rawQuery('PRAGMA integrity_check')).single.values.single,
        'ok',
      );
      expect(await db.rawQuery('PRAGMA foreign_key_check'), isEmpty);
    } finally {
      await DatabaseService.closeDatabase();
      DatabaseService.setDataRootOverrideForTest(null);
      await temp.delete(recursive: true);
    }
  });

  for (final column in [
    'spelling',
    'transliteration',
    'pronunciation',
    'meaning',
  ]) {
    test('저장 필드별 단독 검색 · $column', () async {
      final words = WordRepository();
      final table = column == 'meaning'
          ? 'word_meaning_set'
          : 'word_expression_set';
      final terms = await db.rawQuery(
        "SELECT word_id,$column AS term FROM $table WHERE length(trim($column)) BETWEEN 5 AND 16 AND $column NOT LIKE '% %' AND $column NOT GLOB '*[%_]*' ${column == 'meaning' ? "AND meaning GLOB '*[가-힣]*'" : ''} GROUP BY $column HAVING count(*)=1 ORDER BY word_id LIMIT 1",
      );
      final row = terms.single;
      final hits = await runWordSearchQuery(
        repository: words,
        query: row['term'] as String,
      );
      final filterHits = await runWordSearchQuery(
        repository: words,
        query: row['term'] as String,
        includeApprovals: false,
        limit: 16000,
      );
      expect(
        (
          hits.any((r) => r.wordId == row['word_id']),
          filterHits.any((r) => r.wordId == row['word_id']),
        ),
        (true, true),
        reason: column,
      );
    });
  }
  test('Strong 정확 검색·복수 결과·결과 없음', () async {
    final words = WordRepository();
    final exact = await runWordSearchQuery(repository: words, query: 'H2416');
    expect(exact, hasLength(1));
    expect(
      (await approvals.read(exact.single.wordId))!.status,
      MeaningStatus.approved,
    );
    expect(
      await runWordSearchQuery(repository: words, query: '아담'),
      hasLength(greaterThan(1)),
    );
    expect(
      await runWordSearchQuery(repository: words, query: 'zzzz84없는검색결과'),
      isEmpty,
    );
  });

  test('전체 관계 양끝·유형·방향과 현재 승인 및 삭제 이력의 분리', () async {
    final data = (await approvals.summary())!;
    final byId = {for (final r in data.current) r.value.id: r};
    final rows = await db.query('WORD_RELATION');
    expect(byId.length, rows.length);
    expect(data.current.length, 14320);
    for (final row in rows) {
      final v = byId[row['id']]!.value;
      expect(
        (v.a, v.b, v.direction, v.type),
        (
          row['word_id_1'],
          row['word_id_2'],
          row['direction_code'],
          row['relation_type'],
        ),
      );
    }
    expect(
      data.strong.where((w) => w.status == MeaningStatus.approved).length,
      1510,
    );
    expect(data.other.length, 846);
    expect(data.current.where((r) => r.approved).length, 1460);
    expect(data.deleted.length, 19);
    expect(data.ordinary.length, 72);
    expect(data.candidates, isEmpty);
    expect(data.deleted.any((r) => byId.containsKey(r.value.id)), isFalse);
  });

  testWidgets('연결이 없는 단어도 그래프 중심으로 열린다', (t) async {
    final id = await t.runAsync(
      () async =>
          (await db.rawQuery(
                'SELECT id FROM WORD_TABLE WHERE id NOT IN (SELECT word_id_1 FROM WORD_RELATION UNION SELECT word_id_2 FROM WORD_RELATION) ORDER BY id LIMIT 1',
              )).single['id']
              as String,
    );
    await t.pumpWidget(MaterialApp(home: WordGraphScreen(centerWordId: id!)));
    await until(t, find.byKey(ValueKey('graph-center-node:$id')));
    await t.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('승인 검색·상태 필터·상세 복귀와 관계 판단 기록 연속 열람', (t) async {
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = const Size(1300, 1300);
    addTearDown(t.view.resetDevicePixelRatio);
    addTearDown(t.view.resetPhysicalSize);
    await t.pumpWidget(const MaterialApp(home: ApprovalSummaryScreen()));
    Future<void> tap(String label) async {
      final f = find.text(label);
      await until(t, f);
      await t.ensureVisible(f.first);
      await t.tap(f.first);
      await t.pump();
      await t.pump(const Duration(milliseconds: 400));
    }

    await tap('승인 완료  1510');
    await t.enterText(find.byType(TextField), 'H2416');
    await t.testTextInput.receiveAction(TextInputAction.done);
    await until(t, find.text('1개'));
    await t.tap(find.byType(ListTile).first);
    await until(t, find.byType(WordDetailScreen));
    final id = t.widget<WordDetailScreen>(find.byType(WordDetailScreen)).wordId;
    final reference = await t.runAsync(
      () => WordRepository().searchStrongExactMap('H2416'),
    );
    expect(id, reference!.single.wordId);
    await t.pageBack();
    await until(t, find.text('1개'));
    expect(
      t.widget<TextField>(find.byType(TextField)).controller!.text,
      'H2416',
    );
    final filter = find.byType(DropdownButton<MeaningStatus?>);
    await t.tap(filter);
    await t.pumpAndSettle();
    await t.tap(find.text('미승인').last);
    await t.pumpAndSettle();
    expect(find.text('0개'), findsOneWidget);
    await t.tap(filter);
    await t.pumpAndSettle();
    await t.tap(find.text('전체 상태').last);
    await t.pumpAndSettle();
    expect(find.text('1개'), findsOneWidget);
    await t.pageBack();
    await t.pumpAndSettle();
    await tap('승인 완료  1459');
    await until(t, find.text('1459건'));
    await t.pageBack();
    await t.pumpAndSettle();
    for (final (name, n) in [('비생성 결정', 0), ('미생성 후보 보류', 0), ('삭제 승인', 19)]) {
      await tap('$name  $n');
      await until(t, find.text('$name · $n건'));
      await t.pageBack();
      await t.pumpAndSettle();
    }
    await tap('일반 삭제  72');
    await until(t, find.textContaining('일반 삭제 · 관계'));
    await t.pumpWidget(const SizedBox.shrink());
  });
}
