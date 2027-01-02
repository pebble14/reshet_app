import 'dart:io';

import 'package:path/path.dart' as p;

/// 개발·초기화·배포 작업에서 개인 저장소와 그 별칭을 거부한다.
/// 설정 파일이 없어도 개인 경로 보호는 유지한다.
abstract final class ResearchPathGuard {
  static String? get personalRoot {
    final home =
        Platform.environment[Platform.isWindows ? 'USERPROFILE' : 'HOME'];
    if (home == null || home.isEmpty) {
      if (Platform.isWindows) throw StateError('개인 폴더를 확인할 수 없습니다.');
      return null;
    }
    return p.join(home, 'Reshet');
  }

  static String _resolved(String path) {
    final parts = <String>[];
    var current = p.normalize(p.absolute(path));
    while (FileSystemEntity.typeSync(current, followLinks: false) ==
        FileSystemEntityType.notFound) {
      parts.insert(0, p.basename(current));
      final parent = p.dirname(current);
      if (parent == current) throw StateError('사용할 수 없는 경로입니다.');
      current = parent;
    }
    return p.joinAll([File(current).resolveSymbolicLinksSync(), ...parts]);
  }

  static void check(String path, {String? root}) {
    if (Platform.isAndroid || Platform.isIOS) return;
    final base = root ?? personalRoot;
    if (base == null) return;
    final resolved = _resolved(path);
    final private = _resolved(base);
    final original = p.join(base, 'Portable', 'user_data', 'reshet_work.db');
    if (p.isWithin(base, p.absolute(path)) ||
        p.equals(private, resolved) ||
        p.isWithin(private, resolved) ||
        (File(original).existsSync() &&
            File(path).existsSync() &&
            FileSystemEntity.identicalSync(original, path))) {
      throw StateError('개인 연구 경로를 개발·초기화·배포에 사용할 수 없습니다.');
    }
  }

  static void checkOpen(String path, {required bool development}) {
    if (!Platform.isWindows) return;
    if (development) {
      check(path);
      return;
    }
    final base = personalRoot!;
    final portable = p.join(base, 'Portable');
    final exe = Platform.resolvedExecutable;
    final expected = p.join(portable, 'user_data', 'reshet_work.db');
    if (p.equals(_resolved(p.dirname(exe)), _resolved(portable))) {
      if (!p.equals(exe, p.join(portable, 'study.exe')) ||
          !File(p.join(portable, 'reshet.portable')).existsSync() ||
          !p.equals(path, expected) ||
          !p.equals(_resolved(path), expected) ||
          !File(expected).existsSync()) {
        throw StateError('연구 원본과 포터블 표식을 확인하세요. 새 DB 생성 중단.');
      }
    } else {
      check(path);
    }
  }
}
