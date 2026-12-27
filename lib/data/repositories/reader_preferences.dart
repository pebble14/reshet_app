import 'package:shared_preferences/shared_preferences.dart';

class ReaderPreferences {
  static const _key = 'scripture.position.v2';
  static Future<void> _pending = Future.value();
  Future<String?> read() async {
    await _pending;
    return (await SharedPreferences.getInstance()).getString(_key);
  }

  Future<void> write(String snapshot) {
    final task = _pending.then((_) async {
      final prefs = await SharedPreferences.getInstance();
      if (!await prefs.setString(_key, snapshot)) throw StateError('위치 저장 실패');
    });
    _pending = task.catchError((Object _) {});
    return task;
  }
}
