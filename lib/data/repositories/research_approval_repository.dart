import '../../database/database_service.dart';
import '../../database/meaning_approval_store.dart';
import '../../database/word_id_migration.dart';
import '../../domain/word/meaning_approval.dart';

class ResearchApprovalRepository {
  const ResearchApprovalRepository();

  Future<MeaningApproval?> read(String wordId) async {
    final db = DatabaseService.currentWorkDatabase;
    if (db == null) return null;
    return db.transaction((txn) async {
      if (!await MeaningApprovalStore.available(txn)) return null;
      return MeaningApprovalStore.read(txn, wordId);
    }, exclusive: false);
  }

  Future<void> decide(MeaningRequest request) async {
    final db = DatabaseService.currentWorkDatabase;
    if (db == null) throw StateError('작업 DB가 닫혔습니다.');
    await db.transaction((txn) async {
      final state = await MeaningApprovalStore.check(
        txn,
        request.expected.wordId,
        request,
      );
      await MeaningApprovalStore.decide(
        txn,
        state,
        request,
        generateWordUuid(),
      );
    });
  }
}
