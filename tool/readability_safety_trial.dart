// Windows 사용자 시험 전용 진입점. 일반 빌드의 main.dart에는 연결하지 않는다.
import 'package:flutter/material.dart';
import 'package:reshet_app/main.dart' as app;
import 'package:reshet_app/domain/word/word_detail_like_display_item.dart';
import 'package:reshet_app/data/repositories/scripture_repository.dart';
import 'package:reshet_app/ui/readability.dart';
import 'package:reshet_app/ui/safety_dialog.dart';
import 'package:reshet_app/ui/translation_notice.dart';

Future<void> main(List<String> args) async {
  if (args.contains('--r2-preview')) {
    runApp(const TrialPreview());
    return;
  }
  await app.main();
}

class TrialPreview extends StatefulWidget {
  const TrialPreview({super.key});
  @override
  State<TrialPreview> createState() => _TrialState();
}

class _TrialState extends State<TrialPreview> {
  bool dark = false, large = false, simulateCopyFailure = false;
  String result = '항목을 선택하세요. 모든 예시는 가상 자료입니다.';
  @override
  Widget build(BuildContext context) => MaterialApp(
    debugShowCheckedModeBanner: false,
    theme: Readability.theme(
      ColorScheme.fromSeed(
        seedColor: Colors.blueGrey,
        brightness: dark ? Brightness.dark : Brightness.light,
      ),
      ReadingSizes(general: large ? 150 : 100),
    ),
    home: Builder(
      builder: (ctx) => Scaffold(
        appBar: AppBar(title: const Text('R-2 안내 미리보기')),
        body: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 780),
              child: ListView(
                padding: const EdgeInsets.all(18),
                children: [
                  Text(
                    '모의 시험 · DB 연결 없음',
                    style: Theme.of(ctx).textTheme.titleLarge,
                  ),
                  const Text('버튼을 눌러도 자료를 변경하거나 파일에 저장하지 않습니다.'),
                  Wrap(
                    spacing: 8,
                    children: [
                      FilterChip(
                        label: const Text('다크'),
                        selected: dark,
                        onSelected: (v) => setState(() => dark = v),
                      ),
                      FilterChip(
                        label: const Text('150%'),
                        selected: large,
                        onSelected: (v) => setState(() => large = v),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  for (final (label, dialog) in [
                    ('1. 데이터 백업', const DataConfirmation(DataAction.backup)),
                    ('2. 데이터 복원', const DataConfirmation(DataAction.restore)),
                    (
                      '2. 제공 데이터로 전체 교체',
                      const DataConfirmation(DataAction.replace),
                    ),
                    (
                      '3. 단어 삭제',
                      const WordDeletion(
                        WordDetailLikeDisplayItem(
                          representativeSpelling: '시험 단어 가',
                          language: '한국어',
                          meanings: ['첫 번째 예시', '두 번째 예시'],
                        ),
                        7,
                      ),
                    ),
                    (
                      '4. 관계 삭제',
                      RelationDeletion(
                        savedPair('시험 단어 가', '시험 단어 나', 'w2_to_w1', '시험 관계'),
                        canApprove: true,
                      ),
                    ),
                  ])
                    ListTile(
                      title: Text(label),
                      trailing: const Icon(Icons.chevron_right),
                      onTap: () async {
                        final value = await showDialog<bool>(
                          context: ctx,
                          builder: (_) => dialog,
                        );
                        if (mounted) {
                          setState(
                            () => result = switch (value) {
                              null => '취소했습니다. 변경 사항이 없습니다.',
                              false => '실제 앱에서는 승인 사유 입력 창으로 넘어갑니다.',
                              true => '실행 버튼 확인 · 모의 시험이므로 작업을 실행하지 않았습니다.',
                            },
                          );
                        }
                      },
                    ),
                  const Divider(),
                  const Text(
                    '5. 저장 실패 예시',
                    style: TextStyle(fontWeight: FontWeight.bold),
                  ),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    value: simulateCopyFailure,
                    title: const Text('복사 실패 상황 보기'),
                    onChanged: (v) => setState(() => simulateCopyFailure = v),
                  ),
                  TranslationNotice.failure(
                    key: ValueKey(simulateCopyFailure),
                    copy: () async {
                      setState(() => result = '모의 복사 · 클립보드를 변경하지 않았습니다.');
                      if (simulateCopyFailure) throw StateError('모의 복사 실패');
                    },
                    retry: () =>
                        setState(() => result = '모의 재시도 · 실제 저장은 하지 않았습니다.'),
                  ),
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    child: Text(result, style: Readability.status(ctx)),
                  ),
                  const Text(
                    '6. 채택 원문 예시',
                    style: TextStyle(fontWeight: FontWeight.bold),
                  ),
                  for (final reason in ['파일 미설치', '판본 또는 위치 변경', '자료 읽기 실패'])
                    Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: TranslationNotice.source(
                        sourceNotice(ReaderError(reason)),
                      ),
                    ),
                  const Divider(),
                  ListTile(
                    title: const Text('7. 원본 복구 실패 예시'),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () => showSafetyError(
                      ctx,
                      title: '원본 복구 실패',
                      message: recoveryStopMessage,
                      code: 'restore / originalReopen / rollback failed',
                      critical: true,
                    ),
                  ),
                  ListTile(
                    title: const Text('7. 화면 갱신 실패 예시'),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () => showSafetyError(
                      ctx,
                      title: '화면 갱신 실패',
                      message: refreshMessage,
                      code: 'restore / refresh',
                      critical: true,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    ),
  );
}
