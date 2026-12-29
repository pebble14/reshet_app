import 'package:flutter/material.dart';
import 'readability.dart';
import 'manual_blocks.dart';

Future<void> showUserManual(BuildContext context, {int? chapter}) {
  final bundle = DefaultAssetBundle.of(context);
  return showDialog<void>(
    context: context,
    builder: (_) => UserManual(bundle: bundle, chapter: chapter),
  );
}

class _Chapter {
  _Chapter(this.title, String source) : blocks = ManualBlock.parse(source);
  final String title;
  final List<ManualBlock> blocks;
  late final keys = List.generate(blocks.length, (_) => GlobalKey());
  String get body => blocks.map((b) => b.searchable).join(' ');
}

Future<List<_Chapter>> _load(AssetBundle bundle) async {
  const path = 'docs/manual/ko/';
  final index = await bundle.loadString('${path}index.txt');
  final rows = index.trim().split(RegExp(r'\r?\n'));
  return Future.wait(
    rows.map((row) async {
      final parts = row.split('  ');
      final name = parts.first;
      final title = '${int.parse(name.split('.').first)}. ${parts.last}';
      try {
        final text = await bundle.loadString('$path$name');
        return _Chapter(title, text.split('\n').skip(1).join('\n').trim());
      } catch (_) {
        return _Chapter(
          title,
          '본문을 열 수 없습니다. 포터블 폴더의 Manual/$name 파일을 메모장으로 여세요.',
        );
      }
    }),
  );
}

class UserManual extends StatefulWidget {
  const UserManual({super.key, required this.bundle, this.chapter});
  final AssetBundle bundle;
  final int? chapter;
  @override
  State<UserManual> createState() => _UserManualState();
}

class _UserManualState extends State<UserManual> {
  late final chapters = _load(widget.bundle);
  late int? selected = widget.chapter;
  final search = TextEditingController();
  int? match;
  final list = ScrollController();
  late final articleScroll = ScrollController(keepScrollOffset: false)
    ..addListener(_remember);
  final viewport = GlobalKey();
  _Chapter? page;
  (int, double)? anchor;
  (Size, double, double)? layout;
  bool positioning = false;

  // 단순 픽셀 위치 대신 화면 맨 위에 보이는 문단과 그 안의 비율을 기록한다.
  (double, double)? _bounds(GlobalKey key) {
    final box = key.currentContext?.findRenderObject();
    final frame = viewport.currentContext?.findRenderObject();
    if (box is! RenderBox ||
        frame is! RenderBox ||
        !box.attached ||
        !frame.attached ||
        !box.hasSize ||
        !frame.hasSize ||
        box.size.height == 0) {
      return null;
    }
    return (
      box.localToGlobal(Offset.zero, ancestor: frame).dy,
      box.size.height,
    );
  }

  void _remember() {
    final item = page;
    if (positioning || item == null || !articleScroll.hasClients) return;
    anchor = null;
    if (articleScroll.offset <= 0) return;
    for (final (index, key) in item.keys.indexed) {
      final bounds = _bounds(key);
      if (bounds == null) continue;
      final (top, height) = bounds;
      if (top > 0) break;
      if (top + height > 0) {
        anchor = (index, -top / height);
        break;
      }
    }
  }

