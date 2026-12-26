import 'package:sqflite_common/sqlite_api.dart';
import '../domain/word/approval_caption.dart';

/// 현재 표시용 정보만 조회한다. 과거 판단의 Strong과 관계 식별자는 변경하지 않는다.
class ApprovalCaptionStore {
  static Future<Map<String, ApprovalCaption>> load(
    DatabaseExecutor db, {
    List<String>? ids,
    String? connectedTo,
  }) async {
    if (ids != null && ids.isEmpty) return {};
    final filter = ids != null
        ? 'AND w.id IN (${ids.map((_) => "?").join(",")})'
        : connectedTo == null
        ? ''
        : '''
          AND w.id IN (
            SELECT word_id_1 FROM WORD_RELATION WHERE word_id_2=?
            UNION SELECT word_id_2 FROM WORD_RELATION WHERE word_id_1=?
            UNION SELECT ?
          )''';
    final rows = await db.rawQuery(
      '''
      SELECT w.id,w.언어,e.spelling,e.transliteration,e.pronunciation,
        (SELECT m.meaning FROM word_meaning_set m WHERE m.word_id=w.id
          ORDER BY m.seq LIMIT 1) AS meaning
      FROM WORD_TABLE w
      LEFT JOIN word_expression_set e ON e.word_id=w.id AND e.is_representative=1
      WHERE COALESCE(TRIM(w.스트롱넘버),'')='' $filter
    ''',
      ids ??
          (connectedTo == null
              ? null
              : [connectedTo, connectedTo, connectedTo]),
    );
    return {
      for (final row in rows)
        row['id'] as String: ApprovalCaption(
          spelling: row['spelling'] as String?,
          transliteration: row['transliteration'] as String?,
          pronunciation: row['pronunciation'] as String?,
          language: row['언어'] as String?,
          meaning: row['meaning'] as String?,
        ),
    };
  }
}
