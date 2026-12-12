import 'package:flutter/material.dart';

import '../data/repositories/word_repository.dart';
import '../domain/word/language_catalog.dart';
import '../domain/word/word_language.dart';

class WordLanguageField extends StatelessWidget {
  final WordLanguage? value;
  final ValueChanged<WordLanguage>? onChanged;

  const WordLanguageField({super.key, required this.value, this.onChanged});

  @override
  Widget build(BuildContext context) {
    return ListTile(
      contentPadding: EdgeInsets.zero,
      title: Text(value?.name.isNotEmpty == true ? value!.name : '언어 선택'),
      subtitle: Text(
        value?.tag ??
            (value?.userId != null || value?.source != null
                ? '사용자 언어'
                : value == null
                ? '코드 또는 이름으로 검색'
                : '기존 언어명 · 표준 태그 미확정'),
      ),
      trailing: const Icon(Icons.arrow_drop_down),
      enabled: onChanged != null,
      onTap: onChanged == null
          ? null
          : () async {
              final selected = await showDialog<WordLanguage>(
                context: context,
                builder: (_) => const _LanguagePicker(),
              );
              if (selected != null && context.mounted) onChanged!(selected);
            },
    );
  }
}

class _LanguagePicker extends StatefulWidget {
  const _LanguagePicker();

  @override
  State<_LanguagePicker> createState() => _LanguagePickerState();
}

class _LanguagePickerState extends State<_LanguagePicker> {
  final _search = TextEditingController();
  final _name = TextEditingController();
  final _source = TextEditingController();
  final _candidate = TextEditingController();
  late final _data = _load();
  bool _adding = false;

  Future<({LanguageCatalog catalog, List<WordLanguage> userLanguages})>
  _load() async {
    final catalog = await LanguageCatalog.load();
    final userLanguages = await WordRepository().listUserLanguages();
    return (catalog: catalog, userLanguages: userLanguages);
  }

  @override
  void dispose() {
    _search.dispose();
    _name.dispose();
    _source.dispose();
    _candidate.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(_adding ? '사용자 언어 추가' : '언어 선택'),
      content: SizedBox(
        width: 460,
        height: 350,
        child: _adding ? _buildEntryForm() : _buildResults(),
      ),
      actions: [
        TextButton(
          onPressed: () {
            if (_adding) {
              setState(() => _adding = false);
            } else {
              Navigator.pop(context);
            }
          },
          child: Text(_adding ? '검색으로 돌아가기' : '취소'),
        ),
        if (_adding)
          FilledButton(
            onPressed: _name.text.trim().isEmpty || _source.text.trim().isEmpty
                ? null
                : () => Navigator.pop(
                    context,
                    WordLanguage.custom(
                      _name.text.trim(),
                      source: _source.text.trim(),
                      unverifiedTag: _candidate.text.trim(),
                    ),
                  ),
            child: const Text('이 언어 사용'),
          )
        else
          TextButton(
            onPressed: () => setState(() => _adding = true),
            child: const Text('직접 추가'),
          ),
      ],
    );
  }

  Widget _buildEntryForm() => ListView(
    children: [
      TextField(
        controller: _name,
        autofocus: true,
        decoration: const InputDecoration(labelText: '언어명'),
        onChanged: (_) => setState(() {}),
      ),
      TextField(
        controller: _source,
        decoration: const InputDecoration(labelText: '출처'),
        onChanged: (_) => setState(() {}),
      ),
      TextField(
        controller: _candidate,
        decoration: const InputDecoration(labelText: '미확인 태그 (선택)'),
      ),
    ],
  );

  Widget _buildResults() => Column(
    children: [
      TextField(
        autofocus: true,
        controller: _search,
        decoration: const InputDecoration(
          labelText: '언어명 또는 코드',
          prefixIcon: Icon(Icons.search),
        ),
        onChanged: (_) => setState(() {}),
      ),
      Expanded(
        child: FutureBuilder(
          future: _data,
          builder: (context, snapshot) {
            if (snapshot.hasError) {
              return const Center(child: Text('언어 목록을 읽을 수 없습니다.'));
            }
            final data = snapshot.data;
            if (data == null) {
              return const Center(child: CircularProgressIndicator());
            }
            final query = _search.text.trim().toLowerCase();
            final candidates = [
              ...data.userLanguages.where(
                (language) =>
                    language.name.toLowerCase().contains(query) ||
                    (language.unverifiedTag ?? '').toLowerCase().contains(
                      query,
                    ),
              ),
              for (final language in data.catalog.search(query))
                if (language.canAssign)
                  WordLanguage.standard(language.displayName, language.code),
            ];
            if (candidates.isEmpty) {
              return const Center(child: Text('검색 결과가 없습니다.'));
            }
            return ListView.builder(
              itemCount: candidates.length,
              itemBuilder: (context, index) {
                final language = candidates[index];
                final unverified = language.unverifiedTag ?? '';
                return ListTile(
                  title: Text(language.name),
                  subtitle: Text(
                    language.tag ??
                        (unverified.isEmpty
                            ? '사용자 언어 · ${language.source}'
                            : '미확인 태그 $unverified · ${language.source}'),
                  ),
                  onTap: () => Navigator.pop(context, language),
                );
              },
            );
          },
        ),
      ),
    ],
  );
}
