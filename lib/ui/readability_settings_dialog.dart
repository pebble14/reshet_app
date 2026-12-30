import 'package:flutter/material.dart';
import 'readability.dart';

class ReadabilitySettingsDialog extends StatefulWidget {
  final ThemeMode mode;
  const ReadabilitySettingsDialog(this.mode, {super.key});
  @override
  State<ReadabilitySettingsDialog> createState() => _SettingsState();
}

class _SettingsState extends State<ReadabilitySettingsDialog> {
  late ThemeMode mode = widget.mode;
  ReadingSizes? draft;
  bool busy = false;
  String? failure;
  Future<void> apply() async {
    final controller = Readability.controller(context);
    setState(() {
      busy = true;
      failure = null;
    });
    final ok = controller == null || await controller.apply(draft!);
    if (!mounted) return;
    if (ok) {
      Navigator.pop(context, mode);
      return;
    }
    setState(() {
      busy = false;
      failure = '글자 크기를 저장하지 못했습니다. 이전 설정을 유지합니다. 다시 적용해 주세요.';
    });
  }

  Widget row(ReadingArea area) {
    final value = area.read(draft!);
    void change(int v) => setState(() => draft = area.change(draft!, v));
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            area.label,
            style: Theme.of(
              context,
            ).textTheme.bodyLarge?.copyWith(fontWeight: FontWeight.w600),
          ),
          Wrap(
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 8,
            children: [
              SizeButtons(
                area.label,
                value,
                area.choices,
                busy ? null : change,
              ),
              Text(
                '$value${area == ReadingArea.general ? "%" : ""}',
                key: ValueKey('size-${area.name}'),
                style: Theme.of(context).textTheme.titleMedium,
              ),
              Tooltip(
                message: '${area.label} 크기만 기본값으로',
                child: TextButton(
                  onPressed: busy
                      ? null
                      : () => change(area.read(const ReadingSizes())),
                  child: const Text('기본값'),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final s = draft ??= Readability.of(context);
    final colors = Theme.of(context).colorScheme;
    return PopScope(
      canPop: !busy,
      child: AlertDialog(
        insetPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 18),
        scrollable: true,
        title: const Text('설정'),
        content: SizedBox(
          width: 520,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text('화면 테마', style: Theme.of(context).textTheme.titleMedium),
              Wrap(
                spacing: 8,
                children: [
                  for (final option in ThemeMode.values)
                    ChoiceChip(
                      label: Text(switch (option) {
                        ThemeMode.system => '시스템 설정 사용',
                        ThemeMode.light => '라이트',
                        ThemeMode.dark => '다크',
                      }),
                      selected: mode == option,
                      onSelected: busy
                          ? null
                          : (_) => setState(() => mode = option),
                    ),
                ],
              ),
              const Divider(height: 28),
              Text('글자 크기', style: Theme.of(context).textTheme.titleMedium),
              Text(
                '설명서에서 크기를 조절하면 일반 화면도 함께 바뀝니다.',
                style: Theme.of(context).textTheme.bodySmall,
              ),
              for (final area in ReadingArea.values) ...[
                if (area != ReadingArea.general) const Divider(height: 12),
                row(area),
              ],
              DecoratedBox(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(12),
                  color: colors.surfaceContainerLowest,
                ),
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text('미리보기', style: Readability.status(context)),
                      const SizedBox(height: 8),
                      Text(
                        '일반 화면의 글자입니다.',
                        style: TextStyle(fontSize: 16 * s.factor, height: 1.55),
                      ),
                      Text('설명서의 글자입니다.', style: Readability.article(s)),
                      const Divider(height: 24),
                      Text(
                        'אָב  אֱלֹהִים',
                        textDirection: TextDirection.rtl,
                        style: TextStyle(
                          fontSize: s.original.toDouble(),
                          height: 1.65,
                        ),
                      ),
                      Text(
                        'Ἐν ἀρχῇ',
                        style: TextStyle(
                          fontSize: s.original.toDouble(),
                          height: 1.65,
                        ),
                      ),
                      const Divider(height: 24),
                      Text(
                        '번역문 첫 줄입니다.\n두 번째 줄입니다.',
                        style: TextStyle(
                          fontSize: s.translation.toDouble(),
                          height: 1.65,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              TextButton(
                onPressed: busy
                    ? null
                    : () => setState(() => draft = const ReadingSizes()),
                child: const Text('글자 크기 모두 초기화'),
              ),
              Text(
                '변경한 크기와 테마는 적용을 누르면 저장됩니다.',
                style: Theme.of(context).textTheme.bodySmall,
              ),
              if (failure != null)
                Text(failure!, style: Readability.warning(context)),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: busy ? null : () => Navigator.pop(context),
            child: const Text('취소'),
          ),
          FilledButton(onPressed: busy ? null : apply, child: const Text('적용')),
        ],
      ),
    );
  }
}
