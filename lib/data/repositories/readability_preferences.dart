import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';
import 'reader_preferences.dart';

class ReadingSizes {
  static const levels = [90, 100, 115, 130, 150];
  final int general, original, translation;
  const ReadingSizes({
    this.general = 100,
    this.original = 21,
    this.translation = 20,
  });
  double get factor => general / 100;
  ReadingSizes withValues({int? general, int? original, int? translation}) =>
      ReadingSizes(
        general: general ?? this.general,
        original: original ?? this.original,
        translation: translation ?? this.translation,
      );
}

class ReadabilityPreferences {
  static const key = 'readability.sizes.v1';
  Future<ReadingSizes> load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.get(key);
      if (raw is String) {
        final data = jsonDecode(raw);
        if (data is Map) {
          final g = data['general'],
              o = data['original'],
              t = data['translation'];
          return ReadingSizes(
            general: g is int && ReadingSizes.levels.contains(g) ? g : 100,
            original: o is int && o >= 15 && o <= 35 ? o : 21,
            translation: t is int && t >= 16 && t <= 32 && t.isEven ? t : 20,
          );
        }
      }
    } catch (_) {
      /* 기존 원문 설정을 확인한다. */
    }
    try {
      final position = await ReaderPreferences().read();
      if (position != null) {
        final n = jsonDecode(position)['size'];
        if (n is num && n.isFinite) {
          return ReadingSizes(original: n.round().clamp(15, 35));
        }
      }
    } catch (_) {
      /* 손상된 위치 기록은 변경하지 않는다. */
    }
    return const ReadingSizes();
  }

  Future<bool> save(ReadingSizes s) async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.setString(
      key,
      jsonEncode({
        'general': s.general,
        'original': s.original,
        'translation': s.translation,
      }),
    );
  }
}
