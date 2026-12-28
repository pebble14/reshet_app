import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;
import 'database_service.dart';

/// 앱 자료와 기존 파일을 건드리지 않고 새 파일로 저장한다.
Future<String> writeVerifiedFile(
  String path,
  Uint8List bytes, {
  required String extension,
  List<String> protectedDirectories = const [],
}) async {
  final parent = await Directory(
    p.dirname(p.absolute(path)),
  ).resolveSymbolicLinks();
  final name = p.basename(path);
  if (name.contains(':') || p.extension(name).toLowerCase() != extension) {
    throw StateError('$extension 확장자를 사용하세요.');
  }
  final target = File(p.join(parent, name));
  for (final folder in [
    await DatabaseService.dataDirectoryPath(),
    ...protectedDirectories,
  ]) {
    final directory = Directory(folder);
    if (!await directory.exists()) continue;
    final protected = await directory.resolveSymbolicLinks();
    if (p.equals(protected, target.path) ||
        p.isWithin(protected, target.path)) {
      throw StateError('앱 데이터 폴더 밖에 저장하세요.');
    }
  }
  await target.create(exclusive: true);
  try {
    await target.writeAsBytes(bytes, flush: true);
    if (!listEquals(bytes, await target.readAsBytes())) {
      throw StateError('저장한 파일의 내용이 일치하지 않습니다.');
    }
    return target.path;
  } catch (_) {
    try {
      await target.delete();
    } on FileSystemException catch (_) {}
    rethrow;
  }
}
