import 'package:flutter/material.dart';

import 'support_dialogs.dart';
import 'readability.dart';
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
      trailing: const Tooltip(
        message: '언어 선택',
        child: Icon(Icons.arrow_drop_down),
      ),
      enabled: onChanged != null,
      onTap: onChanged == null
          ? null
          : () async {
              final request = _loadLanguages();
              final selected = await showDialog<WordLanguage>(
                context: context,
                builder: (_) => WordLanguagePicker(request),
              );
              if (selected != null && context.mounted) onChanged!(selected);
            },
    );
  }
}

typedef LanguageChoices = ({
  LanguageCatalog catalog,
  List<WordLanguage> userLanguages,
});

Future<LanguageChoices> _loadLanguages() async {
  final catalog = await LanguageCatalog.load();
  final userLanguages = await WordRepository().listUserLanguages();
  return (catalog: catalog, userLanguages: userLanguages);
}

class WordLanguagePicker extends StatefulWidget {
  final Future<LanguageChoices> request;
  const WordLanguagePicker(this.request, {super.key});
  @override
  State<WordLanguagePicker> createState() => _LanguagePickerState();
}

class _LanguagePickerState extends State<WordLanguagePicker> {
  final _search = TextEditingController();
  final _name = TextEditingController();
  final _source = TextEditingController();
  final _candidate = TextEditingController();
  bool _adding = false;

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
      insetPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 16),
      titlePadding: const EdgeInsets.fromLTRB(20, 16, 20, 8),
      contentPadding: const EdgeInsets.symmetric(horizontal: 20),
      title: Text(_adding ? '사용자 언어 추가' : '언어 선택'),
      content: SizedBox(
        width: 500,
        height: 420,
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
    padding: const EdgeInsets.symmetric(vertical: 8),
    children: [
      Text('언어명과 출처는 필수입니다.', style: Readability.status(context)),
      const SizedBox(height: 8),
      TextField(
        controller: _name,
        autofocus: true,
        decoration: const InputDecoration(labelText: '언어명'),
        onChanged: (_) => setState(() {}),
      ),
      const SizedBox(height: 12),
      TextField(
        controller: _source,
        decoration: const InputDecoration(labelText: '출처'),
        onChanged: (_) => setState(() {}),
      ),
      const SizedBox(height: 12),
      TextField(
        controller: _candidate,
        decoration: const InputDecoration(labelText: '미확인 태그 (선택)'),
      ),
      const SizedBox(height: 8),
      Text(
        '미확인 태그는 표준 코드와 구분해 표시합니다.',
        style: Theme.of(context).textTheme.bodySmall,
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
          future: widget.request,
          builder: (context, snapshot) {
            if (snapshot.hasError) {
              return PanelMessage(
                title: const Text('언어 목록을 읽을 수 없습니다.'),
                hint: '창을 닫고 다시 열어 주세요.',
                error: snapshot.error,
              );
            }
            final data = snapshot.data;
            if (data == null) {
              return const PanelMessage(
                title: Text('언어 목록을 읽는 중입니다.'),
                loading: true,
              );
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
              return const PanelMessage(
                title: Text('검색 결과가 없습니다.'),
                hint: '다른 언어명이나 코드로 검색해 보세요.',
              );
            }
            return ListView.builder(
              itemCount: candidates.length,
              itemBuilder: (context, index) {
                final language = candidates[index];
                final unverified = language.unverifiedTag ?? '';
                final tag = language.tag;
                return ListTile(
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 4,
                    vertical: 6,
                  ),
                  title: Text(
                    language.name,
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  subtitle: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (tag != null)
                        Text('표준 코드 · $tag', style: Readability.status(context))
                      else ...[
                        Text('사용자 언어', style: Readability.status(context)),
                        if (unverified.isNotEmpty) Text('미확인 태그 · $unverified'),
                        if (language.source?.isNotEmpty == true)
                          Text(
                            '출처 · ${language.source}',
                            style: Readability.technical(context),
                          ),
                      ],
                    ],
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
