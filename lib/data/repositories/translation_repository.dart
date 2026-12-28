import 'dart:convert';
import 'dart:typed_data';
import '../../database/verified_destination.dart';
import '../models/translation.dart';
import '../models/translation_export.dart';
import '../models/translation_progress.dart';
import '../../database/translation_store.dart';
import '../../database/translation_schema.dart';
import '../../database/database_service.dart';
import '../../database/word_id_migration.dart';

class TranslationRepository {
  const TranslationRepository();
  String newUnit() => generateWordUuid();
  Future<TranslationStore> _store() async {
    TranslationSchema.checkWritable();
    return TranslationStore(await DatabaseService.openDatabaseFile());
  }

  Future<TranslationState?> load(String unit) async =>
      (await _store()).load(unit);
  Future<List<ExportUnit>> exportUnits({String? book, String? unit}) async =>
      (await _store()).exportUnits(book: book, unit: unit);
  Future<String> saveMarkdown(String path, String content) => writeVerifiedFile(
    path,
    Uint8List.fromList(utf8.encode(content)),
    extension: '.md',
  );
  Future<List<TranslationProgress>> progress() async =>
      (await _store()).progress();
  Future<List<String>> units([String? book]) async =>
      (await _store()).units(book);
  Future<List<TranslationRevision>> history(String unit) async =>
      (await _store()).history(unit);
  Future<TranslationState> autosave(
    String unit,
    int generation,
    TranslationText text, {
    required int cursor,
    required int anchor,
  }) async => (await _store()).write(
    unit,
    generation,
    text,
    cursor: cursor,
    anchor: anchor,
  );
  Future<TranslationState> save(
    String unit,
    int generation,
    TranslationText text,
    TranslationStatus status,
  ) async => (await _store()).write(unit, generation, text, status: status);
  Future<TranslationState> restore(TranslationState current, int seq) async =>
      (await _store()).write(
        current.unit,
        current.generation,
        current.text,
        status: TranslationStatus.draft,
        restore: seq,
      );
}
