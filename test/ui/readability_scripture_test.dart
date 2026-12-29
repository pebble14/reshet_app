import 'dart:ui' as ui;
import 'dart:io';
import 'package:reshet_app/ui/scripture_reading.dart';
import 'package:reshet_app/ui/reader_word_sheet.dart';
import 'package:reshet_app/ui/occurrence_screen.dart';
import 'package:reshet_app/data/repositories/occurrence_repository.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:reshet_app/data/repositories/scripture_repository.dart';
import 'package:reshet_app/ui/readability.dart';
import 'package:reshet_app/ui/readability_controller.dart';
import 'package:reshet_app/ui/reader_controller.dart';
import 'package:reshet_app/ui/scripture_screen.dart';
import 'package:reshet_app/ui/translation_workspace.dart';

class _Books extends ScriptureRepository {
  _Books(this.book) : super(Directory('build'));
  final ReadingBook book;
  @override
  List<String> books(String edition) => [book.code];
}

const hebrew = ['א\u05b8\u0591', 'ב\u05bc\u05b4', 'א\u05b8\u0591'];
const greek = ['α\u0313\u0301', 'ἄ', 'α\u0313\u0301'];

Future<ReaderController> openReader(
  WidgetTester t,
  ReadingBook book, {
  ReadingSizes sizes = const ReadingSizes(),
  bool dark = false,
  Size window = const Size(1280, 720),
}) async {
  t.view.physicalSize = window;
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.resetPhysicalSize);
  addTearDown(t.view.resetDevicePixelRatio);
  final store = ReadabilityController(sizes);
  addTearDown(store.dispose);
  await t.pumpWidget(
    Readability(
      controller: store,
      child: MaterialApp(
        theme: Readability.theme(
          dark ? const ColorScheme.dark() : const ColorScheme.light(),
          sizes,
        ),
        home: ScriptureScreen.fromOccurrence(
          source: _Books(book),
          initial: ReaderPane(book, 0),
        ),
      ),
    ),
  );
  await t.pumpAndSettle();
  return t
      .widget<TranslationWorkspace>(find.byType(TranslationWorkspace))
      .reader;
}

