import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:reshet_app/database/database_snapshot_service.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });
  const root = String.fromEnvironment('TRANSLATION_TRIAL');
  for (final base in ['work', 'approval']) {
    for (final mode in ['A', 'B']) {
      test('$base $mode 현행 스냅샷의 번역 포함 여부', () async {
        expect(root, isNotEmpty);
        final file = File('$root/$base/$mode/work.db');
        expect(file.existsSync(), isTrue);
        final source = await databaseFactory.openDatabase(
          file.path,
          options: OpenDatabaseOptions(readOnly: true, singleInstance: false),
        );
        addTearDown(source.close);
        final snapshot = await const DatabaseSnapshotService().create(
          sourceDatabase: source,
        );
        addTearDown(snapshot.cleanup);
        final db = await databaseFactory.openDatabase(
          snapshot.file.path,
          options: OpenDatabaseOptions(readOnly: true, singleInstance: false),
        );
        addTearDown(db.close);
        final tables = await db.rawQuery(
          "SELECT name FROM sqlite_master WHERE type='table' AND name GLOB 'translation_*'",
        );
        expect(tables.length, mode == 'A' ? 6 : 0);
        if (mode == 'A') {
          final rows = await db.rawQuery(
            "SELECT count(*) AS n FROM translation_revision WHERE body LIKE 'PRIVATE-72-%'",
          );
          expect(rows.single['n'], 1000);
        }
      });
    }
  }
}
