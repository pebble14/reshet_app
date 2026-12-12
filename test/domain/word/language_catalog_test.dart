import 'package:flutter_test/flutter_test.dart';
import 'package:reshet_app/domain/word/language_catalog.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('loads full offline codes, Korean names and approved aliases', () async {
    final catalog = await LanguageCatalog.load();
    expect(catalog.search('').length, greaterThan(8000));
    expect(catalog['UGA']!.displayName, '우가리트어');
    for (final alias in ['우가릿어', '유가리틱어', 'Ugaritic']) {
      expect(catalog.search(alias).map((entry) => entry.code), contains('uga'));
    }
    expect(catalog['akk'], isNotNull);
    expect(catalog['qaa..qtz']!.canAssign, isFalse);
  });
}
