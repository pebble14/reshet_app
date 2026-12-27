import 'dart:io';
import 'dart:isolate';
import 'package:path/path.dart' as p;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'approved_content_sha256.dart';

class OccurrenceError implements Exception {
  const OccurrenceError(this.message);
  final String message;
  @override
  String toString() => message;
}

typedef IndexRow = Map<String, Object?>;

/// 원본 작업 DB의 경로·연결·마이그레이션을 사용하지 않는다.
class OccurrenceSource {
  OccurrenceSource(this.root);
  final Directory root;
  Database? _db;
  static (String, int, DateTime, DateTime, String)? _checked;

  Future<void> open() async {
    final file = File(p.join(root.path, 'occurrences.sqlite'));
    final sidecar = File('${file.path}.sha256');
    if (!await file.exists() || !await sidecar.exists()) {
      throw const OccurrenceError('용례 색인 미설치 · 원문 묶음의 색인과 해시 파일을 확인하세요.');
    }
    final expected = (await sidecar.readAsString()).trim();
    final stat = await file.stat();
    final signature = (
      file.absolute.path,
      stat.size,
      stat.modified,
      stat.changed,
      expected,
    );
    if (_checked != signature) {
      final path = file.path;
      final actual = await Isolate.run(
        () => ApprovedContentSha256.file(File(path)),
      );
      if (actual != expected) {
        throw const OccurrenceError('용례 색인 손상 · 파일 해시 불일치');
      }
      _checked = signature;
    }
    final db = await databaseFactoryFfi.openDatabase(
      file.absolute.path,
      options: OpenDatabaseOptions(readOnly: true, singleInstance: false),
    );
    _db = db;
    await db.execute('PRAGMA query_only=ON');
    if ((await db.rawQuery('PRAGMA user_version')).single.values.single != 1) {
      throw const OccurrenceError('지원하지 않는 용례 색인 버전');
    }
    final meta = {
      for (final row in await db.rawQuery('SELECT key,value FROM metadata'))
        row['key']: row['value'],
    };
    if (meta['generator'] != 'occurrences-v1' || meta['reader_schema'] != '3') {
      throw const OccurrenceError('지원하지 않는 용례 자료 버전');
    }
    final manifest = File(p.join(root.path, 'catalog.json'));
    if (!await manifest.exists() ||
        await ApprovedContentSha256.file(manifest) != meta['catalog_sha256']) {
      throw const OccurrenceError('원문과 용례 색인 버전 불일치 · 같은 묶음이 필요합니다.');
    }
  }

  Future<void> close() async {
    final db = _db;
    _db = null;
    await db?.close();
  }

  Future<List<IndexRow>> totals(String code) => _db!.rawQuery(
    'SELECT profile,count(*) n FROM hit WHERE strong=? GROUP BY profile',
    [code],
  );

  // RP의 한 단어에 서로 다른 두 번호가 있으면 해당 번호의 분석만 사용한다.
  // 복합 기본키(profile,strong)부터 찾도록 순서를 고정한다.
  // 일반 JOIN은 일부 집계에서 해당 판본의 위치 전체를 먼저 읽는다.
  static const _from = """
    FROM hit h
    CROSS JOIN location l ON l.profile=h.profile AND l.origin=h.origin
    CROSS JOIN analysis a ON a.origin=h.origin
    WHERE h.profile=? AND h.strong=?
    AND (h.profile!='RP' OR cast(a.raw AS integer)=cast(substr(h.strong,2) AS integer))
  """;
  Future<List<IndexRow>> filters(String profile, String code) => _db!.rawQuery(
    """
    SELECT l.book,a.morphology $_from
    GROUP BY l.book_order,l.book,a.morphology ORDER BY l.book_order,a.morphology
  """,
    [profile, code],
  );

  Future<({int hits, int verses, List<IndexRow> rows})> page(
    String profile,
    String code,
    String? book,
    String? form,
    List<int>? after,
    int limit,
  ) async {
    final args = <Object>[profile, code, ?book, ?form];
    final selection =
        """$_from
      ${book != null ? 'AND l.book=?' : ''} ${form != null ? 'AND a.morphology=?' : ''}
    """;
    final counts = after == null
        ? (await _db!.rawQuery("""
      SELECT coalesce(sum(n),0) hits,count(*) verses FROM (
        SELECT count(DISTINCT h.origin) n $selection GROUP BY l.book,l.chapter,l.verse
      )
    """, args)).single
        : null;
    const sort =
        'l.book_order,l.verse_order,coalesce(l.token,2147483647),h.origin';
    final rows = await _db!.rawQuery(
      """
      WITH results AS (
        SELECT l.*,group_concat(DISTINCT a.morphology) forms
        $selection
        ${after == null ? '' : 'AND ($sort) > (?,?,?,?)'}
        GROUP BY h.origin ORDER BY $sort LIMIT ?
      )
      SELECT r.*,o.surface,o.reading,o.raw_position,o.ref
      FROM results r JOIN occurrence o ON o.id=r.origin
      ORDER BY r.book_order,r.verse_order,coalesce(r.token,2147483647),r.origin
    """,
      [...args, ...?after, limit],
    );
    return (
      hits: counts?['hits'] as int? ?? 0,
      verses: counts?['verses'] as int? ?? 0,
      rows: rows,
    );
  }
}
