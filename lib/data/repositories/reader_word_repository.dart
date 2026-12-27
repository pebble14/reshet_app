import '../../database/database_service.dart';
import '../../domain/home/home_search_result_display_item.dart';
import '../../domain/word/oshb_grammar.dart';
import 'research_approval_repository.dart';
import 'scripture_repository.dart';
import 'strong_source_repository.dart';
import 'word_repository.dart';

class ReaderWordRepository {
  final words = WordRepository();
  Future<List<HomeSearchResultDisplayItem>> candidates(String code) async {
    final normalized = StrongSourceRepository.normalize(code);
    if (normalized == null) throw const FormatException('번호 미확정');
    final all = await words.searchStrongExactMap(normalized, limit: 0x7fffffff);
    if (all.isEmpty) return const [];
    final states = await const ResearchApprovalRepository().statuses(
      all.map((e) => e.wordId).toList(),
    );
    return [for (final row in all) row.withStatus(states?[row.wordId])];
  }

  Future<String> grammar(TokenAnalysis entry) async {
    if (entry.reading != 'TAGNT' && entry.reading != 'RP') {
      return explainOshb(entry.code);
    }
    final db = DatabaseService.currentWorkDatabase;
    if (db == null) return 'RMAC 자료 미설치';
    final found = await db.rawQuery(
      'SELECT k.* FROM RMAC_TABLE_KR k INNER JOIN RMAC_TABLE e ON e.RMAC=k.RMAC WHERE k.RMAC=?',
      [entry.code],
    );
    if (found.length != 1) return '해석 미확인';
    const columns = [
      'Part_of_Speech',
      'Tense',
      'Voice',
      'Mood',
      'Person',
      'Case',
      'Number',
      'Gender',
      'Degree',
      'Form',
    ];
    final labels = columns
        .map((k) => found.single[k])
        .whereType<String>()
        .where((s) => s.trim().isNotEmpty);
    return labels.isEmpty ? '해석 미확인' : labels.join(' · ');
  }
}
