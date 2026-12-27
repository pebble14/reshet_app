import 'dart:io';
import 'package:flutter/services.dart';
import 'package:reshet_app/ui/scripture_screen.dart';
import 'package:reshet_app/data/repositories/scripture_repository.dart';
import 'reader_word_trial.dart' show FakeWords;
import 'package:reshet_app/ui/reader_word_sheet.dart';
import 'package:flutter/material.dart';
import 'package:reshet_app/ui/word_info_panel.dart';
import 'package:reshet_app/domain/word/word_detail_like_display_item.dart';
import 'package:reshet_app/ui/occurrence_screen.dart';
import 'package:reshet_app/ui/occurrence_controller.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:reshet_app/data/repositories/occurrence_repository.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:reshet_app/database/approved_content_sha256.dart';

final root = Directory('build/reader_trial_v3/scripture');
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  sqfliteFfiInit();
  final repo = OccurrenceRepository(root);
  setUpAll(() async {
    final watch = Stopwatch()..start();
    await repo.open();
    debugPrint('색인 시작 ${watch.elapsedMilliseconds}ms');
  });
  tearDownAll(repo.close);
  Future<OccurrencePage> page(
    String code, {
    String? book,
    String? form,
    String? edition,
    Occurrence? after,
  }) => repo.page(code, (
    profile: edition ?? (code.startsWith('H') ? 'OSHB' : 'TAGNT'),
    book: book,
    form: form,
  ), after: after);
  test('자료 정보 · v2와 v3의 형식, 변환 규칙 및 분석 해시 분리', () async {
    for (final schema in [2, 3]) {
      final books = ScriptureRepository(
        Directory('build/reader_trial_v$schema/scripture'),
      );
      await books.open();
      for (final edition in readingNames.keys) {
        final b = await books.load(edition);
        expect(b.schema, schema);
        expect(b.sourceInfo, contains('Reshet 읽기 형식 $schema'));
        expect(b.sourceInfo, contains('원자료 SHA-256\n${b.version}'));
        if (edition.startsWith('TAG')) {
          expect(b.sourceInfo, isNot(contains('분석 원본 SHA-256')));
          if (schema == 3) expect(b.analysisInfo, '변환 규칙 버전 · tagnt-v3');
        }
        if (edition == 'RP') {
          expect(
            b.analysisInfo,
            matches(RegExp(r'^분석 원본 SHA-256\n[a-f0-9]{64}$')),
          );
        }
      }
    }
  });
  test('기준 출현 수와 절 수', () async {
    for (final (code, n, v) in [
      ('H2416', 503, 450),
      ('H5315', 757, 683),
      ('H7307', 378, 348),
      ('G5590', 103, 93),
      ('G4151', 379, 344),
      ('G2222', 135, 127),
    ]) {
      final result = await page(code);
      expect((result.hits, result.verses), (n, v));
      expect(result.rows.length, 50);
      await repo.contextFor(code, result.rows.first);
    }
  });
  test('기록형과 낭독형 보존 및 같은 절 반복', () async {
    final result = await page('H5315', book: 'Jer');
    final pair = result.rows.where((v) => v.address == '2:24').toList();
    expect(pair.map((h) => h.reading), ['기록형', '낭독형']);
    expect(pair.first.token, pair.last.token);
    for (final hit in pair) {
      await repo.contextFor('H5315', hit);
    }
    final all = <Occurrence>[];
    while (all.length < 757) {
      final result = await page('H5315', after: all.lastOrNull);
      expect(result.rows, isNotEmpty);
      all.addAll(result.rows);
    }
    expect(all.length, 757);
    expect(all.map((h) => h.origin).toSet().length, 757);
    final groups = <String, List<Occurrence>>{};
    for (final hit in all) {
      groups.putIfAbsent('${hit.book} ${hit.address}', () => []).add(hit);
    }
    expect(groups.length, 683);
    expect(groups.values.where((x) => x.length > 1).length, 62);
    final repeated = groups.values.firstWhere(
      (x) =>
          x.map((h) => h.token).toSet().length > 1 &&
          x.every((h) => h.token != null),
    );
    final context = await repo.contextFor('H5315', repeated.first);
    expect(context.positions, containsAll(repeated.map((v) => v.token)));
  });
  test('판본·책·형태와 색인 없는 번호', () async {
    final counts = await repo.totals('G5590');
    expect(counts['TAGNT'], 103);
    expect(counts['RP'], 105);
    for (final profile in counts.keys) {
      final filter = await repo.filters('G5590', profile);
      final result = await page(
        'G5590',
        edition: profile,
        book: filter.keys.first,
        form: filter.values.first.first,
      );
      expect(result.rows, isNotEmpty);
      for (final v in result.rows) {
        expect(v.book, filter.keys.first);
        expect(v.forms, filter.values.first.first);
      }
    }
    expect((await page('H1721')).hits, greaterThan(0));
    expect(occurrenceCode('G6063'), isNull);
    expect(occurrenceCode('G2424G'), isNull);
    expect(occurrenceCode('g976'), 'G0976');
  });
  test('진입 판본 유지, 필터와 이어 읽기 및 초기화', () async {
    final controller = OccurrenceController(
      OccurrenceRepository(root),
      'G5590',
    );
    addTearDown(controller.dispose);
    await controller.start('RP');
    expect(controller.filter.profile, 'RP');
    expect(controller.hits, 105);
    await controller.select(more: true);
    expect(controller.rows.length, 100);
    expect(controller.verses, 95);
    final hit = controller.rows.first;
    final form = controller.options[hit.book]!.first;
    await controller.select(book: hit.book, form: form);
    expect(
      controller.rows.every(
        (item) => item.book == hit.book && item.forms == form,
      ),
      isTrue,
    );
    expect(controller.hits, greaterThan(0));
    await controller.select(profile: 'TAGNT');
    expect(controller.filter.book, isNull);
    expect(controller.filter.form, isNull);
    expect(controller.hits, 103);
  });
  test('대량 용례 이어 읽기', () async {
    final w = Stopwatch()..start();
    final first = await page('G3588', edition: 'RP');
    final elapsed = w.elapsedMilliseconds;
    final next = await page('G3588', edition: 'RP', after: first.rows.last);
    debugPrint(
      '대량 첫 페이지 ${elapsed}ms, 다음 ${w.elapsedMilliseconds - elapsed}ms',
    );
    expect(first.hits, 20287);
    expect(
      {...first.rows, ...next.rows}.map((h) => h.origin).toSet().length,
      100,
    );
  });
  test('미설치·손상·버전·원문 불일치 보호', () async {
    final dir = await Directory.systemTemp.createTemp('occurrence-');
    addTearDown(() => dir.delete(recursive: true));
    Future<void> rejects(String message) async {
      final copy = OccurrenceRepository(dir);
      await expectLater(
        copy.open(),
        throwsA(
          isA<OccurrenceError>().having(
            (e) => e.message,
            '안내',
            contains(message),
          ),
        ),
      );
    }

    await rejects('미설치');
    final f = File('${dir.path}/occurrences.sqlite');
    final checksum = File('${f.path}.sha256');
    await f.writeAsString('damaged');
    await checksum.writeAsString('bad');
    await rejects('손상');
    await f.delete();
    final db = await databaseFactoryFfi.openDatabase(f.path);
    await db.execute('CREATE TABLE metadata(key TEXT,value TEXT)');
    await db.close();
    await checksum.writeAsString(await ApprovedContentSha256.file(f));
    await rejects('버전');
    final other = await databaseFactoryFfi.openDatabase(f.path);
    await other.execute('PRAGMA user_version=1');
    await other.execute(
      "INSERT INTO metadata VALUES ('generator','occurrences-v1'),('reader_schema','3'),('catalog_sha256','bad')",
    );
    await other.close();
    await checksum.writeAsString(await ApprovedContentSha256.file(f));
    await rejects('원문과');
  });
  test('복수 번호의 형태와 낭독형 절 단위, 미확인 어순', () async {
    final r = await page('G4412', edition: 'RP', book: '2TI');
    expect(r.rows.singleWhere((h) => h.address == '2:6').forms, 'ADV-S');
    expect(
      (await page('G4412', edition: 'RP', book: '2TI', form: 'A-ASN-S')).rows,
      isEmpty,
    );
    final loose = (await page(
      'H0413',
      book: 'Ruth',
    )).rows.firstWhere((h) => h.token == null);
    expect((await repo.contextFor('H0413', loose)).positions, isEmpty);
    final unresolved = (await page('G0003', edition: 'TAG_Byz')).rows.first;
    expect(unresolved.alignment, 'source');
    expect((await page('G2717')).hits, 0);
  });
  test('시편 장절 대조 · 미확인 같은 주소와 TAGNT 원참조', () async {
    final c = OccurrenceController(repo, 'H0354');
    final ps = (await page(
      'H0354',
      book: 'Ps',
    )).rows.firstWhere((h) => h.address == '42:2');
    final ctx = await repo.contextFor('H0354', ps);
    final lxx = await c.compare(ctx, ps, 'LXX');
    expect(lxx.current.ref, '41:2');
    expect(lxx.marks, isNotEmpty);
    final gen = (await page('H5315', book: 'Gen')).rows.first;
    final web = await c.compare(
      await repo.contextFor('H5315', gen),
      gen,
      'WEB',
    );
    expect(web.status, '같은 주소 · 대응 미확인');
    expect(web.marks, isEmpty);
    final tag = (await page('G0976')).rows.first;
    final byz = await c.compare(
      await repo.contextFor('G0976', tag),
      tag,
      'TAG_Byz',
    );
    expect(byz.current.references[byz.marks.single.start], tag.ref);
  });

  Future<void> wait(WidgetTester t, Finder finder) async {
    for (int i = 0; i < 120; i++) {
      await t.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 35)),
      );
      await t.pump(const Duration(milliseconds: 100));
      if (finder.evaluate().isNotEmpty) return;
    }
    expect(finder, findsWidgets);
  }

  testWidgets('원문 단어 정보에서 미등록 번호도 선택한 판본으로 진입', (t) async {
    final book = (await t.runAsync(() => repo.scripture.load('RP', 'MAT')))!;
    await t.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ReaderWordSheet(
            book: book,
            row: 0,
            position: 0,
            repository: FakeWords(),
          ),
        ),
      ),
    );
    await wait(t, find.text('DB 미등록'));
    await t.tap(find.text('전체 용례'));
    await wait(t, find.byType(OccurrenceScreen));
    final page = t.widget<OccurrenceScreen>(find.byType(OccurrenceScreen));
    expect(page.edition, 'RP');
    expect(page.code, 'G0976');
    await wait(t, find.textContaining('용례 색인 미설치'));
    await t.pageBack();
    await t.pumpAndSettle();
    expect(find.text('DB 미등록'), findsOneWidget);
  });
  testWidgets('좁은 화면 · 상세 진입 버튼과 미설치 안내 후 복귀', (t) async {
    await t.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: WordInfoPanel(
            displayItem: WordDetailLikeDisplayItem(
              displayStrongNumber: 'H5315',
            ),
          ),
        ),
      ),
    );
    await t.tap(find.text('전체 용례'));
    await wait(t, find.textContaining('용례 색인 미설치'));
    await t.pageBack();
    await t.pumpAndSettle();
    expect(find.text('전체 용례'), findsOneWidget);
    expect(t.takeException(), isNull);
  });
  testWidgets('실제 조회 화면 · 문맥 선택과 대조, 필터와 판본 전환', (t) async {
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = const Size(1260, 850);
    addTearDown(t.view.resetDevicePixelRatio);
    addTearDown(t.view.resetPhysicalSize);
    await t.pumpWidget(
      MaterialApp(
        home: OccurrenceScreen(
          code: 'G5590',
          repository: OccurrenceRepository(root),
        ),
      ),
    );
    await wait(t, find.text('출현 103회 · 93절'));
    await t.tap(find.byType(ListTile).first);
    await wait(t, find.byKey(const ValueKey('selected-token')));
    await t.tap(find.byKey(const ValueKey('compare')));
    await t.pumpAndSettle();
    await t.tap(find.textContaining('WEB · 영어').last);
    await wait(t, find.text('같은 장절 직접 보기'));
    await t.ensureVisible(find.text('같은 장절 직접 보기'));
    await t.pumpAndSettle();
    await t.tap(find.text('같은 장절 직접 보기'));
    await t.pumpAndSettle();
    expect(find.text('WEB · 영어 · 마태복음'), findsOneWidget);
    await t.tap(find.text('닫기'));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const ValueKey('책')));
    await t.pumpAndSettle();
    await t.tap(find.text('마태복음').last);
    await wait(t, find.byType(ListTile));
    await t.pumpAndSettle();
    expect(find.text('출현 103회 · 93절'), findsNothing);
    await t.tap(find.byTooltip('필터 초기화'));
    await wait(t, find.text('출현 103회 · 93절'));
    t.view.physicalSize = const Size(420, 700);
    await t.pumpAndSettle();
    await t.tap(find.textContaining('RP 2018').first);
    await wait(t, find.text('출현 105회 · 95절'));
    expect(t.takeException(), isNull);
    await t.pumpWidget(const SizedBox.shrink());
    await t.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 100)),
    );
  });
  test('출현 근거에 자료별 출처와 위치를 담고 문맥과 개인 자료는 제외한다', () async {
    for (final (profile, code) in [
      ('OSHB', 'H5315'),
      ('TAGNT', 'G5590'),
      ('TAG_SBL', 'G5590'),
      ('TAG_Byz', 'G0003'),
      ('RP', 'G4412'),
    ]) {
      final hit = (await page(code, edition: profile)).rows.first;
      final src = await repo.contextFor(code, hit);
      final ctrl = OccurrenceController(repo, code);
      final text = ctrl.evidence(src, hit);
      for (final required in [
        code,
        hit.ref,
        hit.forms,
        src.book.version,
        src.book.source,
        hit.address,
        '읽기 형식 3',
      ]) {
        expect(text, contains(required));
      }
      expect(text, contains(profile == 'RP' ? 'CC0' : 'CC BY 4.0'));
      expect(text, isNot(contains(src.book.rows[src.row].units.join(' '))));
      expect(text, isNot(contains('reshet_work')));
      if (profile.startsWith('TAG')) {
        expect(text, contains('변환 규칙 버전 · tagnt-v3'));
        expect(text, contains('원자료 파일 행'));
      }
      if (hit.alignment == 'source') expect(text, contains('판본 어순 미확인'));
      if (profile == 'RP') expect(text, contains(src.book.parsing));
    }
  });
  test('절 단위 낭독형 및 같은 위치의 서로 다른 원행', () async {
    final loose = (await page(
      'H0413',
      book: 'Ruth',
    )).rows.firstWhere((h) => h.token == null);
    final src = await repo.contextFor('H0413', loose);
    final ctrl = OccurrenceController(repo, 'H0413');
    expect(ctrl.entryFor(src, loose).marks, isEmpty);
    expect(ctrl.evidence(src, loose), contains('절 단위 · 단어 위치 미확인'));
    expect(ctrl.evidence(src, loose), isNot(contains('화면 위치')));
    final pair = (await page(
      'H5315',
      book: 'Jer',
    )).rows.where((h) => h.address == '2:24').toList();
    expect(pair[0].rawPosition, isNot(pair[1].rawPosition));
    for (final h in pair) {
      final ctx = await repo.contextFor('H5315', h);
      final c = OccurrenceController(repo, 'H5315');
      expect(c.entryFor(ctx, h).marks.single.start, h.token);
      expect(c.evidence(ctx, h), contains('읽기 · ${h.reading}'));
    }
  });
  testWidgets('근거 미리보기·복사 실패와 재시도, 원문 이동 후 필터와 스크롤 복귀', (t) async {
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = const Size(1140, 820);
    addTearDown(t.view.resetDevicePixelRatio);
    addTearDown(t.view.resetPhysicalSize);
    final sent = <String>[];
    bool deny = true;
    final messenger = t.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.setData') {
        if (deny) throw PlatformException(code: 'blocked');
        sent.add(call.arguments['text'] as String);
      }
      return null;
    });
    addTearDown(
      () => messenger.setMockMethodCallHandler(SystemChannels.platform, null),
    );
    await t.pumpWidget(
      MaterialApp(
        home: OccurrenceScreen(
          code: 'H5315',
          repository: OccurrenceRepository(root),
        ),
      ),
    );
    await wait(t, find.text('출현 757회 · 683절'));
    await t.tap(find.byKey(const ValueKey('책')));
    await t.pumpAndSettle();
    await t.tap(find.text('창세기').last);
    await wait(t, find.byType(ListTile));
    await t.pumpAndSettle();
    final list = find.byType(ListView);
    await t.drag(list, const Offset(0, -450));
    await t.pumpAndSettle();
    double offset() => t
        .state<ScrollableState>(
          find.descendant(of: list, matching: find.byType(Scrollable)).first,
        )
        .position
        .pixels;
    final before = offset();
    expect(before, greaterThan(0));
    final tile = find.byType(ListTile).hitTestable().at(1);
    final key = t.widget<ListTile>(tile).key;
    await t.tap(tile);
    await wait(t, find.text('근거 복사'));
    await t.pumpAndSettle();
    await t.tap(find.text('근거 복사'));
    await t.pumpAndSettle();
    expect(sent, isEmpty);
    final preview = t.widget<Text>(find.textContaining('Reshet 용례 근거')).data!;
    await t.tap(find.text('클립보드에 복사'));
    await t.pumpAndSettle();
    expect(find.textContaining('복사하지 못했습니다'), findsOneWidget);
    deny = false;
    await t.tap(find.text('클립보드에 복사'));
    await t.pumpAndSettle();
    expect(sent, [preview]);
    await t.tap(find.text('닫기').last);
    await t.pumpAndSettle();
    await t.tap(find.text('원문 열기'));
    await t.pumpAndSettle();
    final pane = t.widget<ScriptureScreen>(find.byType(ScriptureScreen)).entry!;
    expect(pane.book.code, 'Gen');
    expect(preview, contains('화면 위치 · ${pane.marks.single.start + 1}번째'));
    expect(preview, contains(pane.current.ref));
    expect(
      find
          .byKey(ValueKey('token-0-${pane.row}-${pane.marks.single.start}'))
          .hitTestable(),
      findsOneWidget,
    );
    await t.tap(find.byTooltip('다음 절'));
    await t.pumpAndSettle();
    await t.pageBack();
    await t.pumpAndSettle();
    expect(find.text('창세기'), findsWidgets);
    expect(offset(), closeTo(before, 0.1));
    expect(t.widget<ListTile>(tile).key, key);
    expect(find.text('원문 열기'), findsNothing);
    expect(sent, [preview]);
    await t.pumpWidget(const SizedBox.shrink());
    await t.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 100)),
    );
  });
}