void main() {
  for (final rtl in [true, false]) {
    final units = rtl ? hebrew : greek;
    final book = ReadingBook(
      rtl ? 'OSHB' : 'RP',
      rtl ? 'Gen' : 'MAT',
      'test',
      'fixture',
      [
        Passage('1', '1', 1, units, [], []),
        Passage('1', '2', 1, units, [], []),
      ],
    );
    testWidgets('결합문자·반복 단어·Shift 범위·Ctrl 추가와 복귀 rtl=$rtl', (t) async {
      final reader = await openReader(t, book);
      Finder token(int row, int j) => find.byKey(ValueKey('token-0-$row-$j'));
      for (final (j, text) in units.indexed) {
        final label = t.widget<Text>(
          find.descendant(of: token(0, j), matching: find.byType(Text)),
        );
        expect(label.data!.codeUnits, text.codeUnits);
      }
      expect(t.getCenter(token(0, 0)).dx > t.getCenter(token(0, 1)).dx, rtl);
      Future<void> select(int row, int j, [LogicalKeyboardKey? key]) async {
        if (key != null) await t.sendKeyDownEvent(key);
        await t.tap(token(row, j));
        if (key != null) await t.sendKeyUpEvent(key);
        await t.pumpAndSettle();
      }

      List<SpanRange> marks() => reader.state.panes.single.marks;
      await select(0, 2);
      expect(marks(), [(row: 0, start: 2, end: 3)]);
      await select(0, 0, LogicalKeyboardKey.shiftLeft);
      expect(marks(), [(row: 0, start: 0, end: 3)]);
      await select(1, 1, LogicalKeyboardKey.controlLeft);
      expect(
        marks(),
        containsAll([(row: 0, start: 0, end: 3), (row: 1, start: 1, end: 2)]),
      );
      await t.tap(find.byTooltip('선택 복귀'));
      await t.pumpAndSettle();
      expect(marks(), [(row: 0, start: 0, end: 3)]);
      expect(reader.state.panes.single.current.units, units);
    });
  }

  if (Platform.isWindows) {
    testWidgets('Windows Segoe UI · 결합 기호의 표시와 행 상하 경계', (t) async {
      final font = File('${Platform.environment["WINDIR"]}/Fonts/segoeui.ttf');
      const family = 'ReshetTestSegoe';
      await t.runAsync(() async {
        final loader = FontLoader(family)
          ..addFont(font.readAsBytes().then((v) => ByteData.sublistView(v)));
        await loader.load();
      });
      await t.pumpWidget(const MaterialApp(home: Scaffold(body: SizedBox())));
      final context = t.element(find.byType(Scaffold));
      for (final size in [15.0, 21.0, 27.0, 35.0]) {
        final style = originalStyle(
          context,
          size: size,
        ).copyWith(fontFamily: family);
        for (final (base, vowel, accent, direction) in [
          ('א', 'א\u05b8', 'א\u05b8\u0591', TextDirection.rtl),
          ('ב', 'ב\u05b4', 'ב\u05b4\u0594', TextDirection.rtl),
          ('α', 'α\u0313', 'α\u0313\u0301', TextDirection.ltr),
        ]) {
          final masks = <List<int>>[];
          for (final value in [base, vowel, accent]) {
            final painter = TextPainter(
              text: TextSpan(text: value, style: style),
              textDirection: direction,
            )..layout();
            final recorder = ui.PictureRecorder();
            painter.paint(Canvas(recorder), const Offset(16, 16));
            final pic = recorder.endRecording();
            final bytes = await t.runAsync(() async {
              final image = await pic.toImage(128, 128);
              final data = await image.toByteData(
                format: ui.ImageByteFormat.rawRgba,
              );
              image.dispose();
              return data!;
            });
            pic.dispose();
            final ink = [
              for (int i = 0; i < 128 * 128; i++)
                if (bytes!.getUint8(4 * i + 3) > 0) i,
            ];
            expect(ink, isNotEmpty);
            expect(
              ink.first ~/ 128,
              greaterThanOrEqualTo(16),
              reason: '상단 $size $value',
            );
            expect(
              ink.last ~/ 128,
              lessThan(16 + painter.height.ceil()),
              reason: '하단 $size $value',
            );
            masks.add(ink);
            painter.dispose();
          }
          expect(masks[1], isNot(equals(masks[0])));
          expect(masks[2], isNot(equals(masks[1])));
        }
      }
    });
  }

  const cases = [
    (1920, 1080, 90, 15),
    (1600, 900, 100, 21),
    (1366, 768, 115, 27),
    (1280, 720, 130, 35),
    (1024, 600, 150, 35),
    (800, 480, 100, 21),
    (390, 844, 115, 27),
    (340, 560, 150, 35),
  ];
  for (final (width, height, general, original) in cases) {
    for (final dark in [false, true]) {
      testWidgets('읽기 $width×$height · $general% · 원문 $original · 다크 $dark', (
        t,
      ) async {
        final units = dark ? hebrew : greek;
        final book = ReadingBook(
          dark ? 'OSHB' : 'RP',
          dark ? 'Gen' : 'MAT',
          'v3',
          'fixture',
          [
            Passage('1', '1', 1, [...units, ...units], [], []),
          ],
        );
        await openReader(
          t,
          book,
          sizes: ReadingSizes(general: general, original: original),
          window: Size(width.toDouble(), height.toDouble()),
          dark: dark,
        );
        final tokens = t.widgetList<PassageToken>(find.byType(PassageToken));
        expect(tokens.map((e) => e.value), [...units, ...units]);
        for (final token in tokens) {
          final child = find.descendant(
            of: find.byWidget(token),
            matching: find.byType(Text),
          );
          final text = t.widget<Text>(child);
          expect(text.style!.fontSize, original.toDouble());
          expect(text.style!.height, 1.65);
          expect(
            text.textDirection,
            dark ? TextDirection.rtl : TextDirection.ltr,
          );
          expect(text.data!.codeUnits, token.value.codeUnits);
          expect(t.getSize(child).height, greaterThan(original * 1.5));
        }
        expect(t.takeException(), isNull);
      });
    }
  }
  testWidgets('각주 전용과 빈 절 구별 · 원자료와 분석 해시 펼침', (t) async {
    final book = ReadingBook(
      'WEB',
      'MAT',
      'a' * 64,
      '자료 A',
      const [
        Passage('1', '1', 1, [], [], ['각주 A']),
        Passage('1', '2', 1, [], [], []),
      ],
      'b' * 64,
      3,
    );
    await openReader(t, book);
    expect(find.text('각주만 있음'), findsOneWidget);
    expect(find.text('빈 절'), findsOneWidget);
    expect(find.text('각주 A'), findsNothing);
    await t.tap(find.text('각주 열기 (1)'));
    await t.pumpAndSettle();
    expect(find.text('각주 A'), findsOneWidget);
    await t.tap(find.text('닫기'));
    await t.pumpAndSettle();
    await t.tap(find.byTooltip('자료 정보'));
    await t.pumpAndSettle();
    expect(find.text('자료 A'), findsOneWidget);
    expect(find.text(credits('WEB', 3)), findsOneWidget);
    expect(find.textContaining('a' * 64), findsNothing);
    await t.ensureVisible(find.text('기술 정보'));
    await t.pumpAndSettle();
    await t.tap(find.text('기술 정보'));
    await t.pumpAndSettle();
    expect(find.textContaining('a' * 64), findsOneWidget);
    expect(find.textContaining('b' * 64), findsOneWidget);
    await t.tap(find.text('닫기'));
    await t.pumpAndSettle();
    expect(find.text('기술 정보'), findsNothing);
  });
  testWidgets('원어·기본형·표지·문법·번호 미확정의 분리', (t) async {
    final analysis = TokenAnalysis(
      '기록형',
      hebrew.first,
      '12+34',
      hebrew.last,
      'HNcmsa',
      [],
      ['미확정'],
    );
    final p = Passage(
      '1',
      '1',
      1,
      [hebrew.first],
      [],
      [],
      [
        [analysis],
      ],
    );
    final store = ReadabilityController(const ReadingSizes(original: 35));
    addTearDown(store.dispose);
    await t.pumpWidget(
      Readability(
        controller: store,
        child: MaterialApp(
          home: Scaffold(
            body: ReaderWordSheet(
              book: ReadingBook('OSHB', 'Gen', 'v3', 'A', [p]),
              row: 0,
              position: 0,
            ),
          ),
        ),
      ),
    );
    await t.pumpAndSettle();
    expect(find.text('기본형'), findsOneWidget);
    expect(find.text('형태와 문법'), findsOneWidget);
    expect(find.text('번호 미확정 · 12+34'), findsOneWidget);
    expect(
      t.widget<Text>(find.text('HNcmsa')).textDirection,
      TextDirection.ltr,
    );
    expect(t.widget<Text>(find.text('12+34')).textDirection, TextDirection.ltr);
    expect(find.text(hebrew.first), findsNWidgets(3));
    for (final text in t.widgetList<Text>(find.text(hebrew.first))) {
      expect(text.style!.fontSize, 35);
      expect(text.textDirection, TextDirection.rtl);
    }
  });

  if (!const bool.fromEnvironment('REAL_READER')) return;
  sqfliteFfiInit();
  for (final wide in [true, false]) {
    testWidgets('전체 용례·앞뒤 문맥의 크기와 선택 표시 · 넓은 창 $wide', (t) async {
      t.view.devicePixelRatio = 1;
      t.view.physicalSize = wide ? const Size(1366, 768) : const Size(390, 844);
      addTearDown(t.view.resetPhysicalSize);
      addTearDown(t.view.resetDevicePixelRatio);
      final store = ReadabilityController(
        ReadingSizes(original: wide ? 15 : 35),
      );
      addTearDown(store.dispose);
      final repo = OccurrenceRepository(
        Directory('build/reader_trial_v3/scripture'),
      );
      await t.pumpWidget(
        Readability(
          controller: store,
          child: MaterialApp(
            home: OccurrenceScreen(code: 'G5590', repository: repo),
          ),
        ),
      );
      Future<void> wait(Finder finder) async {
        for (int i = 0; i < 160 && finder.evaluate().isEmpty; i++) {
          await t.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 30)),
          );
          await t.pump(const Duration(milliseconds: 100));
        }
        expect(finder, findsWidgets);
      }

      await wait(find.byType(ListTile));
      final first = find.byType(ListTile).first;
      final word = find.descendant(
        of: first,
        matching: find.byType(OriginalText),
      );
      expect(
        t
            .widget<Text>(
              find.descendant(of: word, matching: find.byType(Text)),
            )
            .style!
            .fontSize,
        store.sizes.original,
      );
      await t.tap(first);
      final focus = find.byKey(const ValueKey('selected-token'));
      await wait(focus);
      await t.pumpAndSettle();
      expect(t.widget<PassageToken>(focus).mark, TokenMark.selected);
      expect(find.textContaining('선택 위치 ·'), findsOneWidget);
      final tokens = find.byType(PassageToken);
      expect(tokens.evaluate().length, greaterThan(1));
      for (final text in t.widgetList<Text>(
        find.descendant(of: tokens, matching: find.byType(Text)),
      )) {
        expect(text.style!.fontSize, store.sizes.original);
        expect(text.style!.height, 1.65);
      }
      await t.tap(find.text('닫기'));
      await t.pumpAndSettle();
      expect(focus, findsNothing);
      await t.pumpWidget(const SizedBox.shrink());
    });
  }
}
