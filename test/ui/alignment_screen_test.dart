import 'dart:io';
import 'package:reshet_app/data/models/alignment.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:reshet_app/data/repositories/alignment_repository.dart';
import 'package:reshet_app/database/database_service.dart';
import 'translation_workspace_test.dart' show open, until, Books;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory dir;
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await DatabaseService.initialize();
    dir = await Directory.systemTemp.createTemp('q3-ui-');
    await File('data/reshet_seed.db').copy('${dir.path}/reshet_work.db');
    DatabaseService.setDataRootOverrideForTest(dir.path);
    final db = await DatabaseService.openDatabaseFile();
    expect(
      await FileSystemEntity.identical(File(db.path).parent.path, dir.path),
      true,
    );
  });
  tearDown(() async {
    final db = await DatabaseService.openDatabaseFile();
    expect(await db.rawQuery('pragma foreign_key_check'), isEmpty);
    expect(
      (await db.rawQuery('pragma integrity_check')).single.values.single,
      'ok',
    );
    await DatabaseService.closeDatabase();
    DatabaseService.setDataRootOverrideForTest(null);
    await dir.delete(recursive: true);
  });
  Future<void> tap(WidgetTester t, Finder target) async {
    await t.ensureVisible(target);
    await t.pumpAndSettle();
    await t.tap(target);
    await t.pump();
    if (find.byType(LinearProgressIndicator).evaluate().isNotEmpty ||
        find.byType(CircularProgressIndicator).evaluate().isNotEmpty) {
      return; // DB 응답은 호출부에서 until을 사용해 실제 시간으로 기다린다.
    }
    await t.pumpAndSettle();
  }

  Future<void> enter(WidgetTester t) async {
    await t.tap(find.byTooltip('장절 대응'));
    await until(t, find.text('대응 등록'));
    await tap(t, find.text('대응 등록'));
  }

  testWidgets('좁은 창에서 편집 취소 시 위치·선택·저장 구조 유지', (t) async {
    final reader = await open(t, size: const Size(390, 680));
    final before = reader.state;
    await enter(t);
    await tap(t, find.text('비교 구간 추가'));
    expect(find.text('구간 선택'), findsOneWidget);
    await t.pageBack();
    await t.pumpAndSettle();
    await t.pageBack();
    await t.pumpAndSettle();
    await t.pageBack();
    await t.pumpAndSettle();
    expect(reader.state, before);
    final count = await t.runAsync(
      () async => (await AlignmentRepository(Books()).load()).stamp.generation,
    );
    expect(count, 0);
  });
  testWidgets('가상 두 판본 구간 선택 · 확정 · 검색 · 사용 중단 · 복구 초안', (t) async {
    final reader = await open(t);
    final before = reader.state;
    await enter(t);
    await tap(t, find.text('비교 구간 추가'));
    await tap(t, find.text('구간 선택'));
    expect(find.text('1. 기준 1 ↔ 비교 1'), findsOneWidget);
    await t.enterText(find.byType(TextField).first, '가상 판단 근거');
    await tap(t, find.widgetWithText(FilledButton, '확정'));
    await until(t, find.text('대응 1건'));
    await t.enterText(find.byType(TextField).first, '가상 판단');
    await t.pumpAndSettle();
    expect(find.text('대응 1건'), findsOneWidget);
    await t.enterText(find.byType(TextField).first, '없는 근거');
    await t.pumpAndSettle();
    expect(find.text('대응 0건'), findsOneWidget);
    await t.enterText(find.byType(TextField).first, '');
    await t.pumpAndSettle();
    await tap(t, find.byType(ExpansionTile).first);
    await tap(t, find.text('사용 중단'));
    await t.enterText(
      find.descendant(
        of: find.byType(AlertDialog),
        matching: find.byType(TextField),
      ),
      '가상 중단',
    );
    await tap(t, find.text('기록'));
    await until(t, find.textContaining('개정 2 · 사용 중단'));
    await tap(t, find.byType(ExpansionTile).first);
    await tap(t, find.text('개정 1 · 확정 · 전체 대응'));
    await tap(t, find.text('초안으로 복구'));
    await t.enterText(
      find.descendant(
        of: find.byType(AlertDialog),
        matching: find.byType(TextField),
      ),
      '가상 복구',
    );
    await tap(t, find.text('기록'));
    await until(t, find.textContaining('개정 3 · 복구 초안'));
    expect(find.textContaining('확정본 없음'), findsOneWidget);
    await t.pageBack();
    await t.pumpAndSettle();
    expect(reader.state, before);
  });
  testWidgets('사용자 확정본 충돌 시 우선 적용 차단·보류와 기존 확정본 유지', (t) async {
    final reader = await open(t);
    final repo = AlignmentRepository(reader.repo);
    final pane = reader.state.panes.first;
    final first = captureSpan(pane.book, 0, 0, 1);
    final other = captureSpan(await reader.repo.load('WEB', 'Gen'), 0, 0, 1);
    await t.runAsync(() async {
      await repo.save(
        await repo.load(),
        null,
        AlignmentData(
          leftEdition: first.id.edition,
          rightEdition: 'WEB',
          kind: AlignmentKind.partial,
          left: [first],
          right: [other],
          edges: [(left: 0, right: 0)],
          reason: '가상 선행 기록',
        ),
        AlignmentAction.confirm,
      );
    });
    await enter(t);
    await tap(t, find.text('비교 구간 추가'));
    await tap(t, find.text('구간 선택'));
    await t.enterText(find.byType(TextField).first, '가상 새 기록');
    await tap(t, find.widgetWithText(FilledButton, '확정'));
    expect(find.text('기존 대응과 겹칩니다'), findsOneWidget);
    expect(find.textContaining('가상 선행 기록'), findsOneWidget);
    expect(find.text('사용자 우선'), findsNothing);
    // 판단을 기다리는 동안 뒤쪽 저장 진행 표시가 계속 움직인다.
    await t.pump(const Duration(milliseconds: 400));
    await t.tap(
      find.descendant(of: find.byType(AlertDialog), matching: find.text('보류')),
    );
    await until(t, find.text('대응 2건'));
    final result = await t.runAsync(repo.load);
    expect(result!.active.single.data.reason, '가상 선행 기록');
    expect(
      result.records.map((h) => h.last.action),
      contains(AlignmentAction.hold),
    );
  });
}
