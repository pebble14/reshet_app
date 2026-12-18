/// 일반 Dart CLI에서는 Flutter 번들이 없으므로 앱 asset 조회를 거부한다.
abstract interface class AssetBundle {
  Future<String> loadString(String key);
}

AssetBundle get rootBundle =>
    throw UnsupportedError('일반 Dart VM에서는 Flutter 언어 카탈로그를 불러올 수 없습니다.');
