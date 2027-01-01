import 'strong_number_display.dart';
import 'package:flutter/material.dart';
import '../domain/word/word_detail_like_display_item.dart';
import 'readability.dart';

/// 고위험 동작의 결과와 별개로, 확인 창을 닫으면 항상 취소한다.
class SafetyDialog extends StatelessWidget {
  const SafetyDialog({
    super.key,
    required this.title,
    required this.sections,
    required this.action,
    this.cancel = '취소',
    this.danger = true,
    this.alternative,
  });
  final String title, action, cancel;
  final bool danger;
  final Widget? alternative;
  final List<Widget> sections;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return AlertDialog(
      scrollable: true,
      insetPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 18),
      title: Text(title),
      content: SizedBox(
        width: 510,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [...sections, ?alternative],
        ),
      ),
      actions: [
        TextButton(
          autofocus: true,
          onPressed: () => Navigator.pop(context),
          child: Text(cancel),
        ),
        FilledButton(
          style: danger
              ? FilledButton.styleFrom(
                  backgroundColor: colors.error,
                  foregroundColor: colors.onError,
                )
              : null,
          onPressed: () => Navigator.pop(context, true),
          child: Text(action),
        ),
      ],
    );
  }
}

class SafetySection extends StatelessWidget {
  const SafetySection(this.title, this.body, {super.key, this.warning = false});
  final String title, body;
  final bool warning;
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (warning)
                Padding(
                  padding: const EdgeInsets.only(right: 8, top: 2),
                  child: Icon(
                    Icons.warning_amber_rounded,
                    color: theme.colorScheme.error,
                  ),
                ),
              Expanded(
                child: Text(
                  title,
                  style: warning
                      ? Readability.warning(context)
                      : theme.textTheme.titleMedium,
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(body, style: theme.textTheme.bodyMedium),
        ],
      ),
    );
  }
}

enum DataAction { backup, restore, replace }

class DataConfirmation extends StatelessWidget {
  final DataAction action;
  const DataConfirmation(this.action, {super.key});
  @override
  Widget build(BuildContext context) => switch (action) {
    DataAction.backup => const SafetyDialog(
      title: '데이터 백업',
      action: '백업',
      danger: false,
      sections: [
        SafetySection(
          '백업에 포함되는 자료',
          '단어, 관계, 메모와 변경 이력, 개인 번역 초안·확정본·개정 이력과 근거, 장절 대응과 이력이 포함됩니다.',
        ),
        SafetySection('저장 위치', 'Windows에서는 앱 데이터 폴더 밖에 새 .db 파일로 저장하세요.'),
        SafetySection(
          '개인 자료 보호',
          '백업 파일은 암호화되지 않습니다. 신뢰할 수 있는 위치에 보관하세요.',
          warning: true,
        ),
      ],
    ),
    DataAction.replace => const SafetyDialog(
      title: '제공 데이터로 전체 교체',
      cancel: '내 데이터 유지',
      action: '전체 교체',
      sections: [
        SafetySection(
          '개인 자료가 작업 DB에서 사라집니다',
          '앱에 포함된 제공 데이터로 현재 자료 전체를 바꿉니다. 편집한 단어, 관계, 개인 번역과 이력은 합쳐지지 않습니다. 장절 대응도 교체됩니다.',
          warning: true,
        ),
        SafetySection(
          '현재 자료 백업 필수',
          '백업 파일은 암호화되지 않습니다. 안전한 위치에 새 파일로 저장하세요. 저장을 취소하거나 실패하면 교체하지 않습니다.',
        ),
        SafetySection(
          '교체 후',
          '검색·탐색 화면이 초기화됩니다. 현재 자료로 돌아오려면 저장한 백업을 ‘데이터 복원’에서 선택하세요.',
        ),
      ],
    ),
    DataAction.restore => SafetyDialog(
      title: '데이터 복원',
      action: '복원',
      sections: [
        const SafetySection(
          '현재 데이터가 교체됩니다',
          '선택한 백업의 내용으로 전체를 바꿉니다. 백업에 없는 단어, 관계, 개인 번역과 이력은 작업 DB에서 사라집니다. 장절 대응과 이력도 교체됩니다. 복원 후 검색과 작업 화면이 초기화될 수 있습니다.',
          warning: true,
        ),
        const SafetySection(
          '현재 자료 보존',
          '미리 현재 자료를 따로 백업하세요. 개인 번역이나 장절 대응이 있으면 복원 직전 보존용 백업이 필수입니다. Windows에서는 복원할 파일이 있는 폴더와 앱 데이터 폴더를 모두 피해서 새 파일로 저장하세요.',
        ),
        const SafetySection(
          '취소와 보관',
          '보존용 백업 저장을 취소하거나 실패하면 교체하지 않습니다. 파일은 암호화되지 않았을 수 있고 개인 자료를 포함하므로 안전하게 보관하세요.',
        ),
        Text(
          '내부 복구용 임시 파일(rollback snapshot)은 사용자 백업을 대신할 수 없습니다.',
          style: Readability.technical(context),
        ),
      ],
    ),
  };
}

