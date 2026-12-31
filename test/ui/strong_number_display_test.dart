import 'package:flutter_test/flutter_test.dart';
import 'package:reshet_app/data/repositories/occurrence_repository.dart';
import 'package:reshet_app/domain/word/relation_approval.dart';
import 'package:reshet_app/domain/word/word_detail_like_display_item.dart';
import 'package:reshet_app/ui/relation_presentation.dart';
import 'package:reshet_app/ui/strong_number_display.dart';
import 'package:reshet_app/ui/word_detail_clipboard_payload.dart';

void main() {
  for (final (prefix, limit) in [('H', 8674), ('G', 5624)]) {
    test('$prefix 전 번호에서 표시는 간결하게, 조회 키는 네 자리로 유지', () {
      for (int i = 1; i <= limit; i++) {
        final raw = prefix + i.toString().padLeft(4, '0');
        final short = '$prefix$i';
        if (displayStrong(raw) != short ||
            displayStrong(short) != short ||
            displayStrong(' ${raw.toLowerCase()} ') != short ||
            occurrenceCode(displayStrong(raw)) != raw) {
          fail('번호 표시 또는 조회 키 오류 $raw');
        }
      }
    });
  }
  test('빈 번호와 미확정·복합 표지 및 설명 문장을 변환하지 않는다', () {
    for (final v in [
      '',
      'H0000',
      'A0020',
      'H0001a',
      'G0001+G0002',
      'H0012 설명',
      '1234',
      'G-4',
    ]) {
      expect(displayStrong(v), v);
    }
  });
  test('관계 표시와 승인 비교의 원본을 분리한다', () {
    const pair = RelationValue(a: 'a', b: 'b', direction: 'w1_to_w2');
    const row = RelationApproval(pair, 'H0001', 'G0026', [], null, true);
    expect(RelationPresentation.endpoint(row, 'a'), 'H1');
    expect(RelationPresentation.endpoint(row, 'b'), 'G26');
    expect(row.endpoint('a'), 'H0001');
    expect(row.strongB, 'G0026');
    expect(
      row.matches(const RelationApproval(pair, 'H1', 'G26', [], null, true)),
      isFalse,
    );
    const empty = RelationApproval(pair, null, null, [], null, true);
    expect(RelationPresentation.endpoint(empty, 'a'), '현재 어휘 없음');
  });
  test('상세 복사에서는 번호만 바꾸고 비고와 저장값을 보존한다', () {
    const word = WordDetailLikeDisplayItem(
      displayStrongNumber: 'H0006',
      note: '가상 H0006',
    );
    final text = buildWordDetailClipboardText(word);
    expect(text, contains('스트롱 번호: H6'));
    expect(text, contains('가상 H0006'));
    expect(word.displayStrongNumber, 'H0006');
  });
}
