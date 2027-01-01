import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:reshet_app/database/database_service.dart';
import 'package:reshet_app/database/database_restore_service.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

class _Fail extends IoRestoreFileOperations {
  final bool afterMove;
  const _Fail(this.afterMove);
  @override
  Future<void> copyWithFlush(String sourcePath, String destinationPath) async {
    if (!afterMove && destinationPath.endsWith('.staged.db')) {
      await File(destinationPath).writeAsBytes([1]);
      throw const FileSystemException('시험용 복사 실패');
    }
    return super.copyWithFlush(sourcePath, destinationPath);
  }

  @override
  Future<void> rename(String sourcePath, String destinationPath) async {
    if (afterMove && sourcePath.endsWith('.staged.db')) {
      throw const FileSystemException('시험용 교체 실패');
    }
    return super.rename(sourcePath, destinationPath);
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory dir;
  late File seed;
  setUpAll(DatabaseService.initialize);
  setUp(() async {
    dir = await Directory.systemTemp.createTemp('reshet-q4-reset-');
    DatabaseService.setDataRootOverrideForTest(dir.path);
    seed = await File('data/reshet_seed.db').copy('${dir.path}/reshet_seed.db');
    final db = await DatabaseService.openDatabaseFile();
    expect(
      await FileSystemEntity.identical(File(db.path).parent.path, dir.path),
      isTrue,
    );
    await db.execute('CREATE TABLE keep_marker (val INTEGER)');
    await db.insert('keep_marker', {'val': 42});
  });
  tearDown(() async {
    await DatabaseService.closeDatabase();
    DatabaseService.setDataRootOverrideForTest(null);
    await dir.delete(recursive: true);
  });
  Future<void> intact(Database db) async {
    expect((await db.query('keep_marker')).single['val'], 42);
    expect(
      (await db.rawQuery('pragma integrity_check')).single.values.single,
      'ok',
    );
    expect(await db.rawQuery('pragma foreign_key_check'), isEmpty);
  }

  for (final moved in [false, true]) {
    test(
      '영구 백업 끄기 · ${moved ? "원본 이동 후 교체" : "후보 복사"} 실패 시 이전 자료 보존',
      () async {
        final result = await DatabaseRestoreService(
          fileOperations: _Fail(moved),
        ).resetLocalSeed(seed, backup: false);
        expect(result, isA<RestoreFailed>());
        expect(
          (result as RestoreFailed).stage,
          moved ? RestoreFailureStage.replacement : RestoreFailureStage.staging,
        );
        expect(
          result.rollbackStatus,
          moved
              ? RestoreRollbackStatus.succeeded
              : RestoreRollbackStatus.notRequired,
        );
        await intact(await DatabaseService.openDatabaseFile());
        expect(Directory('${dir.path}/backups').existsSync(), false);
      },
    );
  }
  test('손상 seed 거부 시 기존 DB 보존', () async {
    await seed.writeAsBytes([1, 2, 3], flush: true);
    await expectLater(
      DatabaseService.resetToSeed(backup: false),
      throwsStateError,
    );
    await intact(await DatabaseService.openDatabaseFile());
  });
  test('정상 초기화 보존본에 작업 내용 유지', () async {
    await DatabaseService.resetToSeed();
    final live = await DatabaseService.openDatabaseFile();
    expect(
      await live.rawQuery(
        "SELECT name FROM sqlite_master WHERE name='keep_marker'",
      ),
      isEmpty,
    );
    final path = (await Directory('${dir.path}/backups').list().single).path;
    final copy = await databaseFactoryFfi.openDatabase(
      path,
      options: OpenDatabaseOptions(readOnly: true),
    );
    try {
      await intact(copy);
    } finally {
      await copy.close();
    }
  });
}
