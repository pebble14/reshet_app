import 'package:flutter/foundation.dart';
import '../data/repositories/research_approval_repository.dart';
import '../data/repositories/word_repository.dart';
import '../domain/word/approval_summary.dart';
import '../domain/word/meaning_approval.dart';
import 'word_search_query.dart';

class ApprovalSummaryController extends ChangeNotifier {
  final repository = const ResearchApprovalRepository();
  final words = WordRepository();
  ApprovalSummary? data;
  Object? error;
  bool loading = true;
  int _request = 0;
  String query;
  List<String>? matches;

  ApprovalSummaryController(this.query) {
    ResearchApprovalRepository.revision.addListener(refresh);
    refresh();
  }

  Future<void> refresh() async {
    final ticket = ++_request;
    loading = true;
    error = null;
    notifyListeners();
    try {
      final summary = await repository.summary();
      if (ticket != _request) return;
      final ids = summary == null ? null : await _search(summary, query);
      if (ticket != _request) return;
      data = summary;
      matches = ids;
    } catch (e) {
      if (ticket != _request) return;
      error = e;
    }
    loading = false;
    notifyListeners();
  }

  Future<List<String>?> _search(ApprovalSummary summary, String keyword) async {
    if (keyword.isEmpty) return null;
    // 모든 실제 어휘 수를 상한으로 삼아 필터 전에 결과가 잘리지 않도록 한다.
    final results = await runWordSearchQuery(
      repository: words,
      query: keyword,
      includeApprovals: false,
      limit:
          summary.strong.length +
          summary.other.length +
          summary.ambiguous.length,
    );
    return results.map((e) => e.wordId).toList();
  }

  Future<void> search(String text) async {
    query = text.trim();
    final summary = data;
    if (summary == null || loading || error != null) return refresh();
    final ticket = ++_request;
    loading = true;
    notifyListeners();
    try {
      final ids = await _search(summary, query);
      if (ticket != _request) return;
      matches = ids;
    } catch (e) {
      if (ticket != _request) return;
      error = e;
    }
    loading = false;
    notifyListeners();
  }

  List<ApprovalWord> filtered(WordScope scope, MeaningStatus? status) {
    final rows = data!
        .words(scope)
        .where((e) => status == null || e.status == status);
    final order = matches;
    if (order == null) return rows.toList();
    final registered = {
      for (final e in rows)
        if (!e.missing) e.id!: e,
    };
    final key = query.toUpperCase().replaceFirstMapped(
      RegExp(r'^([HG])0+'),
      (m) => m[1]!,
    );
    return [
      for (final id in order) ?registered[id],
      for (final row in rows)
        if (row.missing && row.strong == key) row,
    ];
  }

  @override
  void dispose() {
    ++_request;
    ResearchApprovalRepository.revision.removeListener(refresh);
    super.dispose();
  }
}
