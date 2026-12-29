import 'package:flutter/material.dart';
import 'readability_controller.dart';
import '../data/repositories/readability_preferences.dart';
export '../data/repositories/readability_preferences.dart' show ReadingSizes;

class Readability extends InheritedNotifier<ReadabilityController> {
  const Readability({
    super.key,
    required ReadabilityController controller,
    required super.child,
  }) : super(notifier: controller);
  static ReadabilityController? controller(BuildContext c) =>
      c.dependOnInheritedWidgetOfExactType<Readability>()?.notifier;
  static ReadingSizes of(BuildContext c) =>
      controller(c)?.sizes ?? const ReadingSizes();
  static TextStyle translation(BuildContext c) =>
      TextStyle(fontSize: of(c).translation.toDouble(), height: 1.65);
  static TextStyle article(ReadingSizes s) =>
      TextStyle(fontSize: 17 * s.factor, height: 1.65);

  static TextStyle status(BuildContext c) =>
      Theme.of(c).textTheme.bodySmall!.copyWith(
        color: Theme.of(c).colorScheme.primary,
        fontWeight: FontWeight.w700,
      );
  static TextStyle warning(BuildContext c) =>
      Theme.of(c).textTheme.bodyMedium!.copyWith(
        color: Theme.of(c).colorScheme.error,
        fontWeight: FontWeight.w600,
      );
  static TextStyle technical(BuildContext c) =>
      Theme.of(c).textTheme.bodySmall!.copyWith(
        color: Theme.of(c).colorScheme.onSurfaceVariant,
        fontFeatures: const [FontFeature.tabularFigures()],
      );

  // 일반 글자에만 앱 배율을 적용한다. 시스템 배율은 Flutter가 별도로 적용한다.
  static ThemeData theme(ColorScheme colors, ReadingSizes sizes) {
    final base = ThemeData(colorScheme: colors, useMaterial3: true);
    final t = base.typography.englishLike.merge(base.textTheme);
    final styled = t
        .copyWith(
          titleLarge: t.titleLarge?.copyWith(
            fontSize: 24,
            fontWeight: FontWeight.w700,
            height: 1.3,
          ),
          titleMedium: t.titleMedium?.copyWith(
            fontSize: 18,
            fontWeight: FontWeight.w600,
            height: 1.4,
          ),
          bodyLarge: t.bodyLarge?.copyWith(fontSize: 16, height: 1.55),
          bodyMedium: t.bodyMedium?.copyWith(fontSize: 16, height: 1.55),
          bodySmall: t.bodySmall?.copyWith(fontSize: 14, height: 1.45),
        )
        .apply(fontSizeFactor: sizes.factor);
    return base.copyWith(
      textTheme: styled,
      primaryTextTheme: base.typography.englishLike
          .merge(base.primaryTextTheme)
          .apply(fontSizeFactor: sizes.factor),
    );
  }
}

class SizeButtons extends StatelessWidget {
  final String label;
  final int value;
  final List<int> options;
  final ValueChanged<int>? onChange;
  final bool compact;
  const SizeButtons(
    this.label,
    this.value,
    this.options,
    this.onChange, {
    super.key,
    this.compact = false,
  });
  @override
  Widget build(BuildContext context) {
    final down = options.where((v) => v < value).lastOrNull;
    final up = options.where((v) => v > value).firstOrNull;
    if (compact) {
      return PopupMenuButton<int>(
        tooltip: '$label 글자 크기',
        icon: const Icon(Icons.format_size),
        enabled: onChange != null,
        onSelected: onChange,
        itemBuilder: (_) => [
          PopupMenuItem(
            enabled: down != null,
            value: down,
            child: Text('$label 축소'),
          ),
          PopupMenuItem(
            enabled: up != null,
            value: up,
            child: Text('$label 확대'),
          ),
        ],
      );
    }
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        IconButton(
          tooltip: '$label 축소',
          icon: const Icon(Icons.text_decrease),
          onPressed: down == null || onChange == null
              ? null
              : () => onChange!(down),
        ),
        IconButton(
          tooltip: '$label 확대',
          icon: const Icon(Icons.text_increase),
          onPressed: up == null || onChange == null
              ? null
              : () => onChange!(up),
        ),
      ],
    );
  }
}

enum ReadingArea {
  general,
  original,
  translation;

  String get label => switch (this) {
    general => '일반 화면과 설명서',
    original => '성경 원문과 전체 용례',
    translation => '개인 번역문',
  };
  List<int> get choices => switch (this) {
    general => ReadingSizes.levels,
    original => List.generate(11, (i) => 15 + 2 * i),
    translation => List.generate(9, (i) => 16 + 2 * i),
  };
  int read(ReadingSizes s) => switch (this) {
    general => s.general,
    original => s.original,
    translation => s.translation,
  };
  ReadingSizes change(ReadingSizes s, int v) => switch (this) {
    general => s.withValues(general: v),
    original => s.withValues(original: v),
    translation => s.withValues(translation: v),
  };
}

class QuickSize extends StatelessWidget {
  final ReadingArea area;
  const QuickSize(this.area, {super.key});
  @override
  Widget build(BuildContext c) {
    final store = Readability.controller(c);
    if (store == null) return const SizedBox.shrink();
    final manual = area == ReadingArea.general;
    final compact =
        MediaQuery.sizeOf(c).width < (manual ? 560 : 900) ||
        MediaQuery.textScalerOf(c).scale(16 * store.sizes.factor) > 22;
    final buttons = SizeButtons(
      manual ? '설명서' : '번역문',
      area.read(store.sizes),
      area.choices,
      store.saving
          ? null
          : (n) async {
              final ok = await store.apply(area.change(store.sizes, n));
              if (!c.mounted || ok) return;
              const message = '글자 크기를 저장하지 못했습니다. 이전 크기를 유지합니다.';
              if (manual) {
                await showDialog<void>(
                  context: c,
                  builder: (context) => AlertDialog(
                    scrollable: true,
                    title: const Text('저장 실패'),
                    content: Text(message, style: Readability.warning(context)),
                    actions: [
                      TextButton(
                        onPressed: () => Navigator.pop(context),
                        child: const Text('닫기'),
                      ),
                    ],
                  ),
                );
              } else {
                ScaffoldMessenger.of(
                  c,
                ).showSnackBar(const SnackBar(content: Text(message)));
              }
            },
      compact: compact,
    );
    if (!manual || compact) return buttons;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Tooltip(
          message: '일반 화면과 설명서에 함께 적용',
          child: Text('${store.sizes.general}%', style: Readability.status(c)),
        ),
        buttons,
      ],
    );
  }
}
