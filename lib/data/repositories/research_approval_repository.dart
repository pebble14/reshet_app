import 'package:sqflite_common/sqlite_api.dart';
import '../../database/relation_approval_store.dart';
import '../../domain/word/relation_approval.dart';
import '../../database/database_service.dart';
import '../../database/meaning_approval_store.dart';
import '../../database/word_id_migration.dart';
import '../../domain/word/meaning_approval.dart';

class ResearchApprovalRepository {
  const ResearchApprovalRepository();

  Future<T?> _relationRead<T>(Future<T> Function(Transaction) load) async {
    final db = DatabaseService.currentWorkDatabase;
    if (db == null) return null;
    return db.transaction<T?>((txn) async {
      if (!await MeaningApprovalStore.available(txn)) return null;
      return load(txn);
    }, exclusive: false);
  }

  Future<bool> hasApprovals() async =>
      await _relationRead((_) async => true) ?? false;
  Future<RelationApproval?> relation(int id) =>
      _relationRead((db) => RelationApprovalStore.current(db, id));
  Future<RelationApproval?> candidate(RelationValue value) =>
      _relationRead((db) => RelationApprovalStore.read(db, value.normalized));
  Future<List<RelationApproval>?> relations(String wordId) =>
      _relationRead((db) => RelationApprovalStore.forWord(db, wordId));
  Future<void> decideRelation(RelationRequest request) async {
    if (request.action == RelationAction.delete) {
      throw StateError('삭제는 관계 편집에서 진행하세요.');
    }
    final db = DatabaseService.currentWorkDatabase;
    if (db == null) throw StateError('작업 DB가 닫혔습니다.');
    await db.transaction(
      (txn) => RelationApprovalStore.decide(txn, request, generateWordUuid()),
    );
  }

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
