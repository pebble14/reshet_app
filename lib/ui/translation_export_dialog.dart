import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';
import 'readability.dart';
import '../data/models/translation_export.dart';
import 'reader_book_names.dart';
import 'translation_controller.dart';

Future<String?> chooseMarkdown(String name) async {
  final location = await getSaveLocation(
    suggestedName: name,
    acceptedTypeGroups: const [
      XTypeGroup(label: 'Markdown', extensions: ['md']),
    ],
  );
  return location?.path;
}

Future<void> openTranslationExport(
  BuildContext context,
  TranslationController c, {
  String? unit,
  String? book,
}) async {
  try {
    final units = await c.exportUnits(unit: unit, book: book);
    if (!context.mounted) return;
    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (_) => TranslationExportDialog(
        controller: c,
        units: units,
        scope: unit != null
            ? '현재 문단'
            : book == null
            ? '전체 문단'
            : '${readerBookName(book)} · $book',
      ),
    );
  } catch (_) {
    if (context.mounted) {
      await showDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('번역 자료를 불러오지 못했습니다.'),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('닫기'),
            ),
          ],
        ),
      );
    }
  }
}

class TranslationExportDialog extends StatefulWidget {
  const TranslationExportDialog({
    super.key,
    required this.controller,
    required this.units,
    required this.scope,
    this.pick = chooseMarkdown,
  });
  final TranslationController controller;
  final List<ExportUnit> units;
  final String scope;
  final Future<String?> Function(String) pick;
  @override
  State<TranslationExportDialog> createState() => _ExportState();
}

class _ExportState extends State<TranslationExportDialog> {
  bool confirmed = true, notes = false, saving = false;
  ExportStyle style = ExportStyle.plain;
  String? error, saved;
  late MarkdownPreview preview = _render();
  MarkdownPreview _render() => renderTranslation(
    widget.units,
    confirmed: confirmed,
    style: style,
    notes: notes,
    name: readerBookName,
  );
  void change(VoidCallback update) => setState(() {
    update();
    preview = _render();
    error = null;
  });
  Future<void> save() async {
    if (saving || preview.count == 0) return;
    setState(() {
      saving = true;
      error = null;
    });
    try {
      final name =
          'Reshet_${confirmed ? '확정본' : '작업본'}_${style.label}_${DateTime.now().millisecondsSinceEpoch}.md';
      final path = await widget.pick(name);
      if (path == null || !mounted) return;
      saved = await widget.controller.saveMarkdown(path, preview.content);
    } catch (_) {
      error = '저장하지 못했습니다. 앱 데이터 폴더 밖에서 사용하지 않은 .md 파일 이름과 쓰기 권한을 확인하세요.';
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !saving,
    child: AlertDialog(
      title: const Text('번역문 내보내기'),
      scrollable: true,
      content: SizedBox(
        width: 640,
        child: saved != null
            ? SelectableText('저장 및 내용 확인 완료\n$saved')
            : Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    '${widget.scope} · Markdown 문서입니다. 전체 복원에는 홈의 데이터 백업(.db)이 필요합니다.',
                  ),
                  const SizedBox(height: 12),
                  Text(
                    '내보낼 대상',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  Wrap(
                    spacing: 8,
                    children: [
                      for (final v in [true, false])
                        ChoiceChip(
                          label: Text(v ? '확정본' : '최신 작업본'),
                          selected: confirmed == v,
                          onSelected: saving
                              ? null
                              : (_) => change(() {
                                  if (confirmed != v) notes = false;
                                  confirmed = v;
                                }),
                        ),
                    ],
                  ),
                  Text(
                    confirmed
                        ? '재편집 중인 문단은 마지막 확정본을 사용합니다. 확정 이력이 없는 문단은 제외합니다.'
                        : '현재 초안·검토·확정 상태를 사용합니다. 빈 문단은 제외합니다.',
                  ),
                  const SizedBox(height: 14),
                  Text('문서 형식', style: Theme.of(context).textTheme.titleMedium),
                  Wrap(
                    spacing: 8,
                    children: [
                      for (final s in ExportStyle.values)
                        ChoiceChip(
                          label: Text(s.label),
                          selected: style == s,
                          onSelected: saving
                              ? null
                              : (_) => change(() {
                                  style = s;
                                  notes = false;
                                }),
                        ),
                    ],
                  ),
                  if (style != ExportStyle.plain)
                    CheckboxListTile(
                      contentPadding: EdgeInsets.zero,
                      title: const Text('개인 메모 포함'),
                      subtitle: const Text(
                        '판단 이유·미해결 질문·이문 기록과 연결 이유가 파일에 들어갑니다.',
                      ),
                      value: notes,
                      onChanged: saving
                          ? null
                          : (v) => change(() => notes = v ?? false),
                    ),
                  const Divider(height: 28),
                  Text(
                    confirmed ? '확정본 미리보기' : '최신 작업본 미리보기',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  Wrap(
                    spacing: 16,
                    children: [
                      Text(
                        '포함 ${preview.count}개 문단',
                        style: Readability.status(context),
                      ),
                      Text(
                        '제외 ${preview.skipped}개 문단',
                        style: Readability.technical(context),
                      ),
                    ],
                  ),
                  if (notes)
                    Text('개인 메모가 포함됩니다.', style: Readability.warning(context)),
                  if (preview.count == 0)
                    const Text('선택한 조건에 맞는 번역문이 없습니다.')
                  else
                    Container(
                      height: 270,
                      padding: const EdgeInsets.all(12),
                      margin: const EdgeInsets.only(top: 8),
                      decoration: BoxDecoration(
                        color: Theme.of(
                          context,
                        ).colorScheme.surfaceContainerLowest,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: Theme.of(context).colorScheme.outlineVariant,
                        ),
                      ),
                      child: SingleChildScrollView(
                        primary: false,
                        child: SelectableText(
                          preview.content,
                          style: Readability.translation(context),
                        ),
                      ),
                    ),
                  if (error != null)
                    Text(
                      error!,
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.error,
                      ),
                    ),
                ],
              ),
      ),
      actions: [
        TextButton(
          onPressed: saving ? null : () => Navigator.pop(context),
          child: Text(saved == null ? '취소' : '닫기'),
        ),
        if (saved == null)
          FilledButton(
            onPressed: saving || preview.count == 0 ? null : save,
            child: Text(saving ? '저장 중…' : '새 파일 저장'),
          ),
      ],
    ),
  );
}
