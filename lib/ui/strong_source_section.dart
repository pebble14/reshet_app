import 'strong_number_display.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';

import '../data/repositories/strong_source_repository.dart';
import '../data/repositories/word_repository.dart';
import '../domain/home/home_search_result_display_item.dart';
import '../domain/word/word_detail_like_display_item.dart';

class StrongSourceSection extends StatefulWidget {
  const StrongSourceSection({
    super.key,
    required this.wordId,
    required this.strong,
    required this.detailBuilder,
    this.onReference,
  });

  final ValueChanged<String>? onReference;
  final String wordId;
  final String strong;
  final Widget Function(String, WordDetailLikeDisplayItem) detailBuilder;

  @override
  State<StrongSourceSection> createState() => _StrongSourceSectionState();
}

class _StrongSourceSectionState extends State<StrongSourceSection> {
  Future<List<StrongPiece>?>? _entry;
  bool _opening = false;

  void _notice(String message) {
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(message)));
  }

  Future<String?> _choose(
    String target,
    List<HomeSearchResultDisplayItem> matches,
  ) => showDialog<String>(
    context: context,
    builder: (context) => SimpleDialog(
      title: Text('${displayStrong(target)} · 단어 선택'),
      children: [
        for (final item in matches)
          SimpleDialogOption(
            onPressed: () => Navigator.pop(context, item.wordId),
            child: Text(
              [
                item.representativeSpelling,
                item.representativeTransliteration,
                item.subtitleMeaning,
                item.wordId,
              ].whereType<String>().join(' · '),
            ),
          ),
      ],
    ),
  );

  Future<void> _open(String target) async {
    if (_opening) return;
    _opening = true;
    try {
      final repository = WordRepository();
      final matches = await repository.searchStrongExactMap(
        target,
        limit: 0x7fffffff,
      );
      if (!mounted) return;
      if (matches.isEmpty) {
        _notice('${displayStrong(target)} · 등록된 단어가 없습니다.');
        return;
      }
      final id = matches.length == 1
          ? matches.single.wordId
          : await _choose(target, matches);
      if (!mounted || id == null) return;
      if (id == widget.wordId) {
        _notice('${displayStrong(target)} · 현재 단어입니다.');
        return;
      }
      final item = await repository
          .getWordDetailLikeDisplayItemByIdForDetailScreen(id);
      if (!mounted) return;
      if (item == null ||
          StrongSourceRepository.normalize(item.displayStrongNumber ?? '') !=
              target) {
        _notice('${displayStrong(target)} · 연결된 단어를 확인할 수 없습니다.');
        return;
      }
      final panel = widget.detailBuilder(id, item);
      await Navigator.of(context).push<void>(
        MaterialPageRoute(
          builder: (_) => Scaffold(
            appBar: AppBar(title: Text('${displayStrong(target)} · 단어 상세')),
            body: SafeArea(child: panel),
          ),
        ),
      );
    } catch (_) {
      if (mounted) _notice('${displayStrong(target)} · 단어 조회에 실패했습니다.');
    } finally {
      _opening = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final key = StrongSourceRepository.normalize(widget.strong);
    if (key == null) return const SizedBox.shrink();
    return ExpansionTile(
      title: const Text('Strong 원자료'),
      tilePadding: EdgeInsets.zero,
      childrenPadding: const EdgeInsets.only(bottom: 16),
      expandedCrossAxisAlignment: CrossAxisAlignment.stretch,
      onExpansionChanged: (open) {
        if (open && _entry == null) {
          final entry = const StrongSourceRepository().read(key);
          setState(() {
            _entry = entry;
          });
        }
      },
      children: [
        if (_entry != null)
          FutureBuilder<List<StrongPiece>?>(
            future: _entry,
            builder: (_, snapshot) {
              if (snapshot.hasError) return const Text('원자료를 불러오지 못했습니다.');
              if (snapshot.connectionState != ConnectionState.done) {
                return const LinearProgressIndicator();
              }
              final pieces = snapshot.data;
              if (pieces == null) {
                return Text('${displayStrong(key)} · 해당 판본에 항목이 없습니다.');
              }
              return _SourceText(
                pieces: pieces,
                onOpen: widget.onReference ?? _open,
              );
            },
          ),
        const SizedBox(height: 12),
        Text(
          key.startsWith('H')
              ? 'Open Scriptures Hebrew Bible Project · HebrewStrong.xml · 21c9add · CC BY 4.0'
              : 'Ulrik Sandborg-Petersen · morphgnt · strongsgreek.xml 1.9 · CC0 1.0',
          style: Theme.of(context).textTheme.bodySmall,
        ),
      ],
    );
  }
}

class _SourceText extends StatefulWidget {
  const _SourceText({required this.pieces, required this.onOpen});
  final List<StrongPiece> pieces;
  final ValueChanged<String> onOpen;

  @override
  State<_SourceText> createState() => _SourceTextState();
}

class _SourceTextState extends State<_SourceText> {
  final _links = <String, TapGestureRecognizer>{};

  @override
  void dispose() {
    for (final link in _links.values) {
      link.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final style = TextStyle(
      color: Theme.of(context).colorScheme.primary,
      decoration: TextDecoration.underline,
    );
    return SelectionArea(
      child: Text.rich(
        TextSpan(
          children: [
            for (final part in widget.pieces)
              if (part.target case final String target)
                TextSpan(
                  text: part.text,
                  style: style,
                  mouseCursor: SystemMouseCursors.click,
                  semanticsLabel: '$target 단어 보기',
                  recognizer: _links.putIfAbsent(
                    target,
                    () =>
                        TapGestureRecognizer()
                          ..onTap = () => widget.onOpen(target),
                  ),
                )
              else
                TextSpan(text: part.text),
          ],
        ),
        textDirection: TextDirection.ltr,
        style: const TextStyle(height: 1.55),
      ),
    );
  }
}
