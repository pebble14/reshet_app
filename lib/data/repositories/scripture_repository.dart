import 'dart:convert';
import 'dart:io';
import 'package:path/path.dart' as p;
import '../../database/approved_content_sha256.dart';

const readingNames = {
  'OSHB': 'OSHB · 기록형',
  'LXX': 'Brenton · 칠십인역',
  'WEB': 'WEB · 영어',
  'RP': 'RP 2018–2023',
  'SBL': 'SBLGNT v1.2',
  'TAGNT': 'TAGNT · NA27 또는 NA28',
  'TAG_SBL': 'TAGNT · SBL',
  'TAG_Byz': 'TAGNT · Byz',
  'RP_PA': 'RP · PA',
  'RP_ACT24': 'RP · ACT24',
  'RP_var': 'RP · 이문 포함',
  'RP_var_PA': 'RP · 이문 포함 PA',
  'RP_var_ACT24': 'RP · 이문 포함 ACT24',
};

String credits(String edition, int schema) {
  final source = switch (edition.split('_').first) {
    'OSHB' =>
      'WLC 4.20 · Original work of the Open Scriptures Hebrew Bible available at https://github.com/openscriptures/morphhb · CC BY 4.0',
    'TAGNT' || 'TAG' =>
      'STEP Bible · Tyndale House Cambridge · https://www.STEPBible.org/ · CC BY 4.0\n판본 표지로 선별한 통합 자료이며 개별 인쇄판과 다를 수 있습니다.',
    'RP' =>
      'Robinson–Pierpont Byzantine Textform 2018 with 2023 adjustments · CC0 1.0 · https://github.com/byztxt/byzantine-majority-text',
    'SBL' =>
      'Michael W. Holmes, General Editor. Copyright 2010 Logos Bible Software and the Society of Biblical Literature. CC BY 4.0 · https://github.com/Faithlife/SBLGNT',
    'WEB' =>
      'World English Bible Updated · Public Domain · https://ebible.org/engwebp/',
    _ =>
      'Brenton Greek Septuagint · Public Domain · https://ebible.org/grcbrent/',
  };
  return '$source\n\nReshet 읽기 형식 $schema · 본문과 표제를 추출해 위치 색인을 만들고 공백과 서식을 화면에 맞게 조정했습니다. 분석과 주석은 본문과 구분합니다.${source.contains('CC BY') ? '\nhttps://creativecommons.org/licenses/by/4.0/' : ''}';
}

class ReaderError implements Exception {
  const ReaderError(this.message);
  final String message;
  @override
  String toString() => message;
}

class TokenAnalysis {
  const TokenAnalysis(
    this.reading,
    this.surface,
    this.raw,
    this.lemma,
    this.code,
    this.numbers,
    this.warnings, [
    this.simpleStrong,
    this.editions,
  ]);
  final String? simpleStrong, editions;
  final String reading, surface, raw, lemma, code;
  final List<String> numbers, warnings;
  factory TokenAnalysis.decode(List row) => TokenAnalysis(
    row[0],
    row[1],
    row[2],
    row[3],
    row[4],
    List<String>.from(row[5]),
    List<String>.from(row[6]),
    row.length > 7 ? row[7] : null,
    row.length > 8 ? row[8] : null,
  );
  static List<TokenAnalysis> group(List values) => [
    for (final v in values) TokenAnalysis.decode(v),
  ];
}

class Passage {
  const Passage(
    this.chapter,
    this.verse,
    this.occurrence,
    this.units,
    this.references,
    this.notes, [
    this.analyses = const [],
    this.looseReadings = const [],
    this.order = 'base',
    this.previousPositions = const [],
  ]);
  final String order;
  final List<int> previousPositions;
  // v2 화면의 순번을 같은 원자료 참조에서 유도한 v3 위치로 옮긴다.
  (int, int) previousRange(int start, int end) {
    if (start < 0 || end <= start || end > previousPositions.length) {
      throw const ReaderError('이전 범위 확인 필요');
    }
    final pos = previousPositions.indexOf(start);
    if (pos < 0 || pos + end - start > previousPositions.length) {
      throw const ReaderError('이전 위치 확인 필요');
    }
    for (int j = start; j < end; j++) {
      if (previousPositions[pos + j - start] != j) {
        throw const ReaderError('어순 변경 · 이전 범위 보존');
      }
    }
    return (pos, pos + end - start);
  }

