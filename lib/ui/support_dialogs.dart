import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../domain/home/work_database_info.dart';
import 'legal_document_dialog.dart';
import 'readability.dart';
import 'user_manual.dart';

const _inset = EdgeInsets.symmetric(horizontal: 14, vertical: 18);

class ProgramInfoDialog extends StatelessWidget {
  final String version;
  const ProgramInfoDialog({super.key, required this.version});

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    Widget link(IconData icon, String name, VoidCallback open) =>
        TextButton.icon(
          onPressed: open,
          style: TextButton.styleFrom(
            alignment: Alignment.centerLeft,
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 12),
          ),
          icon: Icon(icon),
          label: Text(name, style: text.bodyLarge),
        );
    return AlertDialog(
      insetPadding: _inset,
      scrollable: true,
      title: const Text('Reshet (레셰트)'),
      content: SizedBox(
        width: 480,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            Wrap(
              spacing: 12,
              runSpacing: 4,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text(
                  'רשת',
                  textDirection: TextDirection.rtl,
                  style: text.titleLarge,
                ),
                Text('버전 $version', style: Readability.technical(context)),
              ],
            ),
            const SizedBox(height: 8),
            const Text('히브리어로 "그물"을 뜻합니다.'),
            const SizedBox(height: 6),
            const Text('Reshet은 성서 단어와 단어의 관계를 그물처럼 연결해 탐색하는 도구입니다.'),
            const SizedBox(height: 8),
            link(
              Icons.menu_book_outlined,
              '사용 설명서',
              () => showUserManual(context),
            ),
            const Divider(height: 24),
            Text('개인정보와 이용 조건', style: text.titleMedium),
            link(
              Icons.privacy_tip_outlined,
              '개인정보처리방침',
              () => showLegalDocumentDialog(
                context,
                title: '개인정보처리방침',
                assetPath: 'docs/legal/privacy_policy.md',
              ),
            ),
            link(
              Icons.source_outlined,
              '자료 출처',
              () => showLegalDocumentDialog(
                context,
                title: '자료 출처',
                assetPath: 'docs/legal/data_attributions.md',
              ),
            ),
            link(
              Icons.description_outlined,
              '소프트웨어 라이선스',
              () => showLicensePage(
                context: context,
                applicationName: 'Reshet',
                applicationVersion: version,
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('닫기'),
        ),
      ],
    );
  }
}

class DatabaseInfoDialog extends StatefulWidget {
  final Future<WorkDatabaseInfo> request;
  const DatabaseInfoDialog({super.key, required this.request});
  @override
  State<DatabaseInfoDialog> createState() => _DatabaseInfoState();
}

class _DatabaseInfoState extends State<DatabaseInfoDialog> {
  bool? copied;
  bool copying = false;

  Future<void> copy(String path) async {
    setState(() {
      copying = true;
      copied = null;
    });
    bool ok;
    try {
      await Clipboard.setData(ClipboardData(text: path));
      ok = true;
    } catch (_) {
      ok = false;
    }
    if (!mounted) return;
    setState(() {
      copying = false;
      copied = ok;
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return FutureBuilder<WorkDatabaseInfo>(
      future: widget.request,
      builder: (context, snapshot) {
        final info = snapshot.data;
        return AlertDialog(
          insetPadding: _inset,
          scrollable: true,
          title: const Text('데이터베이스 정보'),
          content: SizedBox(
            width: 520,
            child: info == null
                ? PanelMessage(
                    title: Text(
                      snapshot.hasError
                          ? '현재 데이터베이스 정보를 읽을 수 없습니다.'
                          : '데이터베이스 정보를 읽는 중입니다.',
                    ),
                    error: snapshot.error,
                    loading: !snapshot.hasError,
                  )
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text('실행 환경', style: Readability.status(context)),
                      Text(switch (info.mode) {
                        WorkDatabaseMode.portable => 'Windows 포터블',
                        WorkDatabaseMode.windows => 'Windows 일반 설치',
                        WorkDatabaseMode.development => '개발 환경',
                        WorkDatabaseMode.app => '앱 저장소',
                      }, style: theme.textTheme.titleMedium),
                      const SizedBox(height: 14),
                      Text('현재 자료', style: Readability.status(context)),
                      Text(
                        '어휘 ${info.words}개  ·  관계 ${info.relations}건',
                        style: theme.textTheme.bodyLarge,
                      ),
                      const Divider(height: 28),
                      Text('현재 작업 DB', style: theme.textTheme.titleMedium),
                      const SizedBox(height: 8),
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: theme.colorScheme.surfaceContainerLowest,
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: SelectableText(
                          info.path,
                          textDirection: TextDirection.ltr,
                          style: theme.textTheme.bodyMedium,
                        ),
                      ),
                    ],
                  ),
          ),
          actions: [
            if (info != null) ...[
              if (copied != null)
                Semantics(
                  liveRegion: true,
                  child: Text(
                    copied!
                        ? '작업 DB 경로를 복사했습니다.'
                        : '경로를 복사하지 못했습니다. 경로를 직접 선택해 주세요.',
                    style: copied!
                        ? Readability.status(context)
                        : Readability.warning(context),
                  ),
                ),
              TextButton.icon(
                icon: const Icon(Icons.copy_outlined),
                label: const Text('경로 복사'),
                onPressed: copying ? null : () => copy(info.path),
              ),
            ],
            FilledButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('닫기'),
            ),
          ],
        );
      },
    );
  }
}

/// 조회 결과가 없는 경우와 조회 자체가 실패한 경우를 분리한다.
class PanelMessage extends StatelessWidget {
  final Text title;
  final String? hint;
  final Object? error;
  final bool loading;
  const PanelMessage({
    super.key,
    required this.title,
    this.hint,
    this.error,
    this.loading = false,
  });

  @override
  Widget build(BuildContext context) => Center(
    child: SingleChildScrollView(
      padding: const EdgeInsets.all(8),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (loading) ...[
            const CircularProgressIndicator(),
            const SizedBox(height: 12),
          ],
          Semantics(
            liveRegion: true,
            child: DefaultTextStyle(
              style: error == null
                  ? Theme.of(context).textTheme.bodyMedium!
                  : Readability.warning(context),
              textAlign: TextAlign.center,
              child: title,
            ),
          ),
          if (hint != null) ...[
            const SizedBox(height: 6),
            Text(
              hint!,
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ],
          if (error != null)
            TextButton(
              onPressed: () => showDialog<void>(
                context: context,
                builder: (dialogContext) => AlertDialog(
                  scrollable: true,
                  title: const Text('기술 정보'),
                  content: SelectableText(
                    error.toString(),
                    style: Readability.technical(dialogContext),
                  ),
                  actions: [
                    TextButton(
                      onPressed: () => Navigator.pop(dialogContext),
                      child: const Text('닫기'),
                    ),
                  ],
                ),
              ),
              child: const Text('기술 정보'),
            ),
        ],
      ),
    ),
  );
}
