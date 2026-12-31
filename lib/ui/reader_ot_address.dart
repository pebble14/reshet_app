part of 'reader_address.dart';

// P-5 · 고정 WLC 버전별 WEB 구약 대응 코드와 같은 번호로 안내할 장의 양끝(포함).
// 두 판본의 절·표제 순서가 같고 OSHB 대체 주소의 출발·도착 장이 아닌 731개 장만 허용한다.
// 새 버전은 원자료 대조와 양방향 회귀 검사 후에만 추가한다.
const _otBooks = {
  'Gen': (
    web: 'GEN',
    version: '0526e5c9a5fb4d907847645f954ed3d1268fa69decbd872056cedd2668d86449',
    chapters: [(1, 30), (33, 50)],
  ),
  'Exod': (
    web: 'EXO',
    version: '04868367cdacb6ccdc61488e923e20f918172042e6437842a0621f63ac5b847f',
    chapters: [(1, 6), (9, 20), (23, 40)],
  ),
  'Lev': (
    web: 'LEV',
    version: 'e21e70265c9ef500182f8ccb4f4e1186e5a79e1169d24cef23cc479baf07b191',
    chapters: [(1, 4), (7, 27)],
  ),
  'Num': (
    web: 'NUM',
    version: '02e4febfcc027d10b3e35e4f091eae67a40d26f37b6254faac6b4af053fe4896',
    chapters: [(1, 15), (18, 24), (27, 28), (31, 36)],
  ),
  'Deut': (
    web: 'DEU',
    version: '04f8087442a1e67a631cd70f2ac4e42fe0a780ae132edb165a3a29f3f290358f',
    chapters: [(1, 11), (14, 21), (24, 27), (30, 34)],
  ),
  'Josh': (
    web: 'JOS',
    version: 'a066200ab2269c0a86a2e9ba119a3d0fce8c5f7ecc44bb53ec134b83dffc6006',
    chapters: [(1, 24)],
  ),
  'Judg': (
    web: 'JDG',
    version: '3b3a909f04041dbd52dc6b7293a96ce75d94db8a90fdeda878943db7b8fac57f',
    chapters: [(1, 21)],
  ),
  'Ruth': (
    web: 'RUT',
    version: 'fb6a2660383c7176941cb87b2be182ef634b66d49d057635869f4d9cb1f0a11e',
    chapters: [(1, 4)],
  ),
  '1Sam': (
    web: '1SA',
    version: '960432732c22286b82d80b6b25af8d10dc5f2e82a4e5e48b2e3a1b1eea17f3cb',
    chapters: [(1, 19), (22, 22), (25, 31)],
  ),
  '2Sam': (
    web: '2SA',
    version: 'e7793e141ed94eadbd2dfb23936abbb4062e81a7dcd41114a6e36644f50b8333',
    chapters: [(1, 17), (20, 24)],
  ),
  '1Kgs': (
    web: '1KI',
    version: '832ba10f605dce34c4888ee0a795d91edc2b293391d6ae9c36c36c6350761a3e',
    chapters: [(1, 3), (6, 17), (19, 19), (21, 21)],
  ),
  '2Kgs': (
    web: '2KI',
    version: '056db5393beaef0a1159d9bcaac7dfd865df9bab2eb240ea90e9fa3f0c0e7449',
    chapters: [(1, 10), (13, 25)],
  ),
  '1Chr': (
    web: '1CH',
    version: '8b59992b6607c6ca0fc423813be8cc244f011c1da32bc8485c0c0f581a897ed4',
    chapters: [(1, 4), (7, 11), (13, 29)],
  ),
  '2Chr': (
    web: '2CH',
    version: '507294e8ca0fcf31ec25fe62fa24a7f2581f53116519bf08cfe96ff85e9c99fb',
    chapters: [(3, 12), (15, 36)],
  ),
  'Ezra': (
    web: 'EZR',
    version: 'fb28ff697d0ee17eba5b4db47fb7261ee1870cea0d5701bfc77c9e28d4138129',
    chapters: [(1, 10)],
  ),
  'Neh': (
    web: 'NEH',
    version: 'be082e95c206469122455b9849d4dd08da50c817732d8198c1beece90402801a',
    chapters: [(1, 2), (5, 6), (8, 8), (11, 13)],
  ),
  'Esth': (
    web: 'EST',
    version: 'f9b5b8adaf504dcac409bb6a27c9328967f47eeb4e920070cd53ef5301299019',
    chapters: [(1, 10)],
  ),
  'Job': (
    web: 'JOB',
    version: '7db3311184122f37a8fd52f3c7c0c4a6d2da7b77ee82f4fdb26bcba9171d297f',
    chapters: [(1, 39), (42, 42)],
  ),
  'Ps': (
    web: 'PSA',
    version: 'fe55eef316a65fb0f46d833d526ca2fd722e86ff7339f1a39f0c5b7f9062ced2',
    chapters: [
      (1, 2),
      (10, 10),
      (33, 33),
      (43, 43),
      (71, 71),
      (91, 91),
      (93, 97),
      (99, 99),
      (104, 107),
      (111, 118),
      (135, 137),
      (146, 150),
    ],
  ),
  'Prov': (
    web: 'PRO',
    version: '964f99c00239b53b854c4686c99490c8d1ac7664784a30afdfc23781a3abb161',
    chapters: [(1, 31)],
  ),
  'Eccl': (
    web: 'ECC',
    version: '2dfc858d19048f6479eca33b9fe781c2d7e9059e9ae3ab0b37b802d3afec02bb',
    chapters: [(1, 3), (6, 12)],
  ),
  'Song': (
    web: 'SNG',
    version: '5cd6ae36d32c059aaf794af5a5eaed914ac643486db3e412eb0b969760db82ca',
    chapters: [(1, 5), (8, 8)],
  ),
  'Isa': (
    web: 'ISA',
    version: '0807678de609bdef284bed5400b94ddab570d101b593c7f59ae1939015572fa2',
    chapters: [(1, 7), (10, 62), (65, 66)],
  ),
  'Jer': (
    web: 'JER',
    version: '1a7ad7bc26a2cae1d3964230e8eb73043bc1f32505cb86cd69a25261dc39f493',
    chapters: [(1, 7), (10, 52)],
  ),
  'Lam': (
    web: 'LAM',
    version: 'be68fc6a913313367280c2596e28733ee8cf877c12a65227237733b40d0248c4',
    chapters: [(1, 5)],
  ),
  'Ezek': (
    web: 'EZK',
    version: '90bf8adfa66b2f6695c702263fe668755c99c6afc386202c12de4f704f5d4e46',
    chapters: [(1, 19), (22, 48)],
  ),
  'Dan': (
    web: 'DAN',
    version: 'bc69d0fa9708dacb11ea6d587509250bf1bcc1b4343eac2d6e97f8b41518fc0d',
    chapters: [(1, 2), (7, 12)],
  ),
  'Hos': (
    web: 'HOS',
    version: 'f38ae44a3a97d142768bd5f4d40e77b69265184f9a5aec9e6af1b9b226e8daae',
    chapters: [(3, 10)],
  ),
  'Joel': (
    web: 'JOL',
    version: 'c0fefc6881afe949b023968106cdccc05a690734b8bb6e9aa48914d77e5369af',
    chapters: [(1, 1)],
  ),
  'Amos': (
    web: 'AMO',
    version: '6ad94c6a18076762f1a458720c62156d354e5111ee25719b7792b70792d0084d',
    chapters: [(1, 9)],
  ),
  'Obad': (
    web: 'OBA',
    version: '1e893e552a7ed7e2e6d4048637ff5da8a2853a9e4432f4095cede80b959d850c',
    chapters: [(1, 1)],
  ),
  'Jonah': (
    web: 'JON',
    version: '1e1afcc3aaba1399d5c884ee106894c6bfca87c8c81fa57783ab75a923eee17d',
    chapters: [(3, 4)],
  ),
  'Mic': (
    web: 'MIC',
    version: '267e111adc1b941e32444816af07aa136ecde02cb315cd42597f78b393e67a01',
    chapters: [(1, 3), (6, 7)],
  ),
  'Nah': (
    web: 'NAM',
    version: '5993b28bdbee3c922e3e93002d343a655493e8bd45e3472f3b62d77beadcb62c',
    chapters: [(3, 3)],
  ),
  'Hab': (
    web: 'HAB',
    version: '2592b212d816775adc8dac46bd0c46263982c308a186dde64dfb8239c57bd2d1',
    chapters: [(1, 3)],
  ),
  'Zeph': (
    web: 'ZEP',
    version: 'eb5bd2a745fba1ffeed31dfafd834ce7c290929c992390be1a2b9451d22dea2e',
    chapters: [(1, 3)],
  ),
  'Hag': (
    web: 'HAG',
    version: '26ebbae4fe491cf89ce70e1264cbcbf66a562b497cb214b677e67a9a43ad545c',
    chapters: [(1, 2)],
  ),
  'Zech': (
    web: 'ZEC',
    version: '2e287c8d0e0abd3bf601eb8ef9b4ee6ca3ae12cf36c0ed1612a7dcca54a2e777',
    chapters: [(3, 14)],
  ),
  'Mal': (
    web: 'MAL',
    version: '1583e6a701406dce7b8c2bf85e3522ec31383756de130685fc7c2eb6df8964b2',
    chapters: [(1, 2)],
  ),
};

bool allowsOtAddress(ReadingBook source, ReadingBook target, Passage verse) {
  final (oshb, web) = source.edition == 'OSHB'
      ? (source, target)
      : (target, source);
  final rule = _otBooks[oshb.code];
  final chapter = int.tryParse(verse.chapter);
  if (rule == null ||
      rule.web != web.code ||
      chapter == null ||
      chapter.toString() != verse.chapter ||
      !RegExp(r'^[1-9][0-9]*$').hasMatch(verse.verse)) {
    return false;
  }
  return rule.chapters.any((span) => span.$1 <= chapter && chapter <= span.$2);
}
