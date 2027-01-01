import 'alignment.dart';

const absentSource = 'OSHB.Jer.46.26';
const absentTarget = 'LXX';
const absentProof = 'Brenton 26:25 끝과 27 시작 사이에 독립 구간 없음';

final defaultPairs = () {
  final links = <BasicPair>[];
  void pair(
    String a,
    String b,
    String proof, {
    int start = 0,
    int? end,
    int target = 0,
    int? stop,
  }) {
    links.add((
      a: (ref: a, start: start, end: end),
      b: (ref: b, start: target, end: stop),
      proof: proof,
    ));
  }

  for (final n in [29, 30]) {
    pair('OSHB.Ps.104.$n', 'LXX.PSA.103.$n', '시편 장 번호 대조');
  }
  for (final n in [1, 2]) {
    final why = n == 1 ? '표제' : '본문 시작';
    pair('OSHB.Ps.42.$n', 'LXX.PSA.41.$n', why);
    pair('OSHB.Ps.42.$n', 'WEB.PSA.42.${n == 1 ? "d" : "1"}', why);
    pair('OSHB.Joel.3.$n', 'WEB.JOL.2.${27 + n}', 'OSHB 대체 주소 및 WEB 본문');
    pair(
      'OSHB.Deut.23.${24 + n}',
      'WEB.DEU.23.${23 + n}',
      'OSHB 대체 주소 및 WEB 본문',
    );
  }
  for (final (a, b) in [
    ('45.1', '51.31'),
    ('46.2', '26.2'),
    ('49.35', '25.15'),
    ('46.25', '26.25'),
    ('46.27', '26.27'),
  ]) {
    pair('OSHB.Jer.$a', 'LXX.JER.$b', '예레미야 단락 경계 대조');
  }
  for (final (i, n) in [(0, 12), (5, 13)]) {
    pair('SBL.2Cor.13.12', 'RP.2CO.13.$n', '인사말 분절', start: i, end: i + 5);
    pair('TAG_SBL.2Co.13.12', 'WEB.2CO.13.$n', '인사말 분절', start: i, end: i + 5);
  }
  pair('SBL.2Cor.13.13', 'RP.2CO.13.14', '축도 공통 20개', stop: 20);
  pair('RP.2CO.13.14', 'WEB.2CO.13.14', '축도와 아멘');
  pair('SBL.1Pet.1.22', 'TAG_SBL.1Pe.1.22', '해당 절의 SBL 표지와 본문 대조');
  pair('RP.1PE.1.22', 'TAG_Byz.1Pe.1.22', '해당 절의 Byz 표지와 본문 대조');
  for (final (a, b, c) in [(0, 9, 0), (11, 15, 9), (16, 20, 13)]) {
    pair(
      'RP.1PE.1.22',
      'SBL.1Pet.1.22',
      'TAGNT 출현 번호 대조',
      start: a,
      end: b,
      target: c,
      stop: c + b - a,
    );
  }
  return List<BasicPair>.unmodifiable(links);
}();
