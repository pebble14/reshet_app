import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:reshet_app/database/database_service.dart';
import 'package:reshet_app/data/models/alignment.dart';
import 'package:reshet_app/data/repositories/alignment_repository.dart';
import 'package:reshet_app/data/repositories/occurrence_repository.dart';
import 'package:reshet_app/data/repositories/scripture_repository.dart';
import 'package:reshet_app/ui/reader_controller.dart';
import 'package:reshet_app/ui/translation_workspace.dart';
import 'package:reshet_app/ui/occurrence_controller.dart';
import 'reader_address_trial.dart' show MemoryPosition;
import 'translation_workspace_test.dart'
    show open, until, start, field, input, phrase;

// 판본 코드는 화면 분기에만 사용하고 본문과 참조는 모두 가상으로 구성한다.
class _Source extends ScriptureRepository {
  _Source() : super(Directory('unused'));
  bool missing = false;
  String version = 'v1';
  @override
  Future<void> open() async {}
  @override
  String editionStamp(String edition) => version;
  @override
  List<String> books(String edition) => ['Demo', 'Next'];
  @override
  Future<ReadingBook> load(String edition, [String? book]) async {
    if (missing && edition == 'LXX') throw const ReaderError('미설치');
    return ReadingBook(edition, book ?? 'Demo', version, 'trial', const [
      Passage('1', '1', 1, ['가', '나', '다'], ['가상', '가상-2', '가상-3'], []),
      Passage('1', '2', 1, ['라', '마'], ['가상2', '가상2-2'], []),
      Passage('2', 'd', 1, ['바', '사'], ['가상3', '가상3-2'], []),
      Passage('2', 'd', 2, ['아'], ['가상4'], []),
    ]);
  }
}

class _Occurrences extends OccurrenceRepository {
  _Occurrences(this._trial) : super(Directory('unused'));
  final _Source _trial;
  @override
  _Source get scripture => _trial;
}

