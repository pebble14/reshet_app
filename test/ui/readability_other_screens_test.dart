import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:reshet_app/domain/home/work_database_info.dart';
import 'package:reshet_app/domain/word/language_catalog.dart';
import 'package:reshet_app/domain/word/word_language.dart';
import 'package:reshet_app/ui/readability.dart';
import 'package:reshet_app/ui/readability_settings_dialog.dart';
import 'package:reshet_app/ui/support_dialogs.dart';
import 'package:reshet_app/ui/word_language_picker.dart';

final sample = (
  catalog: LanguageCatalog.fromJson(
    '''{"registry_date":"2026-01-01","languages":[
    {"code":"qa","iana_names":["샘플 언어"]},
    {"code":"qb","iana_names":["두 번째 표준 언어"]},
    {"code":"qc","iana_names":["표시 제외"],"scope":"private-use"}]}''',
  ),
  userLanguages: const [
    WordLanguage.custom(
      '가상 사용자 언어',
      userId: 3,
      source: '직접 입력한 출처',
      unverifiedTag: 'qa-ZZ',
    ),
  ],
);
final info = (
  mode: WorkDatabaseMode.portable,
  words: 321,
  relations: 7654,
  path: r'C:\시험 폴더\' + '긴경로' * 35 + r'\Portable\user_data\reshet_work.db',
);

void view(WidgetTester t, Size size) {
  t.view.devicePixelRatio = 1;
  t.view.physicalSize = size;
  addTearDown(t.view.resetPhysicalSize);
  addTearDown(t.view.resetDevicePixelRatio);
}

Widget app(Widget child, {int level = 100, bool dark = false}) => MaterialApp(
  themeAnimationDuration: Duration.zero,
  theme: Readability.theme(
    ColorScheme.fromSeed(
      seedColor: Colors.teal,
      brightness: dark ? Brightness.dark : Brightness.light,
    ),
    ReadingSizes(general: level),
  ),
  home: Scaffold(body: child),
);

Future<void> open(
  WidgetTester t,
  Widget child, {
  ValueChanged<WordLanguage?>? result,
}) async {
  await t.pumpWidget(
    app(
      Builder(
        builder: (context) => TextButton(
          onPressed: () async {
            final choice = await showDialog<WordLanguage>(
              context: context,
              builder: (_) => child,
            );
            result?.call(choice);
          },
          child: const Text('열기'),
        ),
      ),
    ),
  );
  await t.tap(find.text('열기'));
  await t.pumpAndSettle();
}

