// https://hb.openscriptures.org/parsing/HebrewMorphologyCodes.html
String explainOshb(String code) {
  const language = {'H': '히브리어', 'A': '아람어'};
  if (code.length < 2 || !language.containsKey(code[0])) return '해석 미확인';
  final stems = code[0] == 'H'
      ? const {
          'q': '칼',
          'N': '니팔',
          'p': '피엘',
          'P': '푸알',
          'h': '히필',
          'H': '호팔',
          't': '히트파엘',
          'o': '폴렐',
          'O': '폴랄',
          'r': '히트폴렐',
          'Q': '칼 수동',
        }
      : const {
          'q': '페알',
          'Q': '페일',
          'p': '파엘',
          'a': '아펠',
          'h': '하펠',
          'P': '이트파알(ithpaal)',
          'i': '이트페엘',
          'H': '호팔',
          'e': '샤펠',
          's': '사펠',
        };
  const types = {
    'N': {'c': '보통명사', 'p': '고유명사', 'g': '민족명사'},
    'A': {'a': '형용사', 'g': '민족 형용사', 'c': '기수', 'o': '서수'},
    'P': {'d': '지시대명사', 'f': '부정대명사', 'i': '의문대명사', 'p': '인칭대명사', 'r': '관계대명사'},
    'S': {'p': '대명사 접미사', 'd': '방향 접미사', 'h': '첨가 헤', 'n': '첨가 눈'},
    'T': {
      'a': '긍정사',
      'd': '정관사',
      'e': '권유사',
      'i': '의문사',
      'j': '감탄사',
      'm': '지시사',
      'n': '부정사(否定)',
      'o': '직접목적어 표지',
      'r': '관계사',
    },
    'R': {'d': '정관사 결합 전치사'},
  };
  const forms = {
    'p': '완료형',
    'q': '연속 완료형',
    'i': '미완료형',
    'w': '연속 미완료형',
    'h': '청유형',
    'j': '지시형',
    'v': '명령형',
    'r': '능동 분사',
    's': '수동 분사',
    'a': '절대 부정형',
    'c': '연계 부정형',
  };
  const keys = {
    'p': {'1': '1인칭', '2': '2인칭', '3': '3인칭'},
    'g': {'m': '남성', 'f': '여성', 'c': '공통성', 'b': '양성'},
    'n': {'s': '단수', 'd': '쌍수', 'p': '복수'},
    's': {'a': '절대형', 'c': '연계형', 'd': '한정형'},
  };
  String describe(String part) {
    const simple = {'C': '접속사', 'D': '부사', 'R': '전치사'};
    if (simple.containsKey(part)) return simple[part]!;
    if (part.length < 2) return '해석 미확인';
    final fields = <String>[];
    var rest = part.substring(2);
    var pattern = '';
    if (part[0] == 'V') {
      if (part.length < 3 || forms[part[2]] == null) return '동사 · 해석 미확인';
      fields.addAll(['동사', stems[part[1]] ?? '어간 해석 미확인', forms[part[2]]!]);
      rest = part.substring(3);
      pattern = switch (part[2]) {
        'r' || 's' => 'gns',
        'a' || 'c' => '',
        _ => 'pgn',
      };
    } else {
      final type = types[part[0]]?[part[1]];
      if (type == null) return '해석 미확인';
      fields.add(type);
      pattern = switch (part[0]) {
        'N' || 'A' => 'gns',
        'P' || 'S' => 'pgn',
        _ => '',
      };
    }
    for (var i = 0; i < rest.length; i++) {
      if (rest[i] == 'x') continue;
      fields.add(
        i >= pattern.length ? '해석 미확인' : keys[pattern[i]]![rest[i]] ?? '해석 미확인',
      );
    }
    return fields.join(' · ');
  }

  return [
    language[code[0]]!,
    ...code.substring(1).split('/').map(describe),
  ].join(' / ');
}
