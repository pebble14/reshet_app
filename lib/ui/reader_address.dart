import '../data/repositories/scripture_repository.dart';

part 'reader_ot_address.dart';

// 판본별 코드를 직접 대응한다. 같은 책이어도 절 대응은 별도로 검증한다.
const _aliases = {
  'EXOD': 'EXO',
  'DEUT': 'DEU',
  'JOSH': 'JOS',
  'JUDG': 'JDG',
  'RUTH': 'RUT',
  '1SAM': '1SA',
  '2SAM': '2SA',
  '1KGS': '1KI',
  '2KGS': '2KI',
  '1CHR': '1CH',
  '2CHR': '2CH',
  'EZRA': 'EZR',
  'ESTH': 'EST',
  'PS': 'PSA',
  'PROV': 'PRO',
  'ECCL': 'ECC',
  'SONG': 'SNG',
  'EZEK': 'EZK',
  'JOEL': 'JOL',
  'AMOS': 'AMO',
  'OBAD': 'OBA',
  'JONAH': 'JON',
  'NAH': 'NAM',
  'ZEPH': 'ZEP',
  'ZECH': 'ZEC',
  'MATT': 'MAT',
  'MAR': 'MRK',
  'MARK': 'MRK',
  'LUKE': 'LUK',
  'JOHN': 'JHN',
  'JOH': 'JHN',
  'ACTS': 'ACT',
  '1COR': '1CO',
  '2COR': '2CO',
  'PHIL': 'PHP',
  '1THESS': '1TH',
  '2THESS': '2TH',
  '1TIM': '1TI',
  '2TIM': '2TI',
  'TITUS': 'TIT',
  'PHLM': 'PHM',
  'JAM': 'JAS',
  '1PET': '1PE',
  '2PET': '2PE',
  '1JO': '1JN',
  '2JO': '2JN',
  '3JO': '3JN',
  '1JOHN': '1JN',
  '2JOHN': '2JN',
  '3JOHN': '3JN',
  'JUDE': 'JUD',
};
String readerBookKey(String key) =>
    _aliases[key.toUpperCase()] ?? key.toUpperCase();

const addressOnlyStatus = '같은 주소 · 대응 미확인';

