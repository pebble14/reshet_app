import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:reshet_app/database/approved_content_sha256.dart';
import 'package:reshet_app/database/database_service.dart';
import 'package:reshet_app/database/seed_release_service.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory root;
  late File work, seed;
  late SeedReleaseService service;
  const expected = {
    'code': 'strong_reference',
    'category_code': 'unspecified',
    'label': 'Strong 원자료 참조',
    'description': 'Strong 원자료의 참조를 바탕으로 한 연구 전 탐색용 연결',
    'sort_order': 2,
  };
  Future<void> update(File file, Future<void> Function(Database) action) async {
    final db = await databaseFactory.openDatabase(file.path);
    try {
      await action(db);
    } finally {
      await db.close();
    }
  }

  Future<void> define(File file, Map<String, Object> row) =>
      update(file, (db) async {
        await db.delete(
          'RELATION_TYPE',
          where: 'code=?',
          whereArgs: ['strong_reference'],
        );
        await db.insert('RELATION_TYPE', row);
      });
  Future<List<String>> originals() async => [
    await ApprovedContentSha256.file(work),
    await ApprovedContentSha256.file(seed),
  ];
  Future<File> promote(File report) async => service.promote(
    report,
    expectedReportSha256: await ApprovedContentSha256.file(report),
  );
  setUpAll(DatabaseService.initialize);
  setUp(() async {
    root = await Directory.systemTemp.createTemp('ref_seed_');
    final data = await Directory(p.join(root.path, 'data')).create();
    seed = await File(
      'data/reshet_seed.db',
    ).copy(p.join(data.path, 'reshet_seed.db'));
    work = await seed.copy(p.join(data.path, 'reshet_work.db'));
    service = SeedReleaseService(root.path);
  });
  tearDown(() async {
    await root.delete(recursive: true);
  });

  test('누락된 공식 정의 한 행만 추가하고 원본과 관계를 유지한다', () async {
    expect(DatabaseService.strongReferenceTypeRow, expected);
    for (final f in [work, seed]) {
      await update(f, (db) async {
        await db.delete(
          'RELATION_TYPE',
          where: 'code=?',
          whereArgs: ['strong_reference'],
        );
      });
    }
    final before = await originals();
    final report = await service.prepare();
    final info = jsonDecode(await report.readAsString());
    expect(info['strong_reference_added'], true);
    expect(info['strong_reference_definition'], expected);
    expect(info['diff']['RELATION_TYPE']['added'], [expected]);
    for (final key in ['added', 'removed', 'changed']) {
      expect(info['diff']['WORD_RELATION'][key], isEmpty);
    }
    expect(
      await File(p.join(report.parent.path, 'summary.txt')).readAsString(),
      contains('strong_reference'),
    );
    expect(await originals(), before);
  });
  test('이미 정의가 일치하면 다시 넣지 않는다', () async {
    await define(seed, expected);
    await define(work, expected);
    final before = await originals();
    final report = await service.prepare();
    final info = jsonDecode(await report.readAsString());
    expect(info['strong_reference_added'], false);
    for (final key in ['added', 'removed', 'changed']) {
      expect(info['diff']['RELATION_TYPE'][key], isEmpty);
    }
    expect(await originals(), before);
  });
  for (final target in ['work', 'seed']) {
    test('$target 정의 충돌 시 덮어쓰기 거부', () async {
      await define(target == 'work' ? work : seed, {
        ...expected,
        'sort_order': 99,
      });
      final before = await originals();
      await expectLater(
        service.prepare(),
        throwsA(predicate((e) => e.toString().contains('strong_reference'))),
      );
      expect(await originals(), before);
    });
  }
  test('목록이 없어도 변조한 보고서와 후보의 승격을 거부한다', () async {
    final before = await originals();
    final report = await service.prepare();
    final info = jsonDecode(await report.readAsString());
    final candidate = File(p.join(report.parent.path, 'candidate.db'));
    final added = info['strong_reference_added'] as bool;
    info['strong_reference_added'] = !added;
    await report.writeAsString(jsonEncode(info));
    await expectLater(promote(report), throwsStateError);
    info['strong_reference_added'] = added;
    for (final sql in [
      "UPDATE RELATION_TYPE SET sort_order=91 WHERE code='strong_reference'",
      "DELETE FROM RELATION_TYPE WHERE code='strong_reference'",
      "UPDATE RELATION_TYPE SET sort_order=97 WHERE code!='strong_reference'",
    ]) {
      await define(candidate, expected);
      await update(candidate, (db) => db.execute(sql));
      info['candidate_sha256'] = await ApprovedContentSha256.file(candidate);
      await report.writeAsString(jsonEncode(info));
      await expectLater(promote(report), throwsStateError);
      expect(await originals(), before);
    }
  });
}