class _Hit implements Occurrence {
  _Hit(this.token);
  @override
  final int? token;
  @override
  String get profile => 'OSHB';
  @override
  String get book => 'Demo';
  @override
  String get ref => '가상';
  @override
  String get address => '1:1';
  @override
  String get reading => '가상 기록';
  @override
  String get forms => '형태';
  @override
  String get alignment => '';
  @override
  int get rawPosition => 1;
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory root;
  late _Source source;
  late ReadingBook a, b;
  late AlignmentRepository records;
  late ReaderController reader;
  const confirm = AlignmentAction.confirm;
  const edge = (left: 0, right: 0);
  setUpAll(DatabaseService.initialize);
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    root = await Directory.systemTemp.createTemp('reshet-q4-');
    await File('data/reshet_seed.db').copy('${root.path}/reshet_work.db');
    DatabaseService.setDataRootOverrideForTest(root.path);
    final db = await DatabaseService.openDatabaseFile();
    expect(
      await FileSystemEntity.identical(File(db.path).parent.path, root.path),
      true,
    );
    source = _Source();
    a = await source.load('OSHB');
    b = await source.load('LXX');
    records = AlignmentRepository(source);
    reader = ReaderController(source);
    await reader.start();
  });
  tearDown(() async {
    reader.dispose();
    final db = await DatabaseService.openDatabaseFile();
    expect(await db.rawQuery('PRAGMA foreign_key_check'), isEmpty);
    expect(
      (await db.rawQuery('PRAGMA integrity_check')).single.values.single,
      'ok',
    );
    await DatabaseService.closeDatabase();
    DatabaseService.setDataRootOverrideForTest(null);
    await root.delete(recursive: true);
  });
  AlignmentData item({
    List<AlignmentSpan>? left,
    List<AlignmentSpan>? right,
    List<AlignmentEdge> edges = const [edge],
    AlignmentKind kind = AlignmentKind.full,
  }) => AlignmentData(
    leftEdition: a.edition,
    rightEdition: b.edition,
    kind: kind,
    left: left ?? [captureSpan(a, 0, 0, 3)],
    right: right ?? [captureSpan(b, 1, 0, 2)],
    edges: edges,
    reason: '시험 근거',
    absenceVersion: kind == AlignmentKind.absent ? source.version : '',
  );
  Future<String> save(
    AlignmentData d, [
    AlignmentAction action = confirm,
  ]) async => records.save(await records.load(), null, d, action);
  ReaderPane other() => reader.state.panes[1];
  test('직접 선택과 양방향 동기화 · 비교용 강조는 번역 차단', () async {
    await save(item());
    await reader.select(0, 0);
    final from = reader.state.panes.first;
    final origin = translationSelection(from);
    await reader.open(1, 'LXX');
    expect(other().status, '사용자 확정 대응');
    expect(other().row, 1);
    expect(other().marks, isEmpty);
    expect(other().highlights, [(row: 1, start: 0, end: 2)]);
    expect(() => translationSelection(other()), throwsA(isA<ReaderError>()));
    expect(translationSelection(reader.state.panes.first), origin);
    await reader.select(1, 1);
    expect(translationSelection(other()).single.edition, 'LXX');
    expect(reader.state.panes.first.highlights, [(row: 0, start: 0, end: 3)]);
    expect(reader.state.active, 1);
  });
  test('동기화 끄기 · 확인된 대응만 · 같은 장절도 이동', () async {
    await save(item());
    await reader.setSync(ReaderSync.off);
    await reader.open(1, 'LXX');
    await reader.select(0, 0);
    expect(other().groups, isEmpty);
    await reader.setSync(ReaderSync.verified);
    expect(other().row, 1);
    expect(other().manualOnly, true);
    await reader.setSync(ReaderSync.off);
    expect(other().groups, isEmpty);
    expect(() => translationSelection(other()), throwsA(isA<ReaderError>()));
    await reader.setSync(ReaderSync.address);
    expect(other().highlights, isNotEmpty);
  });
  test('부분 선택은 후보 · 구간 밖은 유지 · 명시한 부분만 비교', () async {
    await save(
      item(left: [captureSpan(a, 0, 0, 2)], kind: AlignmentKind.partial),
    );
    await reader.open(1, 'LXX');
    await reader.select(0, 0, start: 0, end: 1);
    expect(other().status, contains('후보'));
    expect(other().highlights, isEmpty);
    await reader.select(0, 0, start: 2, end: 3);
    expect(other().status, contains('범위 밖'));
    await reader.select(0, 0, start: 0, end: 2);
    expect(other().status, '사용자 부분 대응');
    expect(other().highlights.single.row, 1);
  });
  test('복수 구간 · 반복 표제와 다른 책 · 연결 순서와 원전 유지', () async {
    final next = await source.load('LXX', 'Next');
    await save(
      item(
        left: [captureSpan(a, 0, 0, 3), captureSpan(a, 1, 0, 2)],
        right: [
          captureSpan(b, 2, 0, 1),
          captureSpan(b, 3, 0, 1),
          captureSpan(next, 0, 1, 3),
        ],
        edges: [(left: 0, right: 1), edge, (left: 1, right: 2)],
      ),
    );
    await reader.open(1, 'LXX');
    await reader.chooseRange(0, 0, 1, append: false);
    expect(other().groups.length, 2);
    expect(other().highlights.map((s) => s.row), [3, 2]);
    final origin = reader.state.panes.first;
    reader.showGroup(1, 1);
    expect(other().book.code, 'Next');
    expect(other().highlights.single.start, 1);
    expect(reader.state.panes.first, same(origin));
    expect(reader.state.active, 0);
    await reader.select(1, 0, book: next, start: 1, end: 3);
    expect(reader.state.panes.first.highlights.single.row, 1);
  });
  test('대응 없음 · 대상 판본 변경 · 재검토 중 위치 유지', () async {
    await save(item(kind: AlignmentKind.absent, right: [], edges: []));
    await reader.open(1, 'LXX');
    await reader.select(0, 0);
    expect(other().status, contains('대응 없음'));
    expect(other().groups, isEmpty);
    source.version = 'v2';
    await reader.select(0, 0);
    expect(other().status, contains('재검토'));
    expect(other().row, 0);
  });
  test('임시·보류는 적용 제외 · 확정본 편집과 삭제 후 캐시 갱신', () async {
    final d = item();
    final id = await save(d, AlignmentAction.draft);
    await reader.open(1, 'LXX');
    await reader.select(0, 0);
    expect(other().groups, isEmpty);
    await records.save(await records.load(), id, d, confirm, change: '시험 확정');
    await reader.refreshAlignments();
    expect(other().row, 1);
    final changed = item(right: [captureSpan(b, 3, 0, 1)]);
    await records.save(await records.load(), id, changed, AlignmentAction.hold);
    await reader.refreshAlignments();
    expect(other().row, 1);
    await records.save(
      await records.load(),
      id,
      changed,
      confirm,
      change: '변경',
    );
    await reader.refreshAlignments();
    expect(other().row, 3);
    await records.historyAction(
      await records.load(),
      id,
      AlignmentAction.delete,
      '삭제',
    );
    await reader.refreshAlignments();
    expect(other().groups, isEmpty);
    reader.back();
    expect(reader.state.panes.every((p) => p.groups.isEmpty), true);
  });
  test('사용자 우선과 대체된 기본 연결의 역방향 차단 · 규칙 변경 시 보류', () async {
    const rule = (
      a: (ref: 'OSHB.Demo.1.1', start: 0, end: 3),
      b: (ref: 'LXX.Demo.2.d', start: 0, end: 1),
      proof: '가상 기본',
    );
    final custom = AlignmentRepository(source, rules: const [rule]);
    final d = item();
    final nav = AlignmentNavigation(custom);
    await custom.save(
      await custom.load(),
      null,
      d,
      AlignmentAction.prefer,
      change: '우선',
      acknowledged: [custom.basic(d).single.key],
    );
    final direct = await nav.compare(ReaderPane(a, 0), ReaderPane(b, 0), 'LXX');
    expect(direct!.row, 1);
    expect(direct.proof, contains('사용자 우선'));
    final reverse = await nav.compare(
      ReaderPane(b, 2),
      ReaderPane(a, 1),
      'OSHB',
    );
    expect(reverse!.status, contains('대체됨'));
    expect(reverse.row, 1);
    expect(
      (await nav.compare(ReaderPane(b, 1), ReaderPane(a, 1), 'OSHB'))!.row,
      0,
    );
    final changed = await reader.alignments.compare(
      ReaderPane(a, 0),
      ReaderPane(b, 0),
      'LXX',
    );
    expect(changed!.status, contains('재검토'));
    expect(changed.groups, isEmpty);
  });
  test('원문 누락과 버전 변경 시 같은 장절로 대체하지 않음', () async {
    await save(item());
    await reader.open(1, 'LXX');
    source.missing = true;
    await reader.select(0, 0);
    expect(other().status, contains('재검토'));
    expect(other().groups, isEmpty);
    source.missing = false;
    source.version = 'v2';
    await reader.select(0, 0);
    expect(other().status, contains('재검토'));
    expect(other().addressRows, isEmpty);
  });
  test('재실행 시 자동 강조 재계산 · 동기화 해제 후 직접 선택 보호', () async {
    final pos = MemoryPosition();
    final c = ReaderController(source, preferences: pos);
    addTearDown(c.dispose);
    await save(item());
    await c.start();
    await c.select(0, 0);
    await c.open(1, 'LXX');
    await c.persist();
    final next = ReaderController(source, preferences: pos);
    addTearDown(next.dispose);
    await next.start();
    expect(next.state.panes.last.highlights.single.row, 1);
    expect(next.state.panes.last.marks, isEmpty);
    await next.setSync(ReaderSync.off);
    await next.persist();
    final last = ReaderController(source, preferences: pos);
    addTearDown(last.dispose);
    await last.start();
    expect(last.state.panes.last.groups, isEmpty);
    expect(
      () => translationSelection(last.state.panes.last),
      throwsA(isA<ReaderError>()),
    );
  });
  test('용례의 해당 위치만 비교 · 원행과 복사 근거 유지 · 절 단위는 단어 미지정', () async {
    await save(
      item(
        left: [captureSpan(a, 0, 0, 1), captureSpan(a, 0, 1, 3)],
        right: [captureSpan(b, 1, 0, 1), captureSpan(b, 3, 0, 1)],
        edges: [edge, (left: 1, right: 1)],
      ),
    );
    final c = OccurrenceController(_Occurrences(source), 'H0001');
    final src = (book: a, row: 0, positions: {0, 2});
    final hit = _Hit(2);
    final original = c.evidence(src, hit);
    expect(await c.personalEditions(src), {'LXX'});
    final result = await c.compare(src, hit, 'LXX');
    expect(result.highlights.single.row, 3);
    expect(result.marks, isEmpty);
    expect(c.evidence(src, hit), original);
    expect(c.entryFor(src, hit).marks.single.start, 2);
    final loose = _Hit(null);
    expect((await c.compare(src, loose, 'LXX')).highlights.length, 2);
    expect(c.entryFor(src, loose).marks, isEmpty);
  });
  test('처리 중 읽기 실패는 재검토 · 자동 이동 차단', () async {
    await save(item());
    final db = await DatabaseService.openDatabaseFile();
    await db.execute("UPDATE ALIGNMENT_REVISION SET memo='시험 손상'");
    final pane = await reader.alignments.compare(
      ReaderPane(a, 0),
      ReaderPane(b, 2),
      'LXX',
    );
    expect(pane!.status, contains('재검토'));
    expect(pane.row, 2);
    expect(pane.groups, isEmpty);
  });
  testWidgets('원문 화면 비교 강조 안내와 단어 직접 선택', (t) async {
    final r = await open(t);
    final left = r.state.panes.first.book;
    final right = await r.repo.load('LXX', 'Gen');
    final user = r.alignments.repository;
    await t.runAsync(() async {
      await user.save(
        await user.load(),
        null,
        AlignmentData(
          leftEdition: left.edition,
          rightEdition: right.edition,
          kind: AlignmentKind.full,
          left: [captureSpan(left, 0, 0, 3)],
          right: [captureSpan(right, 1, 0, 2)],
          edges: [edge],
          reason: '가상 자료',
        ),
        confirm,
      );
      await r.select(0, 0);
      await r.open(1, 'LXX');
    });
    await until(t, find.text('사용자 확정 대응'));
    expect(find.textContaining('비교용 강조입니다'), findsOneWidget);
    expect(r.state.panes.last.marks, isEmpty);
    final token = find.byKey(const ValueKey('token-1-1-0'));
    await t.ensureVisible(token);
    await t.pumpAndSettle();
    await t.tap(token);
    await until(t, find.text('사용자 확정 대응'), gone: true);
    expect(r.state.active, 1);
    expect(translationSelection(r.state.panes.last).single.start, 0);
  });
  testWidgets('번역 작성 중 관리 화면에서 확정하면 원전·초안을 유지하고 비교 창만 갱신', (t) async {
    final r = await open(t, size: const Size(1320, 940));
    await t.runAsync(() async {
      await r.select(0, 0);
      await r.open(1, 'LXX');
    });
    await t.pumpAndSettle();
    final origin = r.state.panes.first;
    await start(t);
    await t.enterText(field, phrase);
    await t.pump(const Duration(seconds: 2));
    await until(t, find.text('자동 저장됨'));
    Future<void> click(Finder target) async {
      await t.ensureVisible(target);
      await t.pumpAndSettle();
      await t.tap(target);
      await t.pump();
      await t.pump(const Duration(milliseconds: 480));
    }

    await click(find.byTooltip('장절 대응'));
    await until(t, find.text('대응 등록'));
    await click(find.text('대응 등록'));
    await click(find.text('비교 구간 추가'));
    await click(find.text('구간 선택'));
    await t.enterText(find.byType(TextField).first, '시험 근거');
    await click(find.widgetWithText(FilledButton, '확정'));
    await until(t, find.text('대응 1건'));
    await t.pageBack();
    await until(t, find.text('사용자 확정 대응'));
    expect(r.state.active, 0);
    expect(r.state.panes.first, same(origin));
    expect(r.state.panes.last.marks, isEmpty);
    expect(input(t).text, phrase);
    expect(translationSelection(r.state.panes.first).single.edition, 'OSHB');
  });
}
