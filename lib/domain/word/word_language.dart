/// Language names remain available in the existing display column. These
/// identifiers distinguish standard, user-defined, and unresolved names.
class WordLanguage {
  final String name;
  final String? tag;
  final int? userId;
  final String? source;
  final String? unverifiedTag;

  const WordLanguage.legacy(this.name)
    : tag = null,
      userId = null,
      source = null,
      unverifiedTag = null;

  const WordLanguage.standard(this.name, String this.tag)
    : userId = null,
      source = null,
      unverifiedTag = null;

  const WordLanguage.custom(
    this.name, {
    this.userId,
    this.source,
    this.unverifiedTag,
  }) : tag = null;
}
