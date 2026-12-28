import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:reshet_app/data/models/translation_export.dart';
import 'package:reshet_app/data/repositories/scripture_repository.dart';
import 'package:reshet_app/database/approved_content_sha256.dart';
import 'package:reshet_app/database/database_backup_service.dart';
import 'package:reshet_app/database/database_service.dart';
import 'package:reshet_app/ui/reader_word_sheet.dart';
import 'package:reshet_app/ui/scripture_screen.dart';
import 'package:reshet_app/ui/translation_workspace.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import '../database/translation_backup_test.dart' show writer;
import 'translation_export_test.dart' show render, repo;
import 'translation_research_test.dart' show tap;
import 'translation_workspace_test.dart' show field, input, until;

// 8-6 완료 사본의 절대 경로를 PORTABLE_TRIAL로 지정한다.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const path = String.fromEnvironment('PORTABLE_TRIAL');
  late Directory temp;
  late File source;
  late String original;
  setUp(() async {
    expect(Directory(path).isAbsolute, isTrue);
    expect(File('$path/reshet.portable').existsSync(), isTrue);
    source = File('$path/user_data/reshet_work.db');
    for (final suffix in ['-wal', '-shm', '-journal']) {
      expect(File('${source.path}$suffix').existsSync(), isFalse);
    }
    original = await ApprovedContentSha256.file(source);
    SharedPreferences.setMockInitialValues({});
    await DatabaseService.initialize();
    temp = await Directory.systemTemp.createTemp('reshet87-');
    addTearDown(() async {
      await DatabaseService.closeDatabase();
      DatabaseService.setDataRootOverrideForTest(null);
      await temp.delete(recursive: true);
      expect(await ApprovedContentSha256.file(source), original);
    });
    final dir = await Directory('${temp.path}/user_data').create();
    final work = await source.copy('${dir.path}/reshet_work.db');
    DatabaseService.setDataRootOverrideForTest(dir.path);
    final db = await DatabaseService.openDatabaseFile();
    expect(await FileSystemEntity.identical(db.path, work.path), isTrue);
  });

  Future<List<String>> approvals(Database db) async {
    final hashes = <String>[];
    for (final table in [
      'RESEARCH_SOURCE',
      'RESEARCH_SUBJECT',
      'RESEARCH_DECISION',
      'RESEARCH_MEANING_SNAPSHOT',
      'RESEARCH_RELATION_SNAPSHOT',
    ]) {
      final rows = (await db.query(table)).map(jsonEncode).toList()..sort();
      hashes.add(ApprovedContentSha256.bytes(utf8.encode(jsonEncode(rows))));
    }
    return hashes;
  }

  testWidgets('8-6 문단 열기 → 용례 왕복 → 이어 쓰기 → 재시작·내보내기·백업', (t) async {
    await t.binding.setSurfaceSize(const Size(1280, 800));
    addTearDown(() => t.binding.setSurfaceSize(null));
    final before = (await t.runAsync(
      () async => repo.load((await repo.units()).single),
    ))!;
    expect(
      (before.head, before.confirmed, before.text.evidence.length),
      (15, 10, 3),
    );
    expect(before.text.body, endsWith('작업 재개 확인'));
    final hashes = await t.runAsync(
      () async => approvals(await DatabaseService.openDatabaseFile()),
    );
    Future<void> resume(String text) async {
      await t.pumpWidget(
        MaterialApp(
          home: ScriptureScreen(
            repository: ScriptureRepository(Directory('$path/scripture')),
          ),
        ),
      );
      await until(t, find.byTooltip('자료 정보'));
      await tap(t, find.byTooltip('내 번역'));
      await until(t, find.text(text));
      await tap(t, find.text(text));
      await until(t, field);
      expect(input(t).text, text);
    }

    await resume(before.text.body);
    await tap(t, find.byTooltip('채택 원문으로 이동'));
    final reader = t
        .widget<TranslationWorkspace>(find.byType(TranslationWorkspace))
        .reader;
    await until(
      t,
      find.byWidgetPredicate(
        (w) =>
            w is TranslationWorkspace &&
            w.reader.state.panes.first.book.edition == 'RP' &&
            w.reader.state.panes.first.book.code == 'MAT',
      ),
    );
    await reader.select(0, 0, start: 0, end: 1);
    await t.pumpAndSettle();
    await tap(t, find.textContaining('단어 정보 ·'));
    await until(t, find.text('전체 용례'));
    await tap(t, find.text('전체 용례'));
    await until(t, find.byType(ListTile).hitTestable());
    await tap(t, find.byType(ListTile).hitTestable());
    await until(t, find.text('번역 근거에 추가'));
    await tap(t, find.text('닫기'));
    await t.pageBack();
    await until(t, find.byType(ReaderWordSheet));
    Navigator.pop(t.element(find.byType(ReaderWordSheet)));
    await until(t, find.text('번역 근거 · 3'));
    expect(input(t).text, before.text.body);
    final next = '${before.text.body}\n인수 자동 확인';
    await t.enterText(field, next);
    await tap(t, find.text('저장'));
    await until(t, find.text('직접 저장됨'));
    await t.pumpWidget(const SizedBox.shrink());
    await t.runAsync(DatabaseService.closeDatabase);
    await resume(next);
    await t.pumpWidget(const SizedBox.shrink());
    await t.runAsync(() async {
      final saved = (await repo.load(before.unit))!;
      expect(
        (saved.head, saved.confirmed, saved.text.evidence.length),
        (16, 10, 3),
      );
      final db = await DatabaseService.openDatabaseFile();
      expect(await approvals(db), hashes);
      final list = await repo.exportUnits(unit: before.unit);
      for (final confirmed in [true, false]) {
        final doc = render(list, ExportStyle.plain, confirmed: confirmed);
        final file = await repo.saveMarkdown(
          '${temp.path}/$confirmed.md',
          doc.content,
        );
        final result = await File(file).readAsString();
        expect(result, doc.content);
        expect(result.contains('인수 자동 확인'), !confirmed);
      }
      final backup = '${temp.path}/인수.db';
      expect(
        await DatabaseBackupService(
          destinationWriter: writer(backup),
        ).createBackup(),
        isA<BackupSucceeded>(),
      );
      final copy = await databaseFactoryFfi.openDatabase(
        backup,
        options: OpenDatabaseOptions(readOnly: true, singleInstance: false),
      );
      try {
        expect(
          (await copy.rawQuery('PRAGMA integrity_check')).single.values.single,
          'ok',
        );
        expect(await copy.rawQuery('PRAGMA foreign_key_check'), isEmpty);
        expect(await approvals(copy), hashes);
        for (final table in [
          'TRANSLATION_META',
          'TRANSLATION_UNIT',
          'TRANSLATION_REVISION',
          'TRANSLATION_RANGE',
          'TRANSLATION_EVIDENCE',
          'TRANSLATION_DRAFT',
        ]) {
          expect(await copy.query(table), await db.query(table), reason: table);
        }
      } finally {
        await copy.close();
      }
    });
  });
}
