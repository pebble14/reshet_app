class ApprovalCaption {
  final String? spelling, transliteration, pronunciation, language, meaning;
  const ApprovalCaption({
    this.spelling,
    this.transliteration,
    this.pronunciation,
    this.language,
    this.meaning,
  });

  String get title {
    final reading = _first([transliteration, pronunciation]);
    final parts = [
      spelling?.trim(),
      reading,
    ].whereType<String>().where((s) => s.isNotEmpty).toSet();
    return parts.isEmpty ? '표기 없음' : parts.join(' · ');
  }

  String subtitle([String? preview]) => [
    if (language?.trim().isNotEmpty == true) language!.trim(),
    _first([preview, meaning]) ?? '의미 없음',
  ].join(' · ');

  static String? _first(List<String?> values) => values
      .whereType<String>()
      .map((s) => s.trim())
      .where((s) => s.isNotEmpty)
      .firstOrNull;
}
