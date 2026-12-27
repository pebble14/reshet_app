# 3-1·3-2 기존 원문 자료와 이용 조건 검증

2026-12-26 · 개발용 기기에서 확인한 자료 목록과 도입 판단 근거. [전체 진행표](../architecture/independent_research_and_translation_progress.md) · [자료별 요구사항](../architecture/independent_research_and_translation_plan.md#5-성경-자료와-라이선스)

## 검증 결과

공식 원자료 43개와 로컬 참고 파일 7개는 각 명세와 일치했다. 앱에서 읽는 Strong 가공본 30개도 재현했다. 총 80개는 원자료·가공본·참고 파일의 합계다. 같은 파일의 인수 사본, 안내문, 개발 중간 산출물은 중복 집계하지 않았다. 이번 범위는 성경 원문·Strong·기존 대조 자료다. 전체 앱이나 기존 연구 DB의 모든 문장에 대한 권리 감사는 포함하지 않는다.

| 자료 | 판본·범위 | 확인 방법과 결과 |
| --- | --- | --- |
| OSHB | [고정본](https://github.com/openscriptures/morphhb/tree/3d15126fb1ef74867fc1434be1942e837932691f/wlc) 39권. 모든 파일에 WLC 4.20 갱신 이력 | XML 파싱 성공. 39개 모두 공개 영역과 CC BY 4.0 표기가 구분됨 |
| TAGNT | [고정본](https://github.com/STEPBible/STEPBible-Data/tree/b86d26cdb1f51729e73b5b4eb7f7ccadc5dfba39) Mat–Jhn·Act–Rev. Byz 표시는 RP 2005 기반 | 두 파일 UTF-8 해독, 머리말·판본 범례 확인. 합성 자료를 단일 판본으로 취급하지 않음 |
| 히브리어 Strong | [HebrewStrong.xml](https://github.com/openscriptures/HebrewLexicon/blob/21c9add13bc727d3a951361778e97e3ff7afd1ce/HebrewStrong.xml) 별도 버전 번호 없이 커밋으로 식별 | 8,674항목 → H 계열 JSON 18개 |
| 헬라어 Strong | [strongsgreek.xml](https://github.com/morphgnt/strongs-dictionary-xml/blob/dd6758b82f46b620804a8ea677d715844679eea1/strongsgreek.xml) v1.9 | 5,624항목 → G 계열 JSON 12개 |
| 로컬 참고 파일 | [참고 6개](../../tool/data_provenance/manifests/local_research_reference_sources.json)와 [LXXStp](../../tool/data_provenance/manifests/lxx_human_reference_source.json). 판본·가공자·허가 연결 미확인 | 7개 모두 지정 SHA-256과 일치. SQLite 읽기 전용으로 무결성 정상, 외래키 오류 0건. user_version 0은 판본 증거로 사용하지 않음 |

- [원문 명세](../../tool/data_provenance/manifests/biblical_occurrence_sources.json)와 [Strong 명세](../../tool/data_provenance/manifests/strong_sources.json)의 경로·커밋별로 공식 원본을 메모리에서 읽고 개발 캐시·인수 캐시와 각각 SHA-256을 대조했다. 43개 모두 일치했다. 두 Strong README도 고정본과 두 캐시에서 일치했다.
- OSHB·TAGNT는 [근거 조회 도구](../../tool/data_provenance/biblical_research_evidence_packet.py)가 원문 주소·단어 위치를 해석하는 입력이다. 기존 [앱 자산 선언](../../pubspec.yaml)에는 원문 41개와 로컬 참고 파일 7개가 개별 등록돼 있지 않다. 앱에서 오프라인 원문 전체를 읽는 시험은 3-4 범위다.
- [Strong 변환 도구](../../tool/data_provenance/build_strong_reader.py)는 고정 XML에서 항목과 참조를 읽어 번호 500개 단위로 나눈다. `python -B tool/data_provenance/build_strong_reader.py --check`로 14,298항목의 파일 집합과 내용을 줄바꿈 정규화 후 대조했다. [기존 고지](../legal/data_attributions.md)에 두 Strong 출처·버전·가공 내용과 라이선스가 있다.

## 용도별 판단

‘허용’은 표시된 공개 조건 범위 안에서의 이용이다. ‘조건’은 아래 고지 등을 지키는 경우다. ‘허가 필요’는 별도 허가를 확인하기 전에는 해당 용도로 채택하지 않는다는 뜻이다. ‘미확인’은 해당 파일에 적용할 명시적 근거가 부족함을 뜻한다. 개인 보관은 정당하게 취득한 사본을 전제하며, 개인적 이용에 대한 법정 예외까지 판정하지 않는다.

| 대상 | 개인 보관 | 가공 | 본인 기기 간 복사 | 앱 내장 | 공개 배포 | 상업 배포 |
| --- | --- | --- | --- | --- | --- | --- |
| OSHB 중 WLC 본문 자체 | 허용 | 허용 | 허용 | 허용 | 허용 | 허용 |
| OSHB XML·표제어·형태 분석 | 허용 | 허용 | 허용 | 조건 | 조건 | 조건 |
| TAGNT 제공 데이터 | 허용 | 허용 | 허용 | 조건 | 조건 | 조건 |
| HebrewStrong 전자 자료 | 허용 | 허용 | 허용 | 조건 | 조건 | 조건 |
| strongsgreek v1.9 | 허용 | 허용 | 허용 | 허용 | 허용 | 허용 |
| HebGrkKo.dct | 미확인 | 미확인 | 미확인 | 미확인 | 미확인 | 미확인 |
| KJV_S.sdb | 미확인 | 미확인 | 미확인 | 미확인 | 미확인 | 미확인 |
| 개역개정S.sdb·새번역.bdb | 미확인 | 미확인 | 미확인 | 허가 필요 | 허가 필요 | 허가 필요 |
| 개역한글S.sdb | 미확인 | 미확인 | 미확인 | 미확인 | 미확인 | 미확인 |
| 원전분해.sdb | 미확인 | 미확인 | 미확인 | 미확인 | 미확인 | 미확인 |
| LXXStp.bdb | 미확인 | 미확인 | 미확인 | 미확인 | 미확인 | 미확인 |

### 공개 원자료의 조건

1. [CC BY 4.0 제2·3·4조](https://creativecommons.org/licenses/by/4.0/legalcode.en)는 상업 이용 및 변형을 허용한다. 공유할 때 제공된 저작자·출처·권리 고지·면책 안내·라이선스 링크를 유지하고 수정과 선행 변경을 표시한다. 허용된 재이용을 막는 추가 제한을 부과하지 않는다. 원본을 보존하고 변환·정규화 기록을 별도로 유지한다.
2. [OSHB 고정본 LICENSE](https://github.com/openscriptures/morphhb/blob/3d15126fb1ef74867fc1434be1942e837932691f/LICENSE.md)는 WLC 본문을 공개 영역으로 설명한다. 분석과 XML을 포함할 때는 CC BY 4.0과 지정 문구 “Original work of the Open Scriptures Hebrew Bible available at https://github.com/openscriptures/morphhb”를 표시한다.
3. [STEP Bible 고정본 README](https://github.com/STEPBible/STEPBible-Data/blob/b86d26cdb1f51729e73b5b4eb7f7ccadc5dfba39/README.md)와 두 TAGNT 머리말 모두 CC BY 4.0 및 소프트웨어 수록을 명시한다. [STEP Bible](https://www.STEPBible.org/)과 Tyndale House Cambridge의 기여를 밝히고 변경 내역을 사용자에게 제공한다. 파일은 원본 재배포 대신 공식 경로 안내를 요청하고 README는 최신성·역링크를 갖춘 미러를 안내한다. Reshet는 원본 미러 운영을 피하고 공식 출처를 연결하는 방식을 권고한다. 개별 상업 판본의 본문 전체를 재구성해 배포하는 권리까지 확인한 것은 아니다.
4. [HebrewLexicon 고정본](https://github.com/openscriptures/HebrewLexicon/blob/21c9add13bc727d3a951361778e97e3ff7afd1ce/readme.md)은 원사전의 공개 영역과 전자 자료를 구분한다. Open Scriptures Hebrew Bible Project를 표시한다. [헬라어 Strong 고정본](https://github.com/morphgnt/strongs-dictionary-xml/blob/dd6758b82f46b620804a8ea677d715844679eea1/README.md)은 [CC0 1.0](https://creativecommons.org/publicdomain/zero/1.0/)이다. 재현을 위해 Ulrik Sandborg-Petersen과 버전 정보를 유지한다.
5. OSHB·TAGNT를 향후 내장할 때 기존 앱 고지에 두 자료의 지정 표시와 가공 내역을 추가해야 한다. 현행 앱 고지는 이번에 수정하지 않았다. 데이터 라이선스가 원격 저장소의 별도 프로그램 코드까지 포괄한다고 가정하지 않는다. 이번에 외부 실행 코드나 의존성을 도입하지 않았다.

### 로컬 7개 파일의 보류 근거

- [대한성서공회 저작권 표시](https://bible.bskorea.or.kr/copyright_notice)와 [허가조건](https://www.bskorea.or.kr/bbs/content.php?co_id=subpage2_3_4_3&device=pc)은 개역개정·새번역의 권리자와 컴퓨터 성경·앱 허가 구분을 확인하는 근거다. 파일명만으로 실제 판본을 확정하지 않았다. 본문 허가와 번호 연결·전자 편집 허가는 각각 필요 범위를 확인한다.
- [개역한글 FAQ](https://bskorea.or.kr/bbs/board.php?bo_table=copyright_faq&wr_id=5)에 따르면 국내 본문은 저작재산권 보호기간이 경과했으며 성명표시와 동일성 유지를 준수해야 한다. 전자본과 Strong 연결의 출처가 확인될 때까지 보유 S 파일은 보류한다.
- [Cambridge의 KJV 권리 안내](https://assets.cambridge.org/97805211/63347/copyright/9780521163347_copyright_info.pdf)는 영국 내 별도 권리 관리를 명시한다. KJV_S의 번호·편집권이나 다른 국가의 이용 조건을 이 안내로 확정할 수 없다.
- [베들레헴 공식 안내](https://bethlehembible.org/)는 사용자 데이터 추가를 지원한다. 이 사실이나 파일 형식만으로 특정 파일의 제작자나 재배포 권한을 확인할 수 없다. HebGrkKo의 한국어 사전 설명, 원전분해의 분석·정렬, LXXStp의 판본·주석·변환 이력은 별도 근거가 필요하다. LXXStp는 기존 명세에 따라 사람의 대조용으로만 구분하며 일괄 편입과 자동 정렬에서 제외한다.
- 일곱 파일 모두 원배포처·판본·가공 권리와 사용 범위가 확인되기 전에는 새 복사·변환·내장·배포 대상으로 삼지 않는다. 보유 자체에 대한 위법 판단은 하지 않았다.

## 파일별 SHA-256

2026-12-26 로컬 파일의 원래 바이트 기준이다. 앱 JSON은 체크아웃 시 줄바꿈에 따라 해시가 다를 수 있어 내용은 위 재현 검사로도 확인했다. 파일명은 각 자료의 명세 경로 기준이다.

| 구분 | 파일 | 바이트 | SHA-256 |
| --- | --- | ---: | --- |
| OSHB | `1Chr.xml` | 1014881 | `8b59992b6607c6ca0fc423813be8cc244f011c1da32bc8485c0c0f581a897ed4` |
| OSHB | `1Kgs.xml` | 1189874 | `832ba10f605dce34c4888ee0a795d91edc2b293391d6ae9c36c36c6350761a3e` |
| OSHB | `1Sam.xml` | 1206608 | `960432732c22286b82d80b6b25af8d10dc5f2e82a4e5e48b2e3a1b1eea17f3cb` |
| OSHB | `2Chr.xml` | 1222694 | `507294e8ca0fcf31ec25fe62fa24a7f2581f53116519bf08cfe96ff85e9c99fb` |
| OSHB | `2Kgs.xml` | 1115537 | `056db5393beaef0a1159d9bcaac7dfd865df9bab2eb240ea90e9fa3f0c0e7449` |
| OSHB | `2Sam.xml` | 1013552 | `e7793e141ed94eadbd2dfb23936abbb4062e81a7dcd41114a6e36644f50b8333` |
| OSHB | `Amos.xml` | 201588 | `6ad94c6a18076762f1a458720c62156d354e5111ee25719b7792b70792d0084d` |
| OSHB | `Dan.xml` | 569236 | `bc69d0fa9708dacb11ea6d587509250bf1bcc1b4343eac2d6e97f8b41518fc0d` |
| OSHB | `Deut.xml` | 1315399 | `04f8087442a1e67a631cd70f2ac4e42fe0a780ae132edb165a3a29f3f290358f` |
| OSHB | `Eccl.xml` | 285122 | `2dfc858d19048f6479eca33b9fe781c2d7e9059e9ae3ab0b37b802d3afec02bb` |
| OSHB | `Esth.xml` | 292184 | `f9b5b8adaf504dcac409bb6a27c9328967f47eeb4e920070cd53ef5301299019` |
| OSHB | `Exod.xml` | 1524391 | `04868367cdacb6ccdc61488e923e20f918172042e6437842a0621f63ac5b847f` |
| OSHB | `Ezek.xml` | 1724378 | `90bf8adfa66b2f6695c702263fe668755c99c6afc386202c12de4f704f5d4e46` |
| OSHB | `Ezra.xml` | 369918 | `fb28ff697d0ee17eba5b4db47fb7261ee1870cea0d5701bfc77c9e28d4138129` |
| OSHB | `Gen.xml` | 1859928 | `0526e5c9a5fb4d907847645f954ed3d1268fa69decbd872056cedd2668d86449` |
| OSHB | `Hab.xml` | 79467 | `2592b212d816775adc8dac46bd0c46263982c308a186dde64dfb8239c57bd2d1` |
| OSHB | `Hag.xml` | 71754 | `26ebbae4fe491cf89ce70e1264cbcbf66a562b497cb214b677e67a9a43ad545c` |
| OSHB | `Hos.xml` | 236712 | `f38ae44a3a97d142768bd5f4d40e77b69265184f9a5aec9e6af1b9b226e8daae` |
| OSHB | `Isa.xml` | 1548674 | `0807678de609bdef284bed5400b94ddab570d101b593c7f59ae1939015572fa2` |
| OSHB | `Jer.xml` | 1977728 | `1a7ad7bc26a2cae1d3964230e8eb73043bc1f32505cb86cd69a25261dc39f493` |
| OSHB | `Job.xml` | 813715 | `7db3311184122f37a8fd52f3c7c0c4a6d2da7b77ee82f4fdb26bcba9171d297f` |
| OSHB | `Joel.xml` | 105277 | `c0fefc6881afe949b023968106cdccc05a690734b8bb6e9aa48914d77e5369af` |
| OSHB | `Jonah.xml` | 80534 | `1e1afcc3aaba1399d5c884ee106894c6bfca87c8c81fa57783ab75a923eee17d` |
| OSHB | `Josh.xml` | 919916 | `a066200ab2269c0a86a2e9ba119a3d0fce8c5f7ecc44bb53ec134b83dffc6006` |
| OSHB | `Judg.xml` | 904347 | `3b3a909f04041dbd52dc6b7293a96ce75d94db8a90fdeda878943db7b8fac57f` |
| OSHB | `Lam.xml` | 167766 | `be68fc6a913313367280c2596e28733ee8cf877c12a65227237733b40d0248c4` |
| OSHB | `Lev.xml` | 1085066 | `e21e70265c9ef500182f8ccb4f4e1186e5a79e1169d24cef23cc479baf07b191` |
| OSHB | `Mal.xml` | 95722 | `1583e6a701406dce7b8c2bf85e3522ec31383756de130685fc7c2eb6df8964b2` |
| OSHB | `Mic.xml` | 145482 | `267e111adc1b941e32444816af07aa136ecde02cb315cd42597f78b393e67a01` |
| OSHB | `Nah.xml` | 69823 | `5993b28bdbee3c922e3e93002d343a655493e8bd45e3472f3b62d77beadcb62c` |
| OSHB | `Neh.xml` | 512876 | `be082e95c206469122455b9849d4dd08da50c817732d8198c1beece90402801a` |
| OSHB | `Num.xml` | 1496830 | `02e4febfcc027d10b3e35e4f091eae67a40d26f37b6254faac6b4af053fe4896` |
| OSHB | `Obad.xml` | 44626 | `1e893e552a7ed7e2e6d4048637ff5da8a2853a9e4432f4095cede80b959d850c` |
| OSHB | `Prov.xml` | 678669 | `964f99c00239b53b854c4686c99490c8d1ac7664784a30afdfc23781a3abb161` |
| OSHB | `Ps.xml` | 1925086 | `fe55eef316a65fb0f46d833d526ca2fd722e86ff7339f1a39f0c5b7f9062ced2` |
| OSHB | `Ruth.xml` | 136188 | `fb6a2660383c7176941cb87b2be182ef634b66d49d057635869f4d9cb1f0a11e` |
| OSHB | `Song.xml` | 138554 | `5cd6ae36d32c059aaf794af5a5eaed914ac643486db3e412eb0b969760db82ca` |
| OSHB | `Zech.xml` | 300202 | `2e287c8d0e0abd3bf601eb8ef9b4ee6ca3ae12cf36c0ed1612a7dcca54a2e777` |
| OSHB | `Zeph.xml` | 87313 | `eb5bd2a745fba1ffeed31dfafd834ce7c290929c992390be1a2b9451d22dea2e` |
| TAGNT | `TAGNT Mat-Jhn - Translators Amalgamated Greek NT - STEPBible.org CC-BY.txt` | 14189032 | `ab8eaaeb68e17a1dcfa34e1e9350358f22f03bc2a97244d848750ad81044bc8e` |
| TAGNT | `TAGNT Act-Rev - Translators Amalgamated Greek NT - STEPBible.org CC-BY.txt` | 15939932 | `524e32375361e6d3fa2f7ef00b87605fdc4317a762f395651a05fdc31ad031b7` |
| Strong | `strongsgreek.xml` | 2369537 | `91474213b208a4e487d35f85c10e5c90737acc69082dad15dec5431406003545` |
| Strong | `HebrewStrong.xml` | 2749042 | `a628f4f89f8bdaf2483fd3faf1abc8653cc6717758dfc9f24beb7571d9bdd0c4` |
| 앱 | `G0.json` | 105881 | `178fcefc42f5326c7de3ca0adb173a778db5185cdafc40501df60f6b53aed548` |
| 앱 | `G1.json` | 107324 | `ef8e509205f01abfe8025be8b94694c9cd0f42d0bbe3a38c3e65ef99fac6149a` |
| 앱 | `G10.json` | 115213 | `eb2c4f313ce50a375dc7e089c27072cd53d63664612f2482cb1b4cddf54994ec` |
| 앱 | `G11.json` | 27519 | `153e5b1e5ee269a9a3aa45a906d7d5ea87b97f20c1ff8829c37d1b47df8c46b2` |
| 앱 | `G2.json` | 103869 | `cf27be0dcf10189b7b2fb378118e5ba30b65d6a52c3342f07d0f8bdd94efe0d9` |
| 앱 | `G3.json` | 113135 | `51c3125649c05ad53f28bcc1efca1bd8f43264fc197c15335a3817eb9080e3fa` |
| 앱 | `G4.json` | 104464 | `ed895a28aced6e6b7958eb598f86ae0ebd14908ed0f8a877c6cf5dc88ebe063c` |
| 앱 | `G5.json` | 102236 | `f528ad830a068b45ef6482db830c8bf7caf51b5eb1f76ec042dba35f53239951` |
| 앱 | `G6.json` | 83989 | `751834e29a0bb5b6b11c58f2e0816742653e6986561a6d167f289046ad4d5bf4` |
| 앱 | `G7.json` | 112040 | `a2478c14529dfea85e037624099acec41e2e60b446b9fb781a4638d7f6adbe7a` |
| 앱 | `G8.json` | 117156 | `8a309a8505790e2b7abb9247f55386ef6d16aa727688cb2b17cb04aa38216282` |
| 앱 | `G9.json` | 112731 | `cb994ed6379fd58eae927b864e832d335520ff2ce1e4ba81458703281c6404c4` |
| 앱 | `H0.json` | 93449 | `aa9c0cc1faacaec59b15befbb3698c7e7abc27dc3b0be52106128aec8c6b3362` |
| 앱 | `H1.json` | 89122 | `7dc74e8a12292c925919230500f967c8c2eb5e695a5cf9b744e1f36f217e7d5c` |
| 앱 | `H10.json` | 93505 | `e551b16edadef5ffb27913a9a68f2140049f7f0d50f39207179146ad5ab1da56` |
| 앱 | `H11.json` | 92555 | `632e98e60b454afa6feb4ae71c1ac8e84ea15d5a1772c5c32c45be6ed6fd08b8` |
| 앱 | `H12.json` | 91590 | `c39e157e81cdec56ccd187bcd062eebb0f8df5c2df1c17e0554f9948f5adb07f` |
| 앱 | `H13.json` | 88001 | `07176e1757c953924827814cddc2658421b8d0ad9258a4828f4e5aef2ad4cdae` |
| 앱 | `H14.json` | 92549 | `e6d4e5ff39c9928d918f7f2cb7e927d8ff91cc7e00497805f5da701de8037be3` |
| 앱 | `H15.json` | 91906 | `a64dd2b63e78c44c0989152246ff1494eccba8d5db30b765ce98e0ee8459bdc4` |
| 앱 | `H16.json` | 92587 | `4b8b815a47bb60990f4d93005e847d5aa254f5e5837bdae681bddfaca102785b` |
| 앱 | `H17.json` | 31073 | `3efee4565a898d9418d5bec6782fedcd9cae403447885fd90a44ae36263b8e78` |
| 앱 | `H2.json` | 97303 | `29df7f17db8f1ba5a5c39120d531542bcfa110eedb29b71f40bf4b1df20160bb` |
| 앱 | `H3.json` | 88531 | `a440e5958ddc140775f8651b2eeaf486cc11a84f195f4ca75185b82b700daef0` |
| 앱 | `H4.json` | 87459 | `6820037ce445fd7b7b83f5e95ce9a0f5be7c5730aea96782ded46072f5e59aef` |
| 앱 | `H5.json` | 91786 | `99524d293210e1d2affd71d5aa008e369f2e2b5a5206f9d6542a7eb76ca083ad` |
| 앱 | `H6.json` | 101560 | `2941f6e83dd4b4493c18ec3b800583835aa199233fe44e9004d95fb37583db86` |
| 앱 | `H7.json` | 94387 | `84d0a1fedbffca35c014987ca5b724cdace10396ada336deadb0982eb255a88b` |
| 앱 | `H8.json` | 93746 | `5333429986698c5282319f1bd0ce6c8080e9bf0c8aa8b754e68c1a8fed784fb9` |
| 앱 | `H9.json` | 93357 | `58720cf2a5a76e36e4c924178327275de2e501e215b122e27acf0a6f426b8652` |
| 참고 | `HebGrkKo.dct` | 29671424 | `8c613d730a8606e7ed915dcc94046ac7319ff518181e56bf403d703f30893c8c` |
| 참고 | `KJV_S.sdb` | 8650752 | `afe37aa64d4c5d28e8a6b9180a672404082de2b5da05382a433480818760fb4b` |
| 참고 | `개역개정S.sdb` | 9273344 | `5096a59711bdd7a70fd13edb9a5983da8479c0b9a1680bc1331792378815def0` |
| 참고 | `개역한글S.sdb` | 9076736 | `9bd3e93df5db0e188b3785647625156f9608a07e9592aa52119553f18927fcd4` |
| 참고 | `새번역.bdb` | 7196672 | `13dba07461f7aa4eacca63b0e52b9c62d4faf97f1da4870d0a26f1f3b9c56109` |
| 참고 | `원전분해.sdb` | 58531840 | `ef055b61c947176800842dfcddc97238088227148d2b3035e1dbf74bc0b0ce92` |
| 참고 | `LXXStp.bdb` | 7733248 | `eb0cc4445d47dd85cdb9977210b39b3d459a4b075663dfecb039510fd3e671ad` |
