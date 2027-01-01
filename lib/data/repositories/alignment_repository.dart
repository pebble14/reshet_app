import 'dart:convert';
import '../models/alignment.dart';
import '../models/default_alignments.dart';
import '../../database/alignment_store.dart';
import '../../database/alignment_schema.dart';
import '../../database/approved_content_sha256.dart';
import '../../database/database_service.dart';
import '../../database/translation_schema.dart';
import 'scripture_repository.dart';

AlignmentSpan captureSpan(ReadingBook book, int row, int start, int end) {
  final v = book.rows[row];
  requireAlignment(
    start >= 0 && start < end && end <= v.units.length,
    '본문이 있는 구간을 선택하세요.',
  );
  final reference = jsonEncode([book.source, v.order, v.references]);
  return (
    id: (
      edition: book.edition,
      book: book.code,
      chapter: v.chapter,
      verse: v.verse,
      occurrence: v.occurrence,
    ),
    version: book.version,
    parsing: book.parsing,
    start: start,
    end: end,
    length: v.units.length,
    reference: reference,
    fingerprint: ApprovedContentSha256.bytes(
      utf8.encode(jsonEncode([reference, v.units])),
    ),
  );
}

typedef BasicConflict = ({String key, String label, bool same});
typedef AlignmentMatch = ({
  AlignmentRevision revision,
  List<AlignmentHit> hits,
  bool review,
});

class AlignmentRepository {
  final ScriptureRepository source;
  final List<BasicPair> defaults;
  AlignmentRepository(this.source, {List<BasicPair>? rules})
    : defaults = rules ?? defaultPairs;
  Future<AlignmentStore> _store() async {
    TranslationSchema.checkWritable();
    return AlignmentStore(await DatabaseService.openDatabaseFile());
  }

  Future<AlignmentIndex> load() async => (await _store()).load();

  // 원문 단독 시험과 오프라인 색인 조회가 새 작업 DB를 만들지 않게 한다.
  AlignmentIndex? _cached;
  Object? _connection;
  Future<AlignmentIndex> comparisonIndex() async {
    TranslationSchema.checkWritable();
    final db = DatabaseService.currentWorkDatabase;
    if (db == null) {
      if (_connection != null) throw const ReaderError('작업 DB를 다시 여세요.');
      return const AlignmentIndex.empty();
    }
    final previous = _cached;
    if (identical(_connection, db) && previous != null) {
      final stamp = await AlignmentSchema.inspect(db);
      if ((stamp == null && previous.stamp.set.isEmpty) ||
          stamp == previous.stamp) {
        return previous;
      }
    }
    final next = await AlignmentStore(db).load();
    _connection = db;
    _cached = next;
    return next;
  }

  bool hasBasicAt(AlignmentSpan from, String target) {
    if (from.id.occurrence != 1) return false;
    for (final pair in defaults) {
      final (a, b) = pair.a.ref == spanRef(from.id)
          ? (pair.a, pair.b)
          : (pair.b, pair.a);
      if (a.ref == spanRef(from.id) &&
          b.ref.startsWith('$target.') &&
          a.start < from.end &&
          from.start < (a.end ?? from.length)) {
        return true;
      }
    }
    return false;
  }

  // 기존 우선 결정의 양 끝을 함께 차단한다. 대체된 연결에서 역방향으로 우회할 수 없다.
  bool replacesAt(
    AlignmentRevision revision,
    AlignmentSpan from,
    String target,
  ) {
    if (revision.action != AlignmentAction.prefer || from.id.occurrence != 1) {
      return false;
    }
    for (final rule in revision.decisions) {
      final fields = jsonDecode(rule) as List;
      if (fields.length == 3 &&
          fields[0] == spanRef(from.id) &&
          fields[1] == target) {
        return true;
      }
      if (fields.length != 7) continue;
      for (final i in [0, 3]) {
        if (fields[i] == spanRef(from.id) &&
            (fields[3 - i] as String).startsWith('$target.') &&
            (fields[i + 1] as int) < from.end &&
            from.start < (fields[i + 2] as int? ?? from.length)) {
          return true;
        }
      }
    }
    return false;
  }

  Future<Passage> resolve(AlignmentSpan s) async {
    final id = s.id;
    final book = await source.load(id.edition, id.book);
    final row = book.find(id.chapter, id.verse, id.occurrence);
    if (row < 0 ||
        book.rows[row].units.length != s.length ||
        captureSpan(book, row, s.start, s.end) != s) {
      throw const ReaderError('원문 버전이나 위치가 변경되어 재검토가 필요합니다.');
    }
    return book.rows[row];
  }

  Future<bool> available(AlignmentData d) async {
    try {
      if (d.kind == AlignmentKind.absent &&
          source.editionStamp(d.rightEdition) != d.absenceVersion) {
        return false;
      }
      for (final s in d.spans) {
        await resolve(s);
      }
      return true;
    } on ReaderError {
      return false;
    }
  }

