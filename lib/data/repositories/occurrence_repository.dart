import 'dart:io';
import 'package:path/path.dart' as p;
import '../../database/occurrence_source.dart';
import 'scripture_repository.dart';
export '../../database/occurrence_source.dart' show OccurrenceError;

String? occurrenceCode(String? input) {
  final m = RegExp(
    r'^([GH])(\d+)$',
  ).firstMatch(input?.trim().toUpperCase() ?? '');
  if (m == null) return null;
  final n = int.tryParse(m[2]!);
  if (n == null || n < 1 || n > (m[1] == 'G' ? 5624 : 8674)) return null;
  return '${m[1]}${n.toString().padLeft(4, "0")}';
}

typedef OccurrenceFilter = ({String profile, String? book, String? form});
typedef OccurrencePage = ({int hits, int verses, List<Occurrence> rows});
typedef OccurrenceContext = ({ReadingBook book, int row, Set<int> positions});

class Occurrence {
  Occurrence._(IndexRow r)
    : profile = r['profile'] as String,
      book = r['book'] as String,
      ref = r['ref'] as String,
      chapter = r['chapter'] as String,
      verse = r['verse'] as String,
      repeat = r['repeat_no'] as int,
      token = r['token'] as int?,
      origin = r['origin'] as int,
      rawPosition = r['raw_position'] as int,
      forms = r['forms'] as String,
      reading = r['reading'] as String,
      surface = r['surface'] as String,
      alignment = r['alignment'] as String,
      row = r['verse_order'] as int,
      bookOrder = r['book_order'] as int;
  final String profile,
      book,
      ref,
      chapter,
      verse,
      forms,
      reading,
      surface,
      alignment;
  final int repeat, origin, row, bookOrder, rawPosition;
  final int? token;
  List<int> get _cursor => [bookOrder, row, token ?? 2147483647, origin];
  String get address => '$chapter:$verse${repeat == 1 ? "" : " ($repeat)"}';
}

class OccurrenceRepository {
  OccurrenceRepository(Directory root)
    : _source = OccurrenceSource(root),
      scripture = ScriptureRepository(root);
  factory OccurrenceRepository.portable() => OccurrenceRepository(
    Directory(
      p.join(File(Platform.resolvedExecutable).parent.path, 'scripture'),
    ),
  );
  final OccurrenceSource _source;
  final ScriptureRepository scripture;
  static const limit = 50;
  bool _closed = false;

  Future<void> open() async {
    try {
      await _source.open();
      await scripture.open();
    } catch (e) {
      await close();
      if (e is ReaderError || e is OccurrenceError) rethrow;
      throw const OccurrenceError('용례 색인을 읽을 수 없습니다. 설치 자료를 확인하세요.');
    } finally {
      if (_closed) await _source.close();
    }
  }

  Future<void> close() async {
    _closed = true;
    await _source.close();
  }

  Future<Map<String, int>> totals(String code) async {
    final profiles = code.startsWith('H')
        ? ['OSHB']
        : ['TAGNT', 'TAG_SBL', 'TAG_Byz', 'RP'];
    final data = {
      for (final r in await _source.totals(code)) r['profile']: r['n'] as int,
    };
    return {for (final k in profiles) k: data[k] ?? 0};
  }

  Future<Map<String, Set<String>>> filters(String code, String profile) async {
    final map = <String, Set<String>>{};
    for (final r in await _source.filters(profile, code)) {
      map
          .putIfAbsent(r['book'] as String, () => <String>{})
          .add(r['morphology'] as String);
    }
    return map;
  }

  Future<OccurrencePage> page(
    String code,
    OccurrenceFilter filter, {
    Occurrence? after,
  }) async {
    final page = await _source.page(
      filter.profile,
      code,
      filter.book,
      filter.form,
      after?._cursor,
      limit,
    );
    return (
      hits: page.hits,
      verses: page.verses,
      rows: page.rows.map(Occurrence._).toList(),
    );
  }

  Future<OccurrenceContext> contextFor(String code, Occurrence hit) async {
    final b = await scripture.load(hit.profile, hit.book);
    const mismatch = OccurrenceError('원문 위치와 색인이 일치하지 않습니다.');
    if (hit.row < 0 || hit.row >= b.rows.length) throw mismatch;
    final v = b.rows[hit.row];
    if (v.chapter != hit.chapter ||
        v.verse != hit.verse ||
        v.occurrence != hit.repeat) {
      throw mismatch;
    }
    bool matches(TokenAnalysis a) =>
        a.numbers.any((n) => occurrenceCode(n) == code);
    final positions = {
      for (final (j, group) in v.analyses.indexed)
        if (group.any(matches)) j,
    };
    final token = hit.token;
    if (token == null) {
      if (!v.looseReadings.any((a) => matches(a) && a.surface == hit.surface)) {
        throw mismatch;
      }
      positions.clear();
    } else {
      if (!positions.contains(token) ||
          !v.at(token).any((a) => matches(a) && a.surface == hit.surface)) {
        throw mismatch;
      }
      if (hit.profile.startsWith('TAG') && v.references[token] != hit.ref) {
        throw mismatch;
      }
    }
    return (book: b, row: hit.row, positions: positions);
  }
}
