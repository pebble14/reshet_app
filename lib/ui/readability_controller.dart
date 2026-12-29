import 'package:flutter/foundation.dart';
import '../data/repositories/readability_preferences.dart';

class ReadabilityController extends ChangeNotifier {
  ReadabilityController(this._sizes, {ReadabilityPreferences? preferences})
    : _store = preferences ?? ReadabilityPreferences();
  final ReadabilityPreferences _store;
  ReadingSizes _sizes;
  ReadingSizes get sizes => _sizes;
  bool _saving = false;
  bool get saving => _saving;
  bool _closed = false;
  @override
  void dispose() {
    _closed = true;
    super.dispose();
  }

  Future<bool> apply(ReadingSizes next) async {
    if (_saving || _closed) return false;
    _saving = true;
    notifyListeners();
    try {
      if (!await _store.save(next)) return false;
      _sizes = next;
      return true;
    } catch (_) {
      return false;
    } finally {
      _saving = false;
      if (!_closed) notifyListeners();
    }
  }
}
