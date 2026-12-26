import 'package:flutter/foundation.dart';
import '../../domain/word/approval_summary.dart';
import '../../database/approval_summary_store.dart';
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

  static final _revision = ValueNotifier<int>(0);
  static ValueListenable<int> get revision => _revision;

  Future<ApprovalSummary?> summary() {
    final db = DatabaseService.currentWorkDatabase;
    if (db == null) return Future.value();
    return _relationRead((txn) => ApprovalSummaryStore.read(txn, db.path));
  }

  Future<List<RelationApproval>?> connected(String id) =>
      _relationRead((txn) => ApprovalSummaryStore.relations(txn, wordId: id));

  Future<Map<String, MeaningStatus>?> statuses(List<String> ids) =>
      _relationRead((txn) async {
        final result = <String, MeaningStatus>{};
        for (var i = 0; i < ids.length; i += 400) {
          final rows = await ApprovalSummaryStore.words(
            txn,
            ids: ids.skip(i).take(400).toList(),
          );
          for (final row in rows) {
            result[row.id!] = row.status;
          }
        }
        return result;
      });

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
    _revision.value++;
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
    _revision.value++;
  }
}

/// 쓰기 트랜잭션이 성공한 뒤에만 열려 있는 현황과 검색 결과를 갱신한다.
extension ApprovalRefresh on Database {
  Future<T> approvalTransaction<T>(Future<T> Function(Transaction) body) async {
    final result = await transaction(body);
    ResearchApprovalRepository._revision.value++;
    return result;
  }
}
