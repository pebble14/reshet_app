import 'translation.dart';

enum ExportStyle {
  plain('번역문 전용'),
  evidence('근거 포함'),
  review('검토용');

  const ExportStyle(this.label);
  final String label;
}

typedef ExportRevision = ({
  TranslationText text,
  TranslationStatus status,
  int seq,
  bool pending,
});
typedef ExportUnit = ({ExportRevision current, ExportRevision? confirmed});
typedef MarkdownPreview = ({String content, int count, int skipped});

String _safe(String s) => s
    .replaceAll('&', '&amp;')
    .replaceAll('<', '&lt;')
    .replaceAll('>', '&gt;')
    .replaceAllMapped(RegExp(r'[\\`*_\[\]~|]'), (m) => '\\${m[0]}')
    .replaceAllMapped(
      RegExp(r'^([ \t]*\d*)([#>+\-=.)])', multiLine: true),
      (m) => '${m[1]}\\${m[2]}',
    )
    .replaceAll(RegExp(r'\r\n?|\n'), '  \n');

String _address(TranslationRange r, String Function(String) name) {
  final repeat = r.occurrence > 1 ? ' (${r.occurrence})' : '';
  final part = r.start == null ? '' : ' [${r.start! + 1}–${r.end}]';
  return '${_safe(name(r.book))} ${_safe(r.chapter)}:${_safe(r.verse)}$repeat$part';
}

int _compare(ExportRevision a, ExportRevision b) {
  final x = a.text.ranges.firstWhere((r) => !r.citation);
  final y = b.text.ranges.firstWhere((r) => !r.citation);
  int order(String a, String b) {
    final n = int.tryParse(a), m = int.tryParse(b);
    if (n == null && m == null) return a.compareTo(b);
    if (n == null) return 1;
    if (m == null) return -1;
    return n.compareTo(m);
  }

  for (final d in [
    x.book.compareTo(y.book),
    order(x.chapter, y.chapter),
    order(x.verse, y.verse),
    x.occurrence.compareTo(y.occurrence),
    (x.start ?? 0).compareTo(y.start ?? 0),
    x.edition.compareTo(y.edition),
  ]) {
    if (d != 0) return d;
  }
  return 0;
}

MarkdownPreview renderTranslation(
  List<ExportUnit> units, {
  required bool confirmed,
  required ExportStyle style,
  required bool notes,
  required String Function(String) name,
}) {
  final rows = <ExportRevision>[];
  for (final u in units) {
    final r = confirmed ? u.confirmed : u.current;
    if (r != null && r.text.body.trim().isNotEmpty) rows.add(r);
  }
  // 같은 구간의 여러 문단은 조회 시의 생성 순서를 유지한다.
  final ordered = rows.indexed.toList()
    ..sort((a, b) {
      final result = _compare(a.$2, b.$2);
      return result != 0 ? result : a.$1.compareTo(b.$1);
    });
  final out = StringBuffer(
    '# 개인 번역 · ${confirmed ? '확정본' : '최신 작업본'} · ${style.label}\n',
  );
  for (final (_, row) in ordered) {
    final t = row.text;
    final status = switch (row.status) {
      TranslationStatus.draft => '초안',
      TranslationStatus.review => '검토',
      TranslationStatus.confirmed => '확정',
    };
    final seq = row.pending ? '자동 저장' : '개정 ${row.seq}';
    final refs = t.ranges
        .where((r) => !r.citation)
        .map((r) => _address(r, name))
        .join(', ');
    out.write('\n## $refs · $status · $seq\n\n${_safe(t.body)}\n');
    if (style == ExportStyle.plain) continue;
    out.writeln('\n### 원전과 근거\n');
    for (final (i, r) in t.ranges.indexed) {
      out.writeln(
        '- ${r.citation ? '인용' : '구간'} ${i + 1} · ${_address(r, name)} · ${_safe(r.edition)} · ${_safe(r.version)} · ${_safe(r.reading)}',
      );
    }
    for (final e in t.evidence) {
      final kind = switch (e.kind) {
        'word' => '관련 어휘',
        'occurrence' => '용례',
        'variant' => '이문 선택',
        _ => '근거',
      };
      final parts = [
        kind,
        if (e.range != null) '구간 ${e.range! + 1}',
        if (e.strong != null) e.strong!,
        e.location,
        if (e.kind != 'variant' || notes) e.reading,
        e.form,
        if (e.kind != 'variant') e.source,
        e.version,
        if (notes && e.reason.isNotEmpty) '이유 · ${e.reason}',
      ];
      out.writeln(
        '- ${parts.where((v) => v.isNotEmpty).map(_safe).join(' · ')}',
      );
    }
    if (notes) {
      if (t.reason.isNotEmpty) out.writeln('\n판단 이유 · ${_safe(t.reason)}');
      if (t.question.isNotEmpty) out.writeln('\n미해결 질문 · ${_safe(t.question)}');
    }
    if (style == ExportStyle.review) {
      out.writeln(
        '\n### 검토표\n\n- [ ] 채택 원전과 범위 확인\n- [ ] 번역문과 근거 대조\n- [ ] 미해결 질문 확인\n\n검토 의견 · ',
      );
    }
  }
  return (
    content: out.toString(),
    count: rows.length,
    skipped: units.length - rows.length,
  );
}
