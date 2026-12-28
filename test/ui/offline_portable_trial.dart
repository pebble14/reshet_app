import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:reshet_app/data/models/translation.dart';
import 'package:reshet_app/data/repositories/scripture_repository.dart';
import 'package:reshet_app/data/repositories/translation_repository.dart';
import 'package:reshet_app/database/database_service.dart';
import 'package:reshet_app/ui/scripture_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'translation_workspace_test.dart' show until, field, input;

// 8-2-I의 가상 MAT 문단이 들어 있는 닫힌 시험 사본만 지정한다.
// flutter test --dart-define=PORTABLE_TRIAL=... test/ui/offline_portable_trial.dart
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const path = String.fromEnvironment('PORTABLE_TRIAL');
  final root = Directory(path);
  final source = File('$path/user_data/reshet_work.db');
  final books = Directory('$path/scripture');

  setUpAll(() {
    expect(
      root.isAbsolute && File('$path/reshet.portable').existsSync(),
      isTrue,
    );
    expect(source.existsSync(), isTrue);
    for (final ext in ['-wal', '-shm', '-journal']) {
      expect(File('${source.path}$ext').existsSync(), isFalse);
    }
  });

  test('오프라인 v3 원문 색인의 모든 책을 실제 읽기 경로로 연다', () async {
    final repo = ScriptureRepository(books);
    await repo.open();
    var count = 0;
    for (final edition in readingNames.keys) {
      expect(repo.books(edition), isNotEmpty);
      for (final code in repo.books(edition)) {
        final book = await repo.load(edition, code);
        expect(book.schema, 3);
        expect(book.rows, isNotEmpty);
        count++;
      }
    }
    expect(count, 323);
  });

  group('오프라인 격리 사본', () {
    late Directory temp;
    setUp(() async {
      SharedPreferences.setMockInitialValues({});
      await DatabaseService.initialize();
      temp = await Directory.systemTemp.createTemp('reshet83-');
      await source.copy('${temp.path}/reshet_work.db');
      DatabaseService.setDataRootOverrideForTest(temp.path);
      final db = await DatabaseService.openDatabaseFile();
      expect(
        await FileSystemEntity.identical(File(db.path).parent.path, temp.path),
        isTrue,
      );
    });
    tearDown(() async {
      await DatabaseService.closeDatabase();
      DatabaseService.setDataRootOverrideForTest(null);
      await temp.delete(recursive: true);
    });

    testWidgets('원문 폴더 누락 시 경로 안내와 재시도, 도움말 진입 유지', (t) async {
      final missing = ScriptureRepository(Directory('${temp.path}/scripture'));
      await t.pumpWidget(
        MaterialApp(home: ScriptureScreen(repository: missing)),
      );
      final message = find.text('실행 파일 옆의 scripture 자료를 확인하세요.');
      await until(t, message);
      await t.tap(find.text('다시 읽기'));
      await t.pump();
      await until(t, message);
      expect(find.byTooltip('읽기·번역 도움말'), findsOneWidget);
      await t.pumpWidget(const SizedBox.shrink());
    });

    testWidgets('이동한 사본에서 기존 가상 문단을 열고 개정과 근거를 보존한다', (t) async {
      const repo = TranslationRepository();
      Future<TranslationState> load() async => (await t.runAsync(
        () async => repo.load((await repo.units()).single),
      ))!;
      final before = await load();
      expect(
        (before.head, before.confirmed, before.text.evidence.length),
        (7, 3, 3),
      );
      expect(before.text.ranges.first.book, 'MAT');
      await t.pumpWidget(
        MaterialApp(
          home: ScriptureScreen(repository: ScriptureRepository(books)),
        ),
      );
      await until(t, find.byTooltip('자료 정보'));
      await t.tap(find.byTooltip('내 번역'));
      await until(t, find.text(before.text.body));
      await t.tap(find.text(before.text.body));
      await until(t, field);
      expect(input(t).text, before.text.body);
      await t.pumpWidget(const SizedBox.shrink());
      final after = await load();
      expect(
        (after.head, after.confirmed, after.text.evidence.length),
        (7, 3, 3),
      );
      expect(after.text.body, before.text.body);
    });
  });
}
