import 'package:flutter/material.dart';
import 'readability.dart';
import '../data/repositories/scripture_repository.dart';

String sourceNotice(Object error) {
  final reason = switch (error is ReaderError ? error.message : '') {
    '파일 미설치' ||
    '원문 자료 없음' ||
    '원문 없음' => '원문 자료가 없습니다. 실행 파일 옆의 scripture 폴더를 확인하세요.',
    '판본 또는 위치 변경' ||
    '본문 범위 변경' ||
    '원참조 변경' => '판본이나 범위가 다릅니다. 작성할 때 사용한 원문 판본을 확인하세요.',
    _ => '채택한 원문을 읽을 수 없습니다. 원문 폴더와 판본을 확인하세요.',
  };
  return '$reason 기존 범위와 번역을 유지합니다.';
}

class TranslationNotice extends StatelessWidget {
  const TranslationNotice.source(String this.notice, {super.key})
    : retry = null,
      copy = null;
  const TranslationNotice.failure({
    required this.retry,
    required this.copy,
    super.key,
  }) : notice = null;
  final String? notice;
  final VoidCallback? retry;
  final Future<void> Function()? copy;

  @override
  Widget build(BuildContext context) {
    final failed = notice == null;
    final colors = Theme.of(context).colorScheme;
    final color = failed ? colors.onErrorContainer : colors.onTertiaryContainer;
    return Material(
      color: failed ? colors.errorContainer : colors.tertiaryContainer,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(
                  failed ? Icons.error_outline : Icons.info_outline,
                  color: color,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Semantics(
                    liveRegion: true,
                    child: Text(
                      failed ? '저장 실패 · 입력 유지' : '채택 원문 확인 필요',
                      style: Readability.status(context).copyWith(color: color),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 4),
            if (failed)
              _SaveFailureActions(copy: copy!, retry: retry)
            else
              Text(
                notice!,
                style: Theme.of(
                  context,
                ).textTheme.bodyMedium?.copyWith(color: color),
              ),
          ],
        ),
      ),
    );
  }
}

// 복사 결과는 현재 저장 실패 안내가 화면에 있는 동안만 유지한다.
class _SaveFailureActions extends StatefulWidget {
  const _SaveFailureActions({required this.copy, required this.retry});
  final Future<void> Function() copy;
  final VoidCallback? retry;
  @override
  State<_SaveFailureActions> createState() => _SaveFailureActionsState();
}

enum _CopyStatus {
  ready('필요하면 번역문을 복사해 따로 보관하세요.'),
  success('번역문을 복사했습니다.'),
  failure('복사 실패 · 번역문을 직접 선택해 복사하세요.');

  const _CopyStatus(this.label);
  final String label;
}

class _SaveFailureActionsState extends State<_SaveFailureActions> {
  _CopyStatus status = _CopyStatus.ready;
  bool copying = false;
  Future<void> copy() async {
    if (copying) return;
    setState(() {
      copying = true;
      status = _CopyStatus.ready;
    });
    var result = _CopyStatus.success;
    try {
      await widget.copy();
    } catch (_) {
      result = _CopyStatus.failure;
    }
    if (mounted) {
      setState(() {
        copying = false;
        status = result;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final color = theme.colorScheme.onErrorContainer;
    final style = theme.textTheme.bodyMedium?.copyWith(color: color);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          '입력은 화면에 남아 있습니다. 저장될 때까지 앱을 닫지 마세요. 재시도 후 저장 상태를 확인하세요.',
          style: style,
        ),
        const SizedBox(height: 4),
        // 가장 긴 문구에 맞춰 높이를 확보해 확대·줄바꿈에도 버튼 위치를 고정한다.
        Semantics(
          liveRegion: true,
          child: IndexedStack(
            index: status.index,
            children: [
              for (final item in _CopyStatus.values)
                Text(
                  item.label,
                  style: style?.copyWith(fontWeight: FontWeight.w600),
                ),
            ],
          ),
        ),
        Wrap(
          alignment: WrapAlignment.end,
          spacing: 8,
          runSpacing: 4,
          children: [
            TextButton.icon(
              onPressed: copying ? null : copy,
              style: TextButton.styleFrom(foregroundColor: color),
              icon: const Icon(Icons.copy),
              label: const Text('번역문 복사'),
            ),
            FilledButton(onPressed: widget.retry, child: const Text('재시도')),
          ],
        ),
      ],
    );
  }
}