class WordDeletion extends StatelessWidget {
  const WordDeletion(this.word, this.count, {super.key});
  final WordDetailLikeDisplayItem word;
  final int count;
  @override
  Widget build(BuildContext context) {
    final spelling = [word.representativeSpelling, ...word.spellings]
        .whereType<String>()
        .map((s) => s.trim())
        .where((s) => s.isNotEmpty)
        .firstOrNull;
    final identity = [
      spelling ?? '표기 없음',
      if (word.displayStrongNumber case final String code) displayStrong(code),
      word.language,
    ].whereType<String>().where((s) => s.trim().isNotEmpty).join(' · ');
    final meanings = word.meanings
        .where((s) => s.trim().isNotEmpty)
        .join(' · ');
    return SafetyDialog(
      title: '단어 삭제',
      action: '단어 삭제',
      sections: [
        SafetySection('삭제할 단어', identity),
        if (meanings.isNotEmpty) SafetySection('등록된 의미', meanings),
        SafetySection(
          '함께 삭제되는 관계 $count개',
          count == 0
              ? '선택한 단어를 삭제합니다.'
              : '이 단어에 연결된 관계도 함께 삭제합니다. 상대 단어는 유지됩니다.',
          warning: true,
        ),
      ],
    );
  }
}

class RelationDeletion extends StatelessWidget {
  const RelationDeletion(this.pair, {required this.canApprove, super.key});
  final String pair;
  final bool canApprove;
  @override
  Widget build(BuildContext context) => SafetyDialog(
    title: '관계 삭제',
    action: '일반 삭제',
    sections: [
      SafetySection('저장된 관계', pair),
      const SafetySection(
        '일반 삭제',
        '두 단어는 유지하고 관계만 삭제합니다. 변경 이력에 남으며 삭제 승인으로 집계되지 않습니다.',
        warning: true,
      ),
      if (canApprove)
        const SafetySection(
          '승인 기록 남기기',
          '다음 창에서 사유를 입력하고 승인하면 관계가 삭제됩니다. 삭제 전 내용과 승인 사유를 함께 보존합니다.',
        ),
    ],
    alternative: canApprove
        ? OutlinedButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('삭제 승인 및 기록'),
          )
        : null,
  );
}

/// 사용자가 제공한 자유 입력과 원시 예외, 로컬 경로는 내보내지 않는다.
class DiagnosticDetails extends StatelessWidget {
  const DiagnosticDetails(this.code, {super.key});
  final String code;
  @override
  Widget build(BuildContext context) => ExpansionTile(
    tilePadding: EdgeInsets.zero,
    title: const Text('기술 정보'),
    children: [SelectableText(code, style: Readability.technical(context))],
  );
}

Future<void> showSafetyError(
  BuildContext context, {
  required String title,
  required String message,
  required String code,
  String? advice,
  bool critical = false,
}) => showDialog<void>(
  context: context,
  barrierDismissible: !critical,
  builder: (ctx) => PopScope(
    canPop: !critical,
    child: AlertDialog(
      scrollable: true,
      insetPadding: const EdgeInsets.all(16),
      title: Text(title),
      content: SizedBox(
        width: 480,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SafetySection(
              critical ? '작업을 중단하세요' : '확인할 사항',
              message,
              warning: true,
            ),
            if (advice != null) Text(advice),
            DiagnosticDetails(code),
          ],
        ),
      ),
      actions: [
        FilledButton(
          autofocus: true,
          onPressed: () => Navigator.pop(ctx),
          child: const Text('확인'),
        ),
      ],
    ),
  ),
);

String savedPair(String a, String b, String? direction, String type) {
  final pair = switch (direction) {
    'w1_to_w2' => '$a → $b',
    'w2_to_w1' => '$b → $a',
    'undirected' => '$a ↔ $b (방향 없음)',
    'unknown' => '$a · $b (방향 미정)',
    _ => '$a · $b (방향 확인 필요)',
  };
  return '$pair · $type';
}

const recoveryStopMessage =
    '데이터 복원과 원본 복구에 실패했습니다. 앱을 종료하고 지원을 요청하세요. 추가 입력이나 복원을 시도하지 마세요. 기존 백업과 앱 폴더를 그대로 보관하세요.';

const refreshMessage =
    '데이터 복원은 완료되었지만 화면 갱신에 실패했습니다. 앱을 다시 실행하세요. 복원을 반복하지 마세요.';
