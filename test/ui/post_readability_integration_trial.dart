// P-6. PORTABLE_TRIAL은 닫힌 Windows 인수 시험 사본의 Portable 절대 경로다.
// 앱 DB를 열기 전 별도 임시 폴더로 복사한다. 실제 사용자 설정에는 쓰지 않는다.
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:reshet_app/data/repositories/occurrence_repository.dart';
import 'package:reshet_app/data/repositories/scripture_repository.dart';
import 'package:reshet_app/data/repositories/word_repository.dart';
import 'package:reshet_app/database/approved_content_sha256.dart';
import 'package:reshet_app/database/database_service.dart';
import 'package:reshet_app/ui/occurrence_screen.dart';
import 'package:reshet_app/ui/reader_controller.dart';
import 'package:reshet_app/ui/reader_address.dart';
import 'package:reshet_app/ui/scripture_screen.dart';
import 'package:reshet_app/ui/strong_number_display.dart';
import 'package:reshet_app/ui/translation_workspace.dart';
import 'package:reshet_app/ui/word_search_query.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'reader_address_trial.dart' show MemoryPosition;
import 'reader_layout_trial.dart' show show, split, pane;
import 'translation_export_test.dart' show repo;
import 'translation_research_test.dart' show tap;
import 'translation_workspace_test.dart' show until, input, field;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const root = String.fromEnvironment('PORTABLE_TRIAL');
  final books = Directory('$root/scripture');
  setUpAll(() async {
    expect(
      Directory(root).isAbsolute && File('$root/reshet.portable').existsSync(),
      isTrue,
    );
    final source = File('$root/user_data/reshet_work.db');
    for (final suffix in ['-wal', '-shm', '-journal']) {
      expect(File('${source.path}$suffix').existsSync(), isFalse);
    }
    final hash = await ApprovedContentSha256.file(source);
    SharedPreferences.setMockInitialValues({});
    await DatabaseService.initialize();
    final temp = await Directory.systemTemp.createTemp('reshet-p6-');
    addTearDown(() async {
      await DatabaseService.closeDatabase();
      DatabaseService.setDataRootOverrideForTest(null);
      await temp.delete(recursive: true);
      expect(await ApprovedContentSha256.file(source), hash);
    });
    final copy = await source.copy('${temp.path}/reshet_work.db');
    DatabaseService.setDataRootOverrideForTest(temp.path);
    final db = await DatabaseService.openDatabaseFile();
    expect(await FileSystemEntity.identical(db.path, copy.path), isTrue);
  });

  for (final (code, short) in [('H0001', 'H1'), ('G0026', 'G26')]) {
    testWidgets('$short 검색과 저장 키 → 전체 용례 → 원문과 복귀', (t) async {
      await t.binding.setSurfaceSize(const Size(1280, 820));
      addTearDown(() => t.binding.setSurfaceSize(null));
      final key = (await t.runAsync(() async {
        final words = WordRepository();
        final a = await runWordSearchQuery(repository: words, query: short);
        final b = await runWordSearchQuery(repository: words, query: code);
        expect(a.single.wordId, b.single.wordId);
        expect(a.single.approvalStatus, b.single.approvalStatus);
        final number = a.single.displayStrongNumber!;
        expect(displayStrong(number), short);
        return occurrenceCode(number);
      }))!;
      expect(key, code);
      await t.pumpWidget(
        MaterialApp(
          home: OccurrenceScreen(
            code: key,
            repository: OccurrenceRepository(books),
          ),
        ),
      );
      final title = find.text('전체 용례 · $short');
      final first = find.byType(ListTile).hitTestable().first;
      await until(t, find.byType(ListTile).hitTestable());
      expect(title, findsOneWidget);
      final row = t.widget<ListTile>(first).key;
      await tap(t, first);
      await until(t, find.text('원문 열기'));
      expect(find.text('문맥과 대조 · $short'), findsOneWidget);
      await tap(t, find.text('원문 열기'));
      await until(t, find.byType(ScriptureScreen));
      final from = t
          .widget<ScriptureScreen>(find.byType(ScriptureScreen))
          .entry!;
      expect(from.status, startsWith('$short ·'));
      expect(from.status, isNot(contains(code)));
      await t.pageBack();
      await until(t, title);
      await t.pumpAndSettle();
      expect(find.text('원문 열기'), findsNothing);
      expect(t.widget<ListTile>(first).key, row);
      expect(t.takeException(), isNull);
      await t.pumpWidget(const SizedBox.shrink());
    });
  }

  test('신약 → 구약 → 미지원 판본 → 신약과 위치 재실행', () async {
    final prefs = MemoryPosition();
    ReaderController fresh() {
      final r = ReaderController(
        ScriptureRepository(books),
        preferences: prefs,
      );
      addTearDown(r.dispose);
      return r;
    }

    final c = fresh();
    await c.start();
    await c.open(0, 'SBL', 'Matt');
    await c.select(0, 4);
    await c.open(1, 'WEB');
    await c.open(2, 'RP');
    await c.open(3, 'LXX');
    ReaderPane at(int i) => c.state.panes[i];
    expect(at(1).current.ref, '1:5');
    expect(at(2).current.ref, '1:5');
    final rp = at(2);
    await c.open(0, 'OSHB', 'Gen');
    await c.select(0, 6);
    expect((at(1).book.code, at(1).current.ref), ('GEN', '1:7'));
    expect(at(2).book, same(rp.book));
    expect(at(2).row, rp.row);
    expect(at(2).addressRows, isEmpty);
    await c.open(0, 'OSHB', 'Ps');
    await c.select(0, at(0).book.find('104', '29'));
    expect((at(1).status, at(1).current.ref), (addressOnlyStatus, '104:29'));
    expect((at(3).status, at(3).current.ref), ('확인됨', '103:29'));
    await c.select(1, at(1).book.find('104', '30'));
    expect(at(3).current.ref, '103:29');
    expect(() => translationSelection(at(0)), throwsA(isA<ReaderError>()));
    await c.open(2, 'RP_var', 'MAT');
    expect(at(1).current.ref, '104:30');
    expect(at(1).addressRows, isEmpty);
    await c.setSync(ReaderSync.verified);
    await c.open(0, 'SBL', 'Matt');
    await c.select(0, 6);
    expect(at(1).book.code, 'PSA');
    await c.setSync(ReaderSync.address);
    expect((at(1).book.code, at(1).current.ref), ('MAT', '1:7'));
    expect(at(2).addressRows, isEmpty);
    expect(at(3).current.ref, '103:29');
    await c.open(2, 'RP');
    expect(at(2).current.ref, '1:7');
    c.tab = 2;
    await c.persist();
    final again = fresh();
    await again.start();
    expect(again.restoreNotice, isNull);
    expect(again.tab, 2);
    expect(again.state.mode, ReaderSync.address);
    expect(again.state.active, 0);
    for (final (i, p) in again.state.panes.indexed) {
      expect(
        (p.book.edition, p.book.code, p.current.ref, p.current.occurrence),
        (
          at(i).book.edition,
          at(i).book.code,
          at(i).current.ref,
          at(i).current.occurrence,
        ),
      );
      expect(p.addressRows, at(i).addressRows);
      expect(p.marks, at(i).marks);
    }
    expect(again.state.panes, hasLength(4));
  });

  testWidgets('기존 가상 문단과 근거를 유지하며 네 창 전환·축소·채택 원전 복귀', (t) async {
    await t.binding.setSurfaceSize(const Size(2120, 1030));
    addTearDown(() => t.binding.setSurfaceSize(null));
    final before = (await t.runAsync(
      () async => repo.load((await repo.units()).single),
    ))!;
    expect(
      (before.head, before.confirmed, before.text.evidence.length),
      (16, 10, 3),
    );
    await t.pumpWidget(
      MaterialApp(
        home: ScriptureScreen(repository: ScriptureRepository(books)),
      ),
    );
    await until(t, find.byTooltip('자료 정보'));
    await tap(t, find.byTooltip('내 번역'));
    await until(t, find.text(before.text.body));
    await tap(t, find.text(before.text.body));
    await until(t, field);
    final c = t
        .widget<TranslationWorkspace>(find.byType(TranslationWorkspace))
        .reader;
    Future<void> adopted() async {
      await tap(t, find.byTooltip('채택 원문으로 이동'));
      await until(
        t,
        find.byWidgetPredicate(
          (w) =>
              w is TranslationWorkspace &&
              w.reader.state.panes.first.book.edition == 'RP' &&
              w.reader.state.panes.first.book.code == 'MAT',
        ),
      );
      await t.pumpAndSettle();
    }

    await adopted();
    final marks = c.state.panes.first.marks;
    expect(marks, isNotEmpty);
    final label = find.textContaining('채택 원전 · RP');
    final original = t.widget<Text>(label).data;
    await t.runAsync(() async {
      await c.open(1, 'WEB');
      await c.open(2, 'SBL');
      await c.open(3, 'LXX');
    });
    await t.pumpAndSettle();
    await split(t, 4);
    expect(find.byTooltip('자료 정보'), findsNWidgets(4));
    await t.runAsync(() async {
      await c.open(0, 'OSHB', 'Gen');
      await c.select(0, 4);
    });
    await t.pumpAndSettle();
    expect(c.state.panes[1].book.code, 'GEN');
    await show(t, 1);
    await t.binding.setSurfaceSize(const Size(720, 760));
    await t.pumpAndSettle();
    expect(pane(1), findsOneWidget);
    expect(pane(0), findsNothing);
    expect(input(t).text, before.text.body);
    await t.binding.setSurfaceSize(const Size(2120, 1030));
    await t.pumpAndSettle();
    expect(find.byTooltip('자료 정보'), findsNWidgets(4));
    expect(t.widget<Text>(label).data, original);
    await adopted();
    expect(c.state.panes.first.marks, marks);
    expect(c.state.panes[1].book.code, 'MAT');
    expect(input(t).text, before.text.body);
    expect(find.text('번역 근거 · 3'), findsOneWidget);
    await t.pumpWidget(const SizedBox.shrink());
    final after = (await t.runAsync(() => repo.load(before.unit)))!;
    expect(
      (after.head, after.confirmed, after.generation),
      (before.head, before.confirmed, before.generation),
    );
    expect(after.text.body, before.text.body);
    expect(after.text.evidence.length, 3);
    expect(t.takeException(), isNull);
  });
}