  final String chapter, verse;
  final int occurrence;
  final List<String> units;
  final List<Object?> references;
  final List<String> notes;
  final List<List<TokenAnalysis>> analyses;
  final List<TokenAnalysis> looseReadings;
  List<TokenAnalysis> at(int i) => analyses.isEmpty ? const [] : analyses[i];
  String get status => units.isNotEmpty
      ? "본문"
      : notes.isNotEmpty
      ? "각주만 있음"
      : "빈 절";
  String get label =>
      (verse == 'd' ? '표제' : verse) + (occurrence == 1 ? '' : ' ($occurrence)');
  String get ref => '$chapter:$label';
}

class ReadingBook {
  const ReadingBook(
    this.edition,
    this.code,
    this.version,
    this.source,
    this.rows, [
    this.parsing = '',
    this.schema = 2,
  ]);
  final String edition, code, version, source, parsing;
  final int schema;
  static final _digest = RegExp(r'^[a-fA-F0-9]{64}$');
  String get analysisInfo => parsing.isEmpty
      ? ''
      : _digest.hasMatch(parsing)
      ? '분석 원본 SHA-256\n$parsing'
      : '변환 규칙 버전 · $parsing';
  String get sourceInfo => [
    credits(edition, schema),
    source,
    if (_digest.hasMatch(version)) '원자료 SHA-256\n$version',
    if (analysisInfo.isNotEmpty) analysisInfo,
  ].join('\n');
  final List<Passage> rows;
  int find(String chapter, String verse, [int occurrence = 1]) =>
      rows.indexWhere(
        (v) =>
            v.chapter == chapter &&
            v.verse == verse &&
            v.occurrence == occurrence,
      );
}

typedef BookInfo = ({
  int schema,
  String version,
  String source,
  String hash,
  String parsing,
  int rows,
});

class ScriptureFiles {
  ScriptureFiles(this.root);
  final Directory root;
  Future<List<int>> checked(String name, String expected) async {
    final file = File(p.join(root.path, name));
    if (!await file.exists()) throw const ReaderError('파일 미설치');
    final bytes = await file.readAsBytes();
    if (ApprovedContentSha256.bytes(bytes).toLowerCase() != expected) {
      throw const ReaderError('해시 불일치');
    }
    return bytes;
  }

  Future<Map<String, Map<String, BookInfo>>> index() async {
    final hash = await File(p.join(root.path, 'catalog.sha256')).readAsString();
    final data = jsonDecode(
      utf8.decode(await checked('catalog.json', hash.trim())),
    );
    if (![2, 3].contains(data['schema'])) {
      throw const ReaderError('지원하지 않는 자료 버전');
    }
    final result = <String, Map<String, BookInfo>>{};
    for (final edition in readingNames.keys) {
      final entries = data['books'][edition] as Map<String, dynamic>;
      result[edition] = {};
      for (final entry in entries.entries) {
        if (!RegExp(r'^[a-zA-Z0-9]+$').hasMatch(entry.key)) {
          throw const ReaderError('색인 오류');
        }
        final v = entry.value;
        result[edition]![entry.key] = (
          schema: data['schema'] as int,
          source: v['source'] as String,
          version: v['version'] as String,
          hash: v['hash'] as String,
          parsing: v['parsing'] as String,
          rows: v['rows'] as int,
        );
      }
    }
    return result;
  }