  void _place((int, double)? target) {
    positioning = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      positioning = false;
      if (!mounted || !articleScroll.hasClients || page == null) return;
      final pos = articleScroll.position;
      final bounds = target == null ? null : _bounds(page!.keys[target.$1]);
      final offset = bounds == null
          ? 0.0
          : pos.pixels + bounds.$1 + target!.$2 * bounds.$2;
      articleScroll.jumpTo(offset.clamp(0.0, pos.maxScrollExtent));
      _remember();
    });
  }

  @override
  void dispose() {
    search.dispose();
    list.dispose();
    articleScroll.dispose();
    super.dispose();
  }

  String normalize(String text) =>
      text.toLowerCase().replaceAll(RegExp(r'\s+'), '');

  Widget contents(List<_Chapter> items, bool wide) {
    final query = normalize(search.text);
    const extras = {7: '이어쓰기', 8: '확정했는데 초안 버전', 10: '백업 복구 되돌리기', 11: '오류 장애'};
    final hits = <int>[
      for (var i = 1; i <= items.length; i++)
        if (normalize(
          '${items[i - 1].title} ${items[i - 1].body} ${extras[i] ?? ""}',
        ).contains(query))
          i,
    ];
    void open(int n) {
      FocusScope.of(context).unfocus();
      final item = items[n - 1];
      final index = query.isEmpty
          ? -1
          : item.blocks.indexWhere(
              (b) => normalize(b.searchable).contains(query),
            );
      setState(() {
        selected = n;
        match = index < 0 ? null : index;
        page = item;
        anchor = null;
      });
      _place(index < 0 ? null : (index, 0.0));
    }

    return Column(
      children: [
        TextField(
          controller: search,
          onChanged: (_) {
            if (list.hasClients) list.jumpTo(0);
            setState(() {
              match = null;
            });
          },
          decoration: InputDecoration(
            labelText: '설명서 검색',
            prefixIcon: const Icon(Icons.search),
            suffixIcon: search.text.isEmpty
                ? null
                : IconButton(
                    tooltip: '검색 지우기',
                    icon: const Icon(Icons.clear),
                    onPressed: () {
                      if (list.hasClients) list.jumpTo(0);
                      setState(() {
                        search.clear();
                        match = null;
                      });
                    },
                  ),
          ),
        ),
        Expanded(
          child: ListView(
            key: const PageStorageKey('manual-contents'),
            controller: list,
            children: [
              if (query.isEmpty) ...[
                for (final e in const {
                  1: '처음 실행하기',
                  7: '하던 번역 이어 쓰기',
                  10: '백업하거나 되돌리기',
                  11: '문제가 생겼을 때',
                }.entries)
                  ListTile(
                    leading: const Icon(Icons.arrow_forward),
                    title: Text(e.value),
                    onTap: () => open(e.key),
                  ),
                const Divider(),
                const ListTile(title: Text('전체 목차')),
              ],
              if (hits.isEmpty)
                const ListTile(title: Text('검색 결과가 없습니다. 더 짧은 단어로 찾아보세요.')),
              for (final n in hits)
                ListTile(
                  selected: wide && n == selected,
                  title: Text(items[n - 1].title),
                  onTap: () => open(n),
                ),
            ],
          ),
        ),
      ],
    );
  }

  Widget article(_Chapter item) {
    page = item;
    final factor = Readability.of(context).factor;
    final style = Theme.of(
      context,
    ).textTheme.titleLarge!.copyWith(fontSize: 26 * factor);
    return SizedBox.expand(
      key: viewport,
      child: SingleChildScrollView(
        key: ValueKey(item.title),
        primary: false,
        controller: articleScroll,
        padding: const EdgeInsets.fromLTRB(16, 10, 16, 28),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Semantics(header: true, child: Text(item.title, style: style)),
            const Divider(height: 24),
            for (final (index, block) in item.blocks.indexed)
              ManualSection(
                block,
                key: item.keys[index],
                highlight: index == match,
              ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => Dialog(
    insetPadding: const EdgeInsets.all(12),
    child: SizedBox(
      width: 1080,
      height: 720,
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          children: [
            Row(
              children: [
                if (selected != null)
                  IconButton(
                    tooltip: '목차로 돌아가기',
                    onPressed: () => setState(() {
                      selected = null;
                      page = null;
                      anchor = null;
                      match = null;
                    }),
                    icon: const Icon(Icons.arrow_back),
                  ),
                Expanded(
                  child: Text(
                    '사용 설명서',
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                ),
                const QuickSize(ReadingArea.general),
                IconButton(
                  tooltip: '설명서 닫기',
                  onPressed: () => Navigator.pop(context),
                  icon: const Icon(Icons.close),
                ),
              ],
            ),
            const Divider(),
            Expanded(
              child: FutureBuilder<List<_Chapter>>(
                future: chapters,
                builder: (context, snapshot) {
                  if (snapshot.hasError ||
                      (snapshot.hasData && snapshot.data!.length != 11)) {
                    return const Center(
                      child: Text(
                        '목차를 열 수 없습니다. 포터블 폴더의 Manual/index.txt 또는 복구 안내 Manual/11.md를 메모장으로 여세요.',
                      ),
                    );
                  }
                  final items = snapshot.data;
                  if (items == null) {
                    return const Center(child: CircularProgressIndicator());
                  }
                  return LayoutBuilder(
                    builder: (context, box) {
                      final scale = MediaQuery.textScalerOf(context);
                      final factor = Readability.of(context).factor;
                      final next = (
                        box.biggest,
                        factor,
                        scale.scale(17 * factor),
                      );
                      if (layout != next) {
                        if (layout != null &&
                            selected != null &&
                            !positioning) {
                          _place(anchor);
                        }
                        layout = next;
                      }
                      final wide =
                          box.maxWidth >= 700 &&
                          MediaQuery.textScalerOf(
                                context,
                              ).scale(16 * Readability.of(context).factor) <=
                              22;
                      final n = selected;
                      if (!wide) {
                        return n == null
                            ? contents(items, false)
                            : article(items[n - 1]);
                      }
                      return Row(
                        children: [
                          SizedBox(width: 310, child: contents(items, true)),
                          const VerticalDivider(),
                          Expanded(
                            child: n == null
                                ? const Center(
                                    child: Text('왼쪽에서 읽을 항목을 선택하세요.'),
                                  )
                                : article(items[n - 1]),
                          ),
                        ],
                      );
                    },
                  );
                },
              ),
            ),
          ],
        ),
      ),
    ),
  );
}
