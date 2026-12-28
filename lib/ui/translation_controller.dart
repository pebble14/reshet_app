import 'dart:async';
import 'package:flutter/foundation.dart';
import '../data/models/translation.dart';
import '../data/models/translation_export.dart';
import '../data/models/translation_progress.dart';
import '../data/repositories/translation_repository.dart';

enum DraftSaveStatus { idle, dirty, saving, saved, failed }

class TranslationController extends ChangeNotifier {
  TranslationController(
    this.repository, {
    TranslationState? initial,
    this.delay = const Duration(seconds: 1),
  }) : unit = initial?.unit ?? repository.newUnit(),
       _generation = initial?.generation ?? 0,
       _saved = initial,
       _text = initial?.text,
       _cursor = initial?.cursor ?? 0,
       _anchor = initial?.anchor ?? 0;
  final TranslationRepository repository;
  final String unit;
  final Duration delay;
  int _generation, _cursor, _anchor, _edit = 0;
  int get generation => _generation;
  bool _direct = false;
  bool get direct => _direct;
  TranslationState? _saved;
  TranslationState? get saved => _saved;
  TranslationStatus get stage =>
      _status == DraftSaveStatus.dirty ||
          _status == DraftSaveStatus.failed ||
          _status == DraftSaveStatus.saving
      ? TranslationStatus.draft
      : _saved?.status ?? TranslationStatus.draft;
  Future<List<String>> recent([String? book]) => repository.units(book);
  Future<List<ExportUnit>> exportUnits({String? book, String? unit}) =>
      repository.exportUnits(book: book, unit: unit);
  Future<String> saveMarkdown(String path, String content) =>
      repository.saveMarkdown(path, content);
  Future<List<TranslationProgress>> progress() => repository.progress();
  Future<List<TranslationRevision>> history() => repository.history(unit);

  Future<TranslationState> restore(int seq) async {
    if (!await flush() || _disposed || _saved == null) {
      throw StateError('저장되지 않은 변경');
    }
    if (_saved!.pending && !await flush(commit: TranslationStatus.draft)) {
      throw StateError('현재 초안 보존 실패');
    }
    if (_disposed || _status == DraftSaveStatus.dirty) {
      throw StateError('입력 변경');
    }
    final restored = await repository.restore(_saved!, seq);
    _saved = restored;
    _generation = restored.generation;
    _text = restored.text;
    _cursor = restored.cursor;
    _anchor = restored.anchor;
    _direct = true;
    _set(DraftSaveStatus.saved);
    return restored;
  }

  Future<TranslationState?> read(String id) => repository.load(id);
  TranslationText? _text;
  TranslationText? get text => _text;
  DraftSaveStatus _status = DraftSaveStatus.idle;
  DraftSaveStatus get status => _status;
  Object? _error;
  Object? get error => _error;
  Timer? _timer;
  bool _disposed = false;
  Future<bool> _queue = Future.value(true);
  void _set(DraftSaveStatus value) {
    _status = value;
    if (!_disposed) notifyListeners();
  }

  void edit(TranslationText value, {required int cursor, required int anchor}) {
    _text = value;
    _cursor = cursor;
    _anchor = anchor;
    _edit++;
    _timer?.cancel();
    _timer = Timer(delay, () {
      flush();
    });
    _set(DraftSaveStatus.dirty);
  }

  // 화면 이탈 전 await하고 실패 시 편집기를 유지한다.
  Future<bool> flush({TranslationStatus? commit}) {
    _timer?.cancel();
    final text = _text;
    if (text == null ||
        commit == null &&
            (_status == DraftSaveStatus.saved ||
                _status == DraftSaveStatus.idle)) {
      return _queue;
    }
    final key = _edit, cursor = _cursor, anchor = _anchor;
    _queue = _queue.then((_) async {
      if (commit == null &&
          (key != _edit || _status == DraftSaveStatus.saved)) {
        return true;
      }
      _set(DraftSaveStatus.saving);
      try {
        final state = commit == null
            ? await repository.autosave(
                unit,
                _generation,
                text,
                cursor: cursor,
                anchor: anchor,
              )
            : await repository.save(unit, _generation, text, commit);
        _saved = state;
        _generation = state.generation;
        _direct = commit != null;
        _error = null;
        _set(key == _edit ? DraftSaveStatus.saved : DraftSaveStatus.dirty);
        return key == _edit;
      } catch (e) {
        _error = e;
        _set(DraftSaveStatus.failed);
        return false;
      }
    });
    return _queue;
  }

  @override
  void dispose() {
    _disposed = true;
    _timer?.cancel();
    super.dispose();
  }
}
