import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:reshet_app/data/models/translation.dart';
import 'package:reshet_app/data/models/translation_export.dart';
import 'package:reshet_app/database/database_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'translation_export_test.dart' show fixture, render, repo;

// 8-4-G 시험 DB를 복사한 격리 프로젝트에서만 명시적으로 실행한다.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('기존 문단과 별개로 개정·복구·재확정하고 두 판본을 내보낸다', () async {
    SharedPreferences.setMockInitialValues({});
    await DatabaseService.initialize();
    final root = await Directory('build').createTemp('trial85_');
    final dir = await Directory('${root.path}/data').create();
    const input = String.fromEnvironment('TRIAL85_COPY');
    expect(input, isNotEmpty);
    final file = await File(input).copy('${dir.path}/reshet_work.db');
    DatabaseService.setDataRootOverrideForTest(dir.absolute.path);
    addTearDown(() async {
      await DatabaseService.closeDatabase();
      DatabaseService.setDataRootOverrideForTest(null);
      await root.delete(recursive: true);
    });
    final db = await DatabaseService.openDatabaseFile();
    expect(await FileSystemEntity.identical(db.path, file.path), isTrue);
    final old = (await repo.units('MAT')).single;
    final original = (await repo.load(old))!;
    expect(
      (original.head, original.confirmed, original.text.evidence.length),
      (7, 3, 3),
    );
    final history = await repo.history(old);
    final id = repo.newUnit();
    final first = fixture('시험 첫 줄\n마지막 글자 끝');
    final edit = fixture('개정한 문장');
    var state = await repo.save(id, 0, first, TranslationStatus.draft);
    Future<void> save(TranslationText text, TranslationStatus status) async {
      state = await repo.save(id, state.generation, text, status);
    }

    await save(first, TranslationStatus.review);
    await save(first, TranslationStatus.confirmed);
    await save(edit, TranslationStatus.draft);
    final units = await repo.exportUnits(unit: id);
    for (final style in ExportStyle.values) {
      for (final confirmed in [true, false]) {
        final preview = render(units, style, confirmed: confirmed);
        final path = await repo.saveMarkdown(
          '${root.absolute.path}/${style.name}-$confirmed.md',
          preview.content,
        );
        final body = await File(path).readAsString();
        expect(body, preview.content);
        expect(body.contains('시험 첫 줄  \n마지막 글자 끝'), confirmed);
        expect(body.contains(edit.body), !confirmed);
        expect(body, isNot(contains('비공개')));
      }
    }
    state = await repo.restore(state, 3);
    expect((state.head, state.confirmed, state.text.body), (5, 3, first.body));
    await save(state.text, TranslationStatus.review);
    await save(state.text, TranslationStatus.confirmed);
    await DatabaseService.closeDatabase();
    final reopened = (await repo.load(id))!;
    expect((reopened.head, reopened.confirmed), (7, 7));
    final revisions = await repo.history(id);
    expect(revisions.length, 7);
    expect(revisions[2].restoredFrom, 3);
    expect(revisions[3].text.body, edit.body);
    expect((await repo.load(old))!.generation, original.generation);
    expect(
      (await repo.history(old)).map((r) => TranslationCodec.draft(r.text)),
      history.map((r) => TranslationCodec.draft(r.text)),
    );
    final check = await DatabaseService.openDatabaseFile();
    expect(
      (await check.rawQuery('PRAGMA integrity_check')).single.values.single,
      'ok',
    );
    expect(await check.rawQuery('PRAGMA foreign_key_check'), isEmpty);
  });
}
