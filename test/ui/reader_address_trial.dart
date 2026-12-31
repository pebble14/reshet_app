// 오프라인 v3 원문 사본을 갖춘 환경에서 실행한다.
// flutter test test/ui/reader_address_trial.dart
import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:reshet_app/data/repositories/reader_preferences.dart';
import 'package:reshet_app/data/repositories/scripture_repository.dart';
import 'package:reshet_app/ui/reader_address.dart';
import 'package:reshet_app/ui/reader_controller.dart';
import 'package:reshet_app/ui/scripture_screen.dart';
import 'package:reshet_app/ui/translation_workspace.dart';

class MemoryPosition implements ReaderPreferences {
  String? value;
  @override
  Future<String?> read() async => value;
  @override
  Future<void> write(String snapshot) async {
    value = snapshot;
  }
}

final folder = Directory(
  const String.fromEnvironment(
    'ADDRESS_BOOKS',
    defaultValue: 'build/reader_trial_v3/scripture',
  ),
);
final repo = ScriptureRepository(folder);

ReaderPane at(ReadingBook b, int i) =>
    ReaderPane(b, i, marks: [ReaderPane(b, i).whole(i)]);

Future<ReaderController> start([ReaderPreferences? prefs]) async {
  final c = ReaderController(repo, preferences: prefs);
  addTearDown(c.dispose);
  await c.start();
  await c.open(0, 'RP', 'MAT');
  await c.select(0, 4);
  await c.open(1, 'WEB');
  return c;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(repo.open);
  test(
    '신약 27권 전수 대조 · 양방향 15906회와 빈 절·각주·없는 주소',
    () async {
      const aliases = {
        'MAR': 'MRK',
        'JOH': 'JHN',
        'JAM': 'JAS',
        '1JO': '1JN',
        '2JO': '2JN',
        '3JO': '3JN',
      };
      final counts = {'RP': 0, 'WEB': 0};
      final exceptions = <String>{};
      expect(repo.books('RP').length, 27);
      for (final code in repo.books('RP')) {
        final rp = await repo.load('RP', code);
        final web = await repo.load('WEB', aliases[code] ?? code);
        for (final (a, b) in [(rp, web), (web, rp)]) {
          final original = ReaderPane(b, 2);
          for (final (i, v) in a.rows.indexed) {
            final p = await syncedPane(
              repo,
              at(a, i),
              original,
              ReaderSync.address,
            );
            final current = p.current;
            final ref = '$code.${v.chapter}.${v.verse}';
            if (v.units.isEmpty) {
              exceptions.add('${a.edition}.$ref');
              if (ref == 'ROM.16.25') {
                expect(a.edition, 'WEB');
                expect(p.row, original.row);
                expect(p.status, contains('해당 장절 없음'));
                expect(p.addressRows, isEmpty);
                expect(v.status, '각주만 있음');
                continue;
              }
              expect(v.status, a.edition == 'WEB' ? '각주만 있음' : '빈 절');
              expect(current.status, b.edition == 'WEB' ? '각주만 있음' : '빈 절');
            } else {
              counts[a.edition] = counts[a.edition]! + 1;
              if (current.units.isEmpty) fail('본문 누락 $ref');
            }
            if (p.book.code != b.code ||
                p.book.edition != b.edition ||
                current.ref != v.ref ||
                current.occurrence != 1) {
              fail('다른 주소 $ref');
            }
            if (ref == '2CO.13.14') {
              expect(p.status, '확인됨');
              expect(p.marks, isNotEmpty);
              expect(p.addressRows, isEmpty);
            } else if (p.status != addressOnlyStatus ||
                p.marks.isNotEmpty ||
                p.addressRows.length != 1 ||
                !p.addressRows.contains(p.row)) {
              fail('위치 및 선택 상태 오류 $ref ${p.status}');
            }
          }
        }
      }
      expect(counts, {'RP': 7953, 'WEB': 7953});
      expect(exceptions, {
        for (final e in ['RP', 'WEB'])
          for (final name in ['LUK.17.36', 'ACT.8.37', 'ACT.15.34', 'ACT.24.7'])
            '$e.$name',
        'WEB.ROM.16.25',
      });
    },
    timeout: const Timeout(Duration(minutes: 3)),
  );

  test('판본 추가·양방향·단어·직접 선택·번역 보호·장 이동', () async {
    final c = await start();
    expect(c.state.mode, ReaderSync.address);
    expect(c.state.panes.last.current.ref, '1:5');
    expect(c.state.panes.last.marks, isEmpty);
    await c.select(0, 6, start: 0, end: 1);
    expect(c.state.panes.last.current.ref, '1:7');
    expect(c.state.panes.last.marks, isEmpty);
    expect(translationSelection(c.state.panes.first).single.end, 1);
    await c.select(1, 5);
    expect(c.state.panes.first.current.ref, '1:6');
    expect(
      () => translationSelection(c.state.panes.first),
      throwsA(isA<ReaderError>()),
    );
    await c.select(0, 5);
    expect(translationSelection(c.state.panes.first).single.verse, '6');
    final first = c.state.panes.first.book.find('2', '1');
    await c.select(0, first);
    expect(c.state.panes.last.current.ref, '2:1');
    await c.step(1, -1);
    expect(c.state.panes.first.current.ref, c.state.panes.last.current.ref);
    await c.open(1, 'WEB', 'JHN');
    expect(c.state.panes.first.book.code, 'JOH');
    await c.step(0, 1);
    expect(c.state.panes.last.current.ref, '1:2');
  });

  test('세 방식·독립 이동·범위·복귀·비교판 교체와 늦은 요청', () async {
    final c = await start();
    await c.setSync(ReaderSync.verified);
    await c.select(0, 9);
    expect(c.state.panes.last.current.ref, '1:5');
    expect(c.state.panes.last.status, '대응 미확인');
    await c.setSync(ReaderSync.off);
    await c.select(1, 4);
    expect(c.state.panes.first.current.ref, '1:10');
    await c.setSync(ReaderSync.address);
    expect(c.state.panes.first.current.ref, '1:5');
    await c.chooseRange(0, 2, 5, append: false);
    final before = c.state;
    expect(before.panes.last.addressRows, {2, 3, 4, 5});
    c.focusAddress(1, 4);
    expect(c.state.active, 0);
    expect(c.state.panes.last.current.ref, '1:5');
    c.back();
    expect(c.state, before);
    await c.open(2, 'SBL', 'Matt');
    await c.select(0, 7);
    expect(c.state.panes.last.addressRows, {7});
    expect(c.state.panes.last.current.ref, '1:8');
    expect(c.state.panes.last.marks, isEmpty);
    await c.open(2, 'RP_var', 'MAT');
    await c.select(0, 7);
    expect(c.state.panes.last.addressRows, isEmpty);
    expect(c.state.panes.last.current.ref, '1:1');
    await c.open(2, 'WEB');
    expect(c.state.panes.last.current.ref, '1:8');
    expect(c.state.panes.first.marks.single.row, 7);
    await Future.wait([c.open(0, 'RP', 'JAM'), c.open(0, 'RP', 'MAR')]);
    expect(c.state.panes.first.book.code, 'MAR');
    expect(c.state.panes.last.book.code, 'MRK');
  });

  test('대응 후보와 부분 대응은 유지하고 지원하지 않는 조합은 이동하지 않는다', () async {
    final c = await start();
    await c.open(0, 'RP', '2CO');
    final i = c.state.panes.first.book.find('13', '14');
    await c.select(0, i, start: 0, end: 1);
    expect(c.state.panes.last.status, contains('후보'));
    expect(c.state.panes.last.addressRows, isEmpty);
    await c.chooseRange(0, i - 1, i, append: false);
    expect(c.state.panes.last.status, '부분 대응');
    expect(c.state.panes.last.marks, isNotEmpty);
    await c.open(0, 'RP_var', 'MAT');
    expect(c.state.panes.last.addressRows, isEmpty);
    expect(c.state.panes.last.current.ref, '13:14');
    await c.open(0, 'OSHB', 'Gen');
    final target = c.state.panes.last;
    expect(target.book.edition, 'WEB');
    expect(target.book.code, 'GEN');
    expect(target.current.ref, '1:1');
    expect(target.status, addressOnlyStatus);
    expect(target.addressRows, {0});
    expect(target.marks, isEmpty);
  });

  test('버전 변경과 중복 주소는 자동 이동을 보류한다', () async {
    final b = await repo.load('RP', 'MAT');
    final old = ReaderPane(await repo.load('WEB', 'MAT'), 4);
    for (final (version, rows) in [
      ('changed', b.rows),
      (b.version, [b.rows.first, ...b.rows]),
    ]) {
      final fake = ReadingBook(
        b.edition,
        b.code,
        version,
        b.source,
        rows,
        b.parsing,
        b.schema,
      );
      final p = await syncedPane(repo, at(fake, 0), old, ReaderSync.address);
      expect(p.row, old.row);
      expect(p.addressRows, isEmpty);
      expect(p.status, contains(version == 'changed' ? '판본 변경' : '중복 주소'));
    }
  });

  test('이전 설정 켜기·끄기와 새 방식 재실행, 임시 주소가 선택 범위에 들어가지 않는다', () async {
    final prefs = MemoryPosition();
    final c = await start(prefs);
    await c.chooseRange(0, 1, 4, append: false);
    c.focusAddress(1, 3);
    await c.persist();
    final raw = jsonDecode(prefs.value!);
    expect(raw['panes'][1]['ranges'], isEmpty);
    for (final mode in ['address', 'verified', 'off', null]) {
      for (final enabled in [true, false]) {
        final data = {...raw as Map, 'sync': enabled, 'syncMode': mode};
        prefs.value = jsonEncode(data);
        final next = ReaderController(repo, preferences: prefs);
        addTearDown(next.dispose);
        await next.start();
        expect(next.offerSyncChoice, enabled && mode == null);
        expect(next.state.mode.name, enabled ? (mode ?? 'verified') : 'off');
        if (enabled && mode == 'address') {
          expect(next.state.panes.last.current.ref, '1:4');
          expect(next.state.panes.last.addressRows, {1, 2, 3, 4});
        }
        if (next.offerSyncChoice) {
          await next.setSync(ReaderSync.address);
          expect(next.offerSyncChoice, isFalse);
          expect(jsonDecode(prefs.value!)['syncMode'], 'address');
        }
      }
    }
  });

  for (final narrow in [false, true]) {
    testWidgets('동기화 방식과 위치 표시 · 좁은 창 $narrow', (t) async {
      final pane = await t.runAsync(
        () async => at(await repo.load('RP', 'MAT'), 4),
      );
      await t.binding.setSurfaceSize(
        narrow ? const Size(360, 640) : const Size(1366, 768),
      );
      addTearDown(() => t.binding.setSurfaceSize(null));
      await t.pumpWidget(
        MaterialApp(
          theme: narrow ? ThemeData.dark() : ThemeData.light(),
          home: ScriptureScreen.fromOccurrence(source: repo, initial: pane!),
        ),
      );
      await t.pumpAndSettle();
      final c = t
          .widget<TranslationWorkspace>(find.byType(TranslationWorkspace))
          .reader;
      await t.runAsync(() => c.open(1, 'WEB'));
      c.tab = 1;
      await t.pumpAndSettle();
      expect(find.text(addressOnlyStatus), findsOneWidget);
      for (final m in [
        ReaderSync.off,
        ReaderSync.verified,
        ReaderSync.address,
      ]) {
        await t.tap(find.byTooltip('동기화 방식 선택'));
        await t.pumpAndSettle();
        final choice = find.descendant(
          of: find.byType(SimpleDialog),
          matching: find.text(m.label),
        );
        await t.ensureVisible(choice);
        await t.pumpAndSettle();
        await t.tap(choice);
        await t.pumpAndSettle();
        expect(c.state.mode, m);
        expect(t.takeException(), isNull);
      }
      expect(c.state.panes.last.marks, isEmpty);
      expect(c.state.panes.last.current.ref, '1:5');
    });
  }
}