void main() {
  for (final size in const [
    Size(1920, 1080),
    Size(1600, 900),
    Size(1366, 768),
    Size(1280, 720),
    Size(1024, 600),
    Size(800, 480),
    Size(390, 844),
    Size(360, 640),
  ]) {
    for (final dark in [false, true]) {
      testWidgets('기타 화면 $size 어두운 화면 $dark 일반 크기 5단계', (t) async {
        view(t, size);
        for (final level in ReadingSizes.levels) {
          Future<void> show(Widget child) async {
            await t.pumpWidget(app(child, level: level, dark: dark));
            await t.pumpAndSettle();
            expect(
              t.takeException(),
              isNull,
              reason: '$level% ${child.runtimeType}',
            );
          }

          await show(const ProgramInfoDialog(version: '시험 1'));
          expect(find.text('버전 시험 1'), findsOneWidget);
          for (final label in ['사용 설명서', '개인정보처리방침', '자료 출처', '소프트웨어 라이선스']) {
            final action = find.text(label);
            await t.ensureVisible(action);
            await t.pumpAndSettle();
            expect(action.hitTestable(), findsOneWidget);
          }
          expect(find.text('닫기').hitTestable(), findsOneWidget);
          await show(DatabaseInfoDialog(request: Future.value(info)));
          expect(find.text(info.path), findsOneWidget);
          expect(find.text('어휘 321개  ·  관계 7654건'), findsOneWidget);
          expect(find.text('Windows 포터블'), findsOneWidget);
          expect(find.text('경로 복사').hitTestable(), findsOneWidget);
          await show(WordLanguagePicker(Future.value(sample)));
          expect(find.text('사용자 언어'), findsOneWidget);
          await t.tap(find.text('직접 추가'));
          await t.pumpAndSettle();
          expect(find.text('검색으로 돌아가기').hitTestable(), findsOneWidget);
          expect(t.takeException(), isNull);
          await show(const ReadabilitySettingsDialog(ThemeMode.system));
          expect(find.text('적용').hitTestable(), findsOneWidget);
          expect(find.byTooltip('일반 화면과 설명서 크기만 기본값으로'), findsOneWidget);
        }
      });
    }
  }
  for (final ok in [false, true]) {
    testWidgets('DB 경로 복사 원문과 창 안의 결과 $ok', (t) async {
      view(t, const Size(360, 640));
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      String? copied;
      messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
        if (call.method == 'Clipboard.setData') {
          copied = call.arguments['text'] as String;
          if (!ok) throw PlatformException(code: 'test');
        }
        return null;
      });
      addTearDown(
        () => messenger.setMockMethodCallHandler(SystemChannels.platform, null),
      );
      await t.pumpWidget(
        app(DatabaseInfoDialog(request: Future.value(info)), level: 150),
      );
      await t.pumpAndSettle();
      await t.tap(find.text('경로 복사'));
      await t.pumpAndSettle();
      expect(copied, info.path);
      expect(
        find.text(ok ? '작업 DB 경로를 복사했습니다.' : '경로를 복사하지 못했습니다. 경로를 직접 선택해 주세요.'),
        findsOneWidget,
      );
      expect(find.text('닫기').hitTestable(), findsOneWidget);
      expect(find.text(info.path), findsOneWidget);
      expect(t.takeException(), isNull);
    });
  }
  testWidgets('DB 정보 대기와 오류, 기술 정보 펼침과 닫기', (t) async {
    final c = Completer<WorkDatabaseInfo>();
    await t.pumpWidget(app(DatabaseInfoDialog(request: c.future)));
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    expect(find.text('경로 복사'), findsNothing);
    c.completeError(StateError('가상 읽기 오류'));
    await t.pumpAndSettle();
    expect(find.text('현재 데이터베이스 정보를 읽을 수 없습니다.'), findsOneWidget);
    expect(find.textContaining('가상 읽기 오류'), findsNothing);
    await t.tap(find.text('기술 정보'));
    await t.pumpAndSettle();
    expect(find.textContaining('가상 읽기 오류'), findsOneWidget);
    await t.tap(find.text('닫기').last);
    await t.pumpAndSettle();
    expect(find.text('경로 복사'), findsNothing);
  });
  testWidgets('언어 필터와 사용자 자료 출처 및 선택값 보존', (t) async {
    WordLanguage? value;
    await open(
      t,
      WordLanguagePicker(Future.value(sample)),
      result: (v) => value = v,
    );
    expect(find.text('표시 제외'), findsNothing);
    expect(find.text('미확인 태그 · qa-ZZ'), findsOneWidget);
    expect(find.text('출처 · 직접 입력한 출처'), findsOneWidget);
    await t.enterText(find.byType(TextField), '없는 결과');
    await t.pumpAndSettle();
    expect(find.text('검색 결과가 없습니다.'), findsOneWidget);
    await t.enterText(find.byType(TextField), 'QA-zz');
    await t.pumpAndSettle();
    await t.tap(find.text('가상 사용자 언어'));
    await t.pumpAndSettle();
    expect(value, same(sample.userLanguages.single));
  });
  testWidgets('표준 언어 검색과 코드 반환', (t) async {
    WordLanguage? value;
    await open(
      t,
      WordLanguagePicker(Future.value(sample)),
      result: (v) => value = v,
    );
    await t.enterText(find.byType(TextField), 'qb');
    await t.pumpAndSettle();
    await t.tap(find.text('표준 코드 · qb'));
    await t.pumpAndSettle();
    expect(value?.tag, 'qb');
    expect(value?.name, '두 번째 표준 언어');
  });
  testWidgets('언어 입력 필수값·선택값과 취소 시 검색 유지', (t) async {
    WordLanguage? value;
    await open(
      t,
      WordLanguagePicker(Future.value(sample)),
      result: (v) => value = v,
    );
    await t.enterText(find.byType(TextField), 'qa');
    await t.tap(find.text('직접 추가'));
    await t.pumpAndSettle();
    final fields = find.byType(TextField);
    final use = find.widgetWithText(FilledButton, '이 언어 사용');
    await t.enterText(fields.first, ' 시험 ');
    await t.pump();
    expect(t.widget<FilledButton>(use).onPressed, isNull);
    await t.enterText(fields.at(1), ' 출처 문구 ');
    await t.enterText(fields.at(2), ' xx ');
    await t.pump();
    expect(t.widget<FilledButton>(use).onPressed, isNotNull);
    await t.tap(find.text('검색으로 돌아가기'));
    await t.pumpAndSettle();
    expect(t.widget<TextField>(fields).controller!.text, 'qa');
    expect(value, isNull);
    await t.tap(find.text('직접 추가'));
    await t.pumpAndSettle();
    await t.tap(use);
    await t.pumpAndSettle();
    expect(value?.name, '시험');
    expect(value?.source, '출처 문구');
    expect(value?.unverifiedTag, 'xx');
    expect(value?.tag, isNull);
  });
  for (final entry in const [
    ('개인정보처리방침', 'privacy_policy'),
    ('자료 출처', 'data_attributions'),
  ]) {
    testWidgets('${entry.$1} 제목과 150% 전체 선택·복사 원본 대조', (t) async {
      view(t, const Size(360, 640));
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      String? copied;
      messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
        if (call.method == 'Clipboard.setData') {
          copied = call.arguments['text'] as String;
        }
        return null;
      });
      addTearDown(
        () => messenger.setMockMethodCallHandler(SystemChannels.platform, null),
      );
      final original = await t.runAsync(
        () => rootBundle.loadString('docs/legal/${entry.$2}.md'),
      );
      expect(original, isNotEmpty);
      await t.pumpWidget(
        app(const ProgramInfoDialog(version: '테스트'), level: 150, dark: true),
      );
      await t.ensureVisible(find.text(entry.$1));
      await t.pumpAndSettle();
      await t.tap(find.text(entry.$1));
      for (
        var i = 0;
        i < 20 && find.byType(SelectableText).evaluate().isEmpty;
        i++
      ) {
        await t.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 30)),
        );
        await t.pump(const Duration(milliseconds: 100));
      }
      await t.pumpAndSettle();
      final span = t
          .widget<SelectableText>(find.byType(SelectableText))
          .textSpan!;
      expect(span.toPlainText(), original);
      expect(
        span.children!
            .where((s) => s.style?.fontWeight == FontWeight.bold)
            .length,
        greaterThan(1),
      );
      final editable = t.state<EditableTextState>(find.byType(EditableText));
      editable.selectAll(SelectionChangedCause.keyboard);
      await t.pump();
      editable.copySelection(SelectionChangedCause.keyboard);
      await t.pump();
      expect(copied, original);
      await t.tap(find.text('닫기').last);
      await t.pumpAndSettle();
      expect(find.byType(SelectableText), findsNothing);
      expect(t.takeException(), isNull);
    });
  }
  testWidgets('언어 목록 지연·실패와 검색 취소', (t) async {
    final c = Completer<LanguageChoices>();
    await t.pumpWidget(app(WordLanguagePicker(c.future)));
    expect(find.text('언어 목록을 읽는 중입니다.'), findsOneWidget);
    c.completeError(StateError('가상 자료 오류'));
    await t.pumpAndSettle();
    expect(find.text('언어 목록을 읽을 수 없습니다.'), findsOneWidget);
    expect(find.textContaining('가상 자료 오류'), findsNothing);
    WordLanguage? result;
    bool closed = false;
    await open(
      t,
      WordLanguagePicker(Future.value(sample)),
      result: (v) {
        closed = true;
        result = v;
      },
    );
    await t.tap(find.text('취소'));
    await t.pumpAndSettle();
    expect(closed, isTrue);
    expect(result, isNull);
  });
}
