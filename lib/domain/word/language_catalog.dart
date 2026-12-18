import 'dart:convert';

import 'language_catalog_bundle_io.dart'
    if (dart.library.ui) 'package:flutter/services.dart'
    show AssetBundle, rootBundle;

class CatalogLanguage {
  final String code;
  final String displayName;
  final List<String> names;
  final String? scope;
  final String? preferredCode;
  final bool deprecated;
  final String _searchText;

  CatalogLanguage._({
    required this.code,
    required this.displayName,
    required this.names,
    required this.scope,
    required this.preferredCode,
    required this.deprecated,
  }) : _searchText = [code, displayName, ...names].join('\n').toLowerCase();

  bool get canAssign => scope != 'private-use' && !code.contains('..');
}

class LanguageCatalog {
  static const assetPath = 'assets/lexical_languages.json';
  final String registryDate;
  final Map<String, CatalogLanguage> _byCode;

  LanguageCatalog._(this.registryDate, Map<String, CatalogLanguage> byCode)
    : _byCode = Map.unmodifiable(byCode);

  static LanguageCatalog? _bundledCatalog;

  static Future<LanguageCatalog> load({AssetBundle? bundle}) async {
    if (bundle != null) return _loadFrom(bundle);
    return _bundledCatalog ??= await _loadFrom(rootBundle);
  }

  static Future<LanguageCatalog> _loadFrom(AssetBundle bundle) async =>
      LanguageCatalog.fromJson(await bundle.loadString(assetPath));

  List<String> exactLanguageCodes(String input) {
    final query = input.trim().toLowerCase();
    if (query.isEmpty) return const [];
    return [
      for (final language in _byCode.values)
        if (language.canAssign &&
            (language.code == query ||
                language.displayName.toLowerCase() == query ||
                language.names.any((name) => name.toLowerCase() == query)))
          language.code,
    ];
  }

  factory LanguageCatalog.fromJson(String raw) {
    final payload = jsonDecode(raw) as Map<String, Object?>;
    final byCode = <String, CatalogLanguage>{};
    for (final rawEntry in payload['languages'] as List) {
      final entry = rawEntry as Map<String, Object?>;
      final code = entry['code'] as String;
      final ianaNames = (entry['iana_names'] as List).cast<String>();
      final aliases =
          (entry['search_aliases'] as List?)?.cast<String>() ??
          const <String>[];
      final display = entry['name_ko'] as String? ?? ianaNames.first;
      if (byCode.containsKey(code)) throw FormatException('중복된 언어 코드: $code');
      byCode[code] = CatalogLanguage._(
        code: code,
        displayName: display,
        names: List.unmodifiable([...ianaNames, ...aliases]),
        scope: entry['scope'] as String?,
        preferredCode: entry['preferred_code'] as String?,
        deprecated: entry['deprecated'] != null,
      );
    }
    return LanguageCatalog._(payload['registry_date'] as String, byCode);
  }

  CatalogLanguage? operator [](String code) =>
      _byCode[code.trim().toLowerCase()];

  List<CatalogLanguage> search(String input) {
    final query = input.trim().toLowerCase();
    final results = _byCode.values
        .where((entry) => entry._searchText.contains(query))
        .toList();
    if (query.isNotEmpty) {
      final exact = this[query];
      if (exact != null) {
        results.remove(exact);
        results.insert(0, exact);
      }
    }
    return List.unmodifiable(results);
  }
}
