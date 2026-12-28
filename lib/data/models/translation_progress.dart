import 'translation.dart';

typedef _Verse = (String, String, String, String, String, int);

class _Coverage {
  final whole = <_Verse>{};
  final partial = <_Verse>{};
  void add(List<TranslationRange> ranges) {
    for (final r in ranges) {
      if (r.citation) continue;
      final key = (
        r.edition,
        r.version,
        r.book,
        r.chapter,
        r.verse,
        r.occurrence,
      );
      (r.start == null ? whole : partial).add(key);
    }
  }

  int get included => whole.union(partial).length;
}

class TranslationProgress {
  TranslationProgress(this.book);
  final String book;
  final _counts = <TranslationStatus, int>{};
  final _current = _Coverage(), _confirmed = _Coverage();
  int _valid = 0;
  int count(TranslationStatus status) => _counts[status] ?? 0;
  int get valid => _valid;
  int get included => _current.included;
  int get whole => _confirmed.whole.length;
  int get partial => _confirmed.partial.difference(_confirmed.whole).length;
  void add(
    TranslationStatus status,
    List<TranslationRange> includedRanges,
    List<TranslationRange>? validRanges,
  ) {
    _counts[status] = count(status) + 1;
    _current.add(includedRanges);
    if (validRanges != null) {
      _valid++;
      _confirmed.add(validRanges);
    }
  }
}