  Future<ReadingBook> read(String edition, String book, BookInfo info) async {
    final raw = await checked('${edition}_$book.gz', info.hash);
    final data = jsonDecode(utf8.decode(gzip.decode(raw))) as List;
    final rows = <Passage>[];
    final seen = <String, int>{};
    for (final v in data) {
      final row = Passage(
        v[0],
        v[1],
        v[2],
        List<String>.from(v[3]),
        List<Object?>.from(v[4]),
        v.length > 5 ? List<String>.from(v[5]) : const <String>[],
        v.length > 6
            ? [for (final group in v[6]) TokenAnalysis.group(group)]
            : const [],
        v.length > 7 ? TokenAnalysis.group(v[7]) : const [],
        v.length > 8 ? v[8] : 'base',
        v.length > 9 ? List<int>.from(v[9]) : const <int>[],
      );
      final n = seen.update(
        '${row.chapter}.${row.verse}',
        (x) => x + 1,
        ifAbsent: () => 1,
      );
      if (info.parsing == 'tagnt-v3' &&
          (row.previousPositions.length != row.units.length ||
              !const {'base', 'moved', 'source'}.contains(row.order) ||
              row.analyses.any(
                (g) => g.length != 1 || g.first.simpleStrong == null,
              ))) {
        throw const ReaderError('TAGNT 자료 오류');
      }
      if (n != row.occurrence ||
          (row.analyses.isNotEmpty &&
              row.analyses.length != row.units.length) ||
          row.units.any((u) => u.isEmpty) ||
          (row.references.isNotEmpty &&
              row.references.length != row.units.length)) {
        throw const ReaderError('색인 오류');
      }
      rows.add(row);
    }
    if (rows.isEmpty || rows.length != info.rows) {
      throw const ReaderError('색인 오류');
    }
    return ReadingBook(
      edition,
      book,
      info.version,
      info.source,
      rows,
      info.parsing,
      info.schema,
    );
  }
}

class ScriptureRepository {
  ScriptureRepository(Directory root) : _files = ScriptureFiles(root);
  factory ScriptureRepository.portable() => ScriptureRepository(
    Directory(
      p.join(File(Platform.resolvedExecutable).parent.path, 'scripture'),
    ),
  );
  final ScriptureFiles _files;
  Directory get sourceDirectory => _files.root;
  Map<String, Map<String, BookInfo>> _index = {};
  final _cache = <String, ReadingBook>{};
  Future<void> open() async {
    try {
      _cache.clear();
      _index = await _files.index();
    } on ReaderError {
      rethrow;
    } on FileSystemException {
      throw const ReaderError('실행 파일 옆의 scripture 자료를 확인하세요.');
    } catch (_) {
      throw const ReaderError('색인 오류');
    }
  }

  // 대응 없음은 상대 절 대신 비교 대상 판본 목록과 버전을 고정한다.
  String editionStamp(String edition) {
    final entries = _index[edition];
    if (entries == null || entries.isEmpty) throw const ReaderError('판본 미설치');
    return ApprovedContentSha256.bytes(
      utf8.encode(
        jsonEncode([
          for (final code in entries.keys.toList()..sort())
            [
              code,
              entries[code]!.version,
              entries[code]!.parsing,
              entries[code]!.hash,
            ],
        ]),
      ),
    );
  }

  List<String> books(String edition) => _index[edition]!.keys.toList();
  Future<ReadingBook> load(String edition, [String? book]) async {
    try {
      book ??= books(edition).first;
      final id = '$edition/$book';
      if (_cache.containsKey(id)) return _cache[id]!;
      final result = await _files.read(edition, book, _index[edition]![book]!);
      if (_cache.length >= 6) _cache.remove(_cache.keys.first);
      return _cache[id] = result;
    } on ReaderError {
      rethrow;
    } on FileSystemException {
      throw const ReaderError('자료 읽기 실패');
    } catch (_) {
      throw const ReaderError('색인 오류');
    }
  }
}
