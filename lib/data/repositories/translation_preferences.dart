import 'package:shared_preferences/shared_preferences.dart';

class TranslationPreferences {
  // 직접 저장된 개정의 편집 위치만 기억한다. 초안과 본문은 DB에서 복구한다.
  Future<void> saveCaret(
    String unit,
    int generation,
    int anchor,
    int cursor,
  ) async {
    final prefs = await SharedPreferences.getInstance();
    final ok = await prefs.setString(
      'translation.caret.$unit',
      '$generation,$anchor,$cursor',
    );
    if (!ok) throw StateError('위치 저장 실패');
  }

  Future<(int, int)?> caret(String unit, int generation) async {
    final prefs = await SharedPreferences.getInstance();
    final parts = prefs.getString('translation.caret.$unit')?.split(',');
    if (parts == null || parts.length != 3 || parts.first != '$generation') {
      return null;
    }
    return (int.parse(parts[1]), int.parse(parts[2]));
  }
}