  List<BasicConflict> basic(AlignmentData d) {
    final conflicts = <BasicConflict>[];
    bool touches(AlignmentSpan s, BasicSpan x) =>
        s.id.occurrence == 1 &&
        spanRef(s.id) == x.ref &&
        s.start < (x.end ?? s.length) &&
        x.start < s.end;
    bool exact(AlignmentSpan s, BasicSpan x) =>
        touches(s, x) && x.start == s.start && (x.end ?? s.length) == s.end;
    String describe(BasicSpan x) => '${x.ref} [${x.start + 1}–${x.end ?? "끝"}]';
    for (final p in defaults) {
      final (a, b) = p.a.ref.startsWith('${d.leftEdition}.')
          ? (p.a, p.b)
          : (p.b, p.a);
      if (!a.ref.startsWith('${d.leftEdition}.') ||
          !b.ref.startsWith('${d.rightEdition}.')) {
        continue;
      }
      if (!d.left.any((s) => touches(s, a)) &&
          !d.right.any((s) => touches(s, b))) {
        continue;
      }
      final same =
          d.left.length == 1 &&
          d.right.length == 1 &&
          exact(d.left.single, a) &&
          exact(d.right.single, b) &&
          d.kind == AlignmentKind.full;
      conflicts.add((
        key: jsonEncode([
          p.a.ref,
          p.a.start,
          p.a.end,
          p.b.ref,
          p.b.start,
          p.b.end,
          p.proof,
        ]),
        label: '${describe(a)} ↔ ${describe(b)} · ${p.proof}',
        same: same,
      ));
    }
    if (d.spans.any(
      (s) =>
          s.id.occurrence == 1 &&
          spanRef(s.id) == absentSource &&
          (s.id.edition == d.leftEdition ? d.rightEdition : d.leftEdition) ==
              absentTarget,
    )) {
      conflicts.add((
        key: jsonEncode([absentSource, absentTarget, absentProof]),
        label: '$absentSource → $absentTarget · $absentProof',
        same:
            d.kind == AlignmentKind.absent &&
            d.left.length == 1 &&
            d.left.first.start == 0 &&
            d.left.first.end == d.left.first.length,
      ));
    }
    return conflicts;
  }

  bool rulesChanged(AlignmentRevision rev) {
    if (!rev.action.applies) return false;
    final keys = basic(rev.data).map((v) => v.key).toSet();
    return keys.length != rev.decisions.length ||
        !keys.containsAll(rev.decisions);
  }

  Future<List<AlignmentMatch>> lookup(
    AlignmentIndex index,
    AlignmentSpan from,
    String target,
  ) async {
    final matches = <AlignmentMatch>[];
    for (final r in index.active) {
      final d = r.data;
      final forward =
          from.id.edition == d.leftEdition && target == d.rightEdition;
      if (!forward &&
          !(from.id.edition == d.rightEdition && target == d.leftEdition)) {
        continue;
      }
      if (!(forward ? d.left : d.right).any((s) => overlaps(s, from))) continue;
      final review =
          rulesChanged(r) ||
          !await available(d) ||
          !(forward ? d.left : d.right).any(
            (s) =>
                overlaps(s, from) &&
                s.version == from.version &&
                s.parsing == from.parsing &&
                s.fingerprint == from.fingerprint,
          );
      matches.add((
        revision: r,
        review: review,
        hits: review ? <AlignmentHit>[] : d.lookup(from, target),
      ));
    }
    return matches;
  }

  Future<String> save(
    AlignmentIndex index,
    String? id,
    AlignmentData d,
    AlignmentAction action, {
    String change = '',
    List<String> acknowledged = const [],
  }) async {
    requireAlignment(!action.stops && action != AlignmentAction.restore);
    d.check();
    final conflicts = basic(d);
    final others = index.conflicts(d, id);
    if (action.applies) {
      requireAlignment(
        others.isEmpty,
        '다른 사용자 확정 기록이 있습니다. 해당 기록을 편집하거나 사용을 중단하세요.',
      );
      requireAlignment(
        await available(d),
        '원문 자료 또는 버전이 달라졌습니다. 범위를 다시 선택하세요.',
      );
      requireAlignment(
        !conflicts.any((c) => c.same),
        '기본 대응과 같습니다. 추가 근거는 기존 유지로 기록하세요.',
      );
      requireAlignment(
        conflicts.isEmpty
            ? action == AlignmentAction.confirm
            : action == AlignmentAction.prefer,
        '기본 대응과의 충돌을 확인하세요.',
      );
    }
    if (action == AlignmentAction.keep || action == AlignmentAction.prefer) {
      final keys = [
        for (final c in conflicts) c.key,
        for (final o in others) '${o.id}#${o.number}',
      ];
      requireAlignment(
        keys.isNotEmpty &&
            keys.length == acknowledged.length &&
            acknowledged.toSet().containsAll(keys),
        '충돌 대상을 다시 확인하세요.',
      );
    } else {
      requireAlignment(acknowledged.isEmpty);
    }
    if (id == null &&
        index.records.any(
          (r) =>
              r.last.action != AlignmentAction.delete &&
              (r.last.data.sameAs(d) || (r.current?.data.sameAs(d) ?? false)),
        )) {
      throw StateError('이미 등록된 대응입니다. 해당 기록에서 근거를 추가하세요.');
    }
    return (await _store()).append(
      index.stamp,
      id,
      d,
      action,
      change,
      decisions: acknowledged,
    );
  }

  Future<void> historyAction(
    AlignmentIndex index,
    String id,
    AlignmentAction action,
    String reason, {
    int? revision,
  }) async {
    final history = index.find(id)!;
    requireAlignment(
      action.stops || action == AlignmentAction.restore && revision != null,
    );
    requireAlignment(
      action != AlignmentAction.disable || history.current != null,
    );
    final source = revision == null
        ? history.last
        : history.revisions[revision - 1];
    await (await _store()).append(
      index.stamp,
      id,
      source.data,
      action,
      reason,
      restore: revision,
    );
  }
}
