import 'dart:convert';

typedef TranslationRange = ({
  String edition,
  String version,
  String parsing,
  String book,
  String chapter,
  String verse,
  int occurrence,
  int? start,
  int? end,
  String reading,
  String reference,
  bool citation,
});
typedef TranslationEvidence = ({
  String kind,
  int? range,
  String? wordId,
  String? strong,
  String source,
  String version,
  String location,
  String reading,
  String form,
  String reason,
});

enum TranslationStatus { draft, review, confirmed }

class TranslationText {
  TranslationText({
    required this.body,
    required List<TranslationRange> ranges,
    List<TranslationEvidence> evidence = const [],
    this.reason = '',
    this.question = '',
  }) : ranges = List.unmodifiable(ranges),
       evidence = List.unmodifiable(evidence) {
    if (ranges.isEmpty || !ranges.any((r) => !r.citation)) {
      throw ArgumentError('본문 범위가 필요합니다.');
    }
    for (final r in ranges) {
      if ([
            r.edition,
            r.version,
            r.book,
            r.chapter,
            r.verse,
            r.reading,
            r.reference,
          ].any((s) => s.trim().isEmpty) ||
          r.book != book ||
          r.occurrence < 0 ||
          (r.start == null) != (r.end == null) ||
          (r.start != null && (r.start! < 0 || r.end! <= r.start!))) {
        throw ArgumentError('원문 범위 오류');
      }
    }
    for (final e in evidence) {
      if ([
            e.kind,
            e.source,
            e.version,
            e.location,
          ].any((s) => s.trim().isEmpty) ||
          e.range != null && (e.range! < 0 || e.range! >= ranges.length)) {
        throw ArgumentError('근거 연결 오류');
      }
    }
  }
  final String body, reason, question;
  final List<TranslationRange> ranges;
  final List<TranslationEvidence> evidence;
  String get book => ranges.first.book;
}

typedef TranslationState = ({
  String unit,
  int generation,
  int head,
  int? confirmed,
  TranslationText text,
  int cursor,
  int anchor,
  bool pending,
  TranslationStatus status,
});
typedef TranslationRevision = ({
  int seq,
  String id,
  TranslationStatus status,
  TranslationText text,
  int? restoredFrom,
  String saved,
});

/// v1 고정 순서. 원자료와 연결이 끊겨도 당시 출처와 위치를 읽는다.
abstract final class TranslationCodec {
  static String range(TranslationRange r) => jsonEncode([
    r.edition,
    r.version,
    r.parsing,
    r.book,
    r.chapter,
    r.verse,
    r.occurrence,
    r.start,
    r.end,
    r.reading,
    r.reference,
    r.citation,
  ]);
  static TranslationRange readRange(String raw) {
    final a = jsonDecode(raw) as List;
    if (a.length != 12) throw const FormatException('범위 형식');
    return (
      edition: a[0] as String,
      version: a[1] as String,
      parsing: a[2] as String,
      book: a[3] as String,
      chapter: a[4] as String,
      verse: a[5] as String,
      occurrence: a[6] as int,
      start: a[7] as int?,
      end: a[8] as int?,
      reading: a[9] as String,
      reference: a[10] as String,
      citation: a[11] as bool,
    );
  }

  static String evidence(TranslationEvidence e) => jsonEncode([
    e.kind,
    e.range,
    e.wordId,
    e.strong,
    e.source,
    e.version,
    e.location,
    e.reading,
    e.form,
    e.reason,
  ]);
  static TranslationEvidence readEvidence(String raw) {
    final a = jsonDecode(raw) as List;
    if (a.length != 10) throw const FormatException('근거 형식');
    return (
      kind: a[0] as String,
      range: a[1] as int?,
      wordId: a[2] as String?,
      strong: a[3] as String?,
      source: a[4] as String,
      version: a[5] as String,
      location: a[6] as String,
      reading: a[7] as String,
      form: a[8] as String,
      reason: a[9] as String,
    );
  }

  static String draft(TranslationText t) => jsonEncode([
    t.body,
    t.reason,
    t.question,
    t.ranges.map(range).toList(),
    t.evidence.map(evidence).toList(),
  ]);
  static TranslationText readDraft(String raw) {
    final a = jsonDecode(raw) as List;
    if (a.length != 5) throw const FormatException('초안 형식');
    return TranslationText(
      body: a[0] as String,
      reason: a[1] as String,
      question: a[2] as String,
      ranges: (a[3] as List).cast<String>().map(readRange).toList(),
      evidence: (a[4] as List).cast<String>().map(readEvidence).toList(),
    );
  }
}