// 확인한 RP 기본판 27권의 원자료와 분석 버전이다. 변이판과 별도 본문은 제외한다.
const _rpVersions = {
  'MAT': (
    'f098a3be6c8a7ecf406189ff41000f7933adf41d522fc6b6484b303314820d5d',
    'a46e3b9d3f02df1ad2022757474c46fd939517d9457a38f7b253efd6eca7e7d8',
  ),
  'MAR': (
    '80e7a72edb34474381c0287b58e2feea1d2495bf8318503dbaee570d4c056550',
    'fddcfeeb7f03cd2bd7be230725f78e2a16b872cdb97dc92703f9dc2cffb28261',
  ),
  'LUK': (
    'b10f69efc318aa5efd8acaa511717846a9c327897b8bcd0a447d80f2447007c9',
    '9d6a5f8fe318248a31b955665318aca2335c59552e45faab1950dbed4fdd0a8e',
  ),
  'JOH': (
    '06251d70a77f4d17e8dbde054e82ee947ef7834378348e5bcfa938803b42447b',
    'c1c004f56e931630ac98cb973dea8b2da4d5220d707cd66fe980cb8c11e1fa9c',
  ),
  'ACT': (
    '19f3ebe60c312e1f5400c2454f6220eb2596b0d52479c7c7f7a8d7a4cc7f91e3',
    '8c884a9e23384b20bf92aefcdf161c08c79d80f9ffa194e7e7164cec27d3880c',
  ),
  'ROM': (
    '0cda390213ff3782ceeb6a99a2686d541fb298977186ade0f60b024a17b92981',
    '6140de6671ea420772a4539e9fd215fddb6650f7053b99a020b993cb6172ae6b',
  ),
  '1CO': (
    '3df74494005fbde8705623f9f5c58225dbe53138a3c21d544b175220d3ba455a',
    '6e08733db7ebb24b1128b1d4482599e5dc0f1b09f10fb497fc44f4ad61156f77',
  ),
  '2CO': (
    '500e00228db3b04f5eff6de2dc2614ff44dba60b7085a194f96e2c121b2adad9',
    'e1da5707a783cf4c9ea46f586a947594767b6a2913ee9f302bf07d450a874dae',
  ),
  'GAL': (
    '0eb3b8e924e9c7c826b1bc189c272f9020f37b00e305ccc519521ffc4d2b71bb',
    'eec74c4ce35ea37a6108d977c757792f5cb6ab3e8b09f8d4d8a069d806fe8c58',
  ),
  'EPH': (
    'd6d0f6c83d616350e5f78a26af2f6ac5f9836f8b98ef3703526ee90ebad0591d',
    '4843b25ffbb0bc70c26f02ee023c9677c2d42cd0acaafacb50b42752f74bb533',
  ),
  'PHP': (
    'ff818b91ba818894fcf9bf901e93687611307f0c020cba6a5d2308111fee82f6',
    '641aeac650308906dc9d637fb7dadc9a3157939137c4dced8970dbee153f35f1',
  ),
  'COL': (
    '2ff3f88b702d59e31192de87ccbf97f8478704c9fffc8be606090d74fa21c7f8',
    '8f0e6549e0f6180dc51d2e6b14e60e6f574643db5c231c1683e4daf908ff3bd2',
  ),
  '1TH': (
    '06889bdfcaef08c16ecbe65141acbc66c04a5498fb39780b7e3278e25381c814',
    '5f6c0c71d2ecf38a7e3b91390f7ead6b1e3873de63c88276c4ddec68ccd407c9',
  ),
  '2TH': (
    '0cfbe3d62e5ba1933608fa1a89566c353264b620f3679e4c8d39b673123f4967',
    '06306adf0008dbcfba4a0371dbdc765e1180c29ab266e8399d34f39aaed8f929',
  ),
  '1TI': (
    '09ff4375a477e1836492fc2bb8ff64de460e264db928f709474b211f6be524b4',
    '4053c4780be4e5b5a155e8ff15760ca14b92bc3b942649012dc5f22b16050a43',
  ),
  '2TI': (
    'baf93b830c393d9b99d5b924bc223af6580daac150b78a783cfaa3b19fd7984f',
    '3858c4dcb1544dc5bb16b1a4172a2b81db740bcf8efa956686c3c86ce161bf73',
  ),
  'TIT': (
    '1e18cf9ac5e168baee75ba9041209ad3fa251cc0a8214a6b253dc463514ef063',
    '5711b70e93e749376f12c0c252a1238bcf9ea7748378fb53c62b766f434469d4',
  ),
  'PHM': (
    '2af01ed66ab87fc6ba13e5fd5a607db8d223f2b143f8ec7352091ac091a9baf3',
    'dfd3146e2631ecc43b609d943085eabcce355a625bd1cd55b3f2a9d8f7658bfb',
  ),
  'HEB': (
    '3fd70fa4077efa736ebb8ac33fdde6bc5d6460ac14b51ae5c4acfea90e6c51ba',
    'a2978d3a0458fbf565d3a13353dd883185334f0184d4389eef3c1d385285b671',
  ),
  'JAM': (
    'aedd167524683df076f8a6a0518347a4788f8f7b3130122e0a9ca2ce0d0ab8e0',
    '9b6543a9adecdb3a1c871b3c613e4e760a646bb23f5fc3b3f3235dd0d1b11676',
  ),
  '1PE': (
    '78bced495de92e84be3210e879fdb5d10d0aa0b4d3f68003a33c11e7702667fd',
    'fb55a3d4cbe3f52809492b5fb0a0b1e08757aa586ca4cdb58d310571285fbd4c',
  ),
  '2PE': (
    '28cc901bb641c65d747bc05874f76f7caf325835cb9b043d1c772b74330f9c64',
    '9b44ffcf9fb2e04808bb90dc6ff2446d862d9cb2beeda1a1400947894ae94d54',
  ),
  '1JO': (
    '4a5837d952c3bdf1b46b25f73aab153af788aba65914165d3e17f3dcdcd03af8',
    '20861515f3af3db6ab731afdd44737f06f5de6f2c96899042a7fb32848f871bf',
  ),
  '2JO': (
    'ffe5d0b2b96458edc279cbc1197d4cd87fbf843cd20cdf0db22516f17aa7ca85',
    'e65c07bcb0ecfd3d2fd4dc806f998f77523d17e986049c4105902109eeb356f7',
  ),
  '3JO': (
    '2b19485c09429cbecc20e74a6ba3b01a10781f3c4a736c0c5f95535be6b82e77',
    '969332153c6d49cae274bd7372928f8be04efb4ba2b5851520a67a1d2ffa5742',
  ),
  'JUD': (
    'f3c4ae23ff6bfe32e318fb9a713b548faa3ef29f28912b17a24b51d5a9fddc2d',
    '88729e0a8af554468b6b0d29772c949dfd662c7ce965137e55d1aa3e7f3b6c93',
  ),
  'REV': (
    'ed98308c411311fea00e4eb501b86a78f297e536a62d27baf1a96298673a9c23',
    '5c8fbd1c231de84ff3ab34f733d152ef9b61faf4d9d315d5ec57a7c9c18655a5',
  ),
};

const sblVersion =
    '45182a81b099112149b7f8194f2c5ec7bcb1b2fc6990540877ae37fa3f0767c3';
const webVersion =
    'b9d3c346ca744451a0061599d800125107ac5ffbfda0a45cbb3a068e3c00c003';

bool addressVersionMatches(ReadingBook b) => switch (b.edition) {
  'OSHB' => _otBooks[b.code]?.version == b.version && b.parsing.isEmpty,
  'RP' => _rpVersions[b.code] == (b.version, b.parsing),
  'SBL' => b.version == sblVersion && b.parsing.isEmpty,
  'WEB' => b.version == webVersion && b.parsing.isEmpty,
  _ => false,
};

bool supportsAddressSync(String source, String target) {
  if ((source == 'OSHB' && target == 'WEB') ||
      (source == 'WEB' && target == 'OSHB')) {
    return true;
  }
  const editions = {'SBL', 'RP', 'WEB'};
  return source != target &&
      editions.contains(source) &&
      editions.contains(target);
}

// TAG_SBL과 WEB의 분절 연결을 SBLGNT에 대신 적용하지 않는다.
bool hasSplitAddress(ReadingBook book, Passage v, String target) =>
    ((book.edition == 'SBL' && target == 'WEB') ||
        (book.edition == 'WEB' && target == 'SBL')) &&
    readerBookKey(book.code) == '2CO' &&
    v.chapter == '13' &&
    (v.verse == '12' || v.verse == '13');

// 같은 주소가 여러 번 있는 판본에서 첫 행을 임의로 고르지 않는다.
typedef _Address = (String, String);
final _indexes = Expando<Map<_Address, int>>();
int? uniqueAddress(ReadingBook book, Passage verse) {
  final index = _indexes[book] ??= _indexBook(book);
  return index[(verse.chapter, verse.verse)];
}

Map<_Address, int> _indexBook(ReadingBook book) {
  final index = <_Address, int>{};
  for (final (i, v) in book.rows.indexed) {
    final key = (v.chapter, v.verse);
    index[key] = index.containsKey(key) || v.occurrence != 1 ? -1 : i;
  }
  return index;
}
