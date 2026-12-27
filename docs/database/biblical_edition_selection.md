# 3-3 추가 원문과 대조본 채택안

2026-12-26 · 사용자 채택 및 오프라인 검증 결과 · [전체 진행표](../architecture/independent_research_and_translation_progress.md) · [기존 자료와 권리](biblical_source_inventory_and_rights.md) · [판본 요구사항](../architecture/independent_research_and_translation_plan.md#7-robinsonpierpont-비잔틴-그리스어-신약)

## 채택 결과

| 역할 | 3-4 검증 대상 | 선정 이유와 경계 |
| --- | --- | --- |
| 비잔틴 신약 | RP `rp2018-2023` | 강세 본문·이문·Strong·형태 분석을 같은 릴리스로 확보할 수 있다. 기존 TAGNT 집계는 유지한다. |
| 그리스어 구약 대조 | Brenton `grcbrent` | 그리스어 USFM을 직접 읽을 수 있다. 본문 대조에 사용하고 자동 단어 대응은 제외한다. |
| 비평 신약 대조 | SBLGNT v1.2 | 본문과 이문 주석을 구분해 읽을 수 있다. 본문과 주석의 연결을 검증했다. 앱 표시 방식은 미정이다. |
| 영어 대조 | WEB Updated `engwebp` | 기본 66권과 Strong 속성을 제공한다. 외경 대조가 필요하면 `engwebu`로 대체한다. |
| 한국어 대조 | 개역한글 1961, 전자본은 조건부 | KorRV의 판본·장절·디지털 출처를 확인한 뒤 결정한다. 기존 S 파일 편입은 보류한다. |
| 영어 보조 대조 | CrossWire KJV 3.1 보류 | 배포 조건 표기가 상충하고 지역별 본문 권리도 별도다. |

공식 제공 파일을 메모리에서 열어 구조와 배포 조건을 대조했다. 이후 사용자가 승인한 네 판본을 개발용 기기에 확보하고 아래 3-4 검증을 수행했다. 한국어 전자본과 KJV는 포함하지 않았다.

## 1. Robinson–Pierpont

[공식 저장소](https://github.com/byztxt/byzantine-majority-text)에서 확인한 v4.0.0은 배포 묶음 버전이다. 검토 커밋은 `ec71074459e13b7ef9c3831fcc804d5e364f2dfc`이다. [LICENSE](https://github.com/byztxt/byzantine-majority-text/blob/ec71074459e13b7ef9c3831fcc804d5e364f2dfc/LICENSE)는 코드와 본문에 CC0 1.0을 명시한다. 본문·분석 파일을 오프라인으로 가공·내장·배포할 수 있다. 판본 재현을 위해 출처와 변경 기록을 보존한다.

| 판본 | 소스와 분석 | 권고 |
| --- | --- | --- |
| [rp2005](https://github.com/byztxt/byzantine-majority-text/tree/ec71074459e13b7ef9c3831fcc804d5e364f2dfc/editions/rp2005) | 공식 인쇄판 계열. 해당 디렉터리에 Strong 분석본 없음 | TAGNT Byz의 2005년 기반을 확인할 때 참조 |
| [rp2005-2019](https://github.com/byztxt/byzantine-majority-text/tree/ec71074459e13b7ef9c3831fcc804d5e364f2dfc/editions/rp2005-2019) | 2005 계열의 2019년 개정. 분석본 제공 | 이전 판본 차이 조사용 |
| [rp2018](https://github.com/byztxt/byzantine-majority-text/tree/ec71074459e13b7ef9c3831fcc804d5e364f2dfc/editions/rp2018) | 공식 인쇄판 계열. 해당 디렉터리에 Strong 분석본 없음 | 인쇄본 인용·대조용 |
| [rp2018-2023](https://github.com/byztxt/byzantine-majority-text/tree/ec71074459e13b7ef9c3831fcc804d5e364f2dfc/editions/rp2018-2023) | 2018 기반에 2023년 조정을 적용한 유지관리판. 강세·분석 원천을 별도 관리 | 비잔틴 기본 후보 |

[입력 출처](https://github.com/byztxt/byzantine-majority-text/blob/ec71074459e13b7ef9c3831fcc804d5e364f2dfc/data/raw/repo/rp2018-2023/README.md)와 [파일 명세](https://github.com/byztxt/byzantine-majority-text/blob/ec71074459e13b7ef9c3831fcc804d5e364f2dfc/editions/rp2018-2023/manifest.json)의 본문·분석 입력 커밋은 각각 `636160f7a579ac6955cd8b9714aa6a2bc797ca2f`로 이번에는 같다. 갱신 때는 두 값을 별도로 검사한다.

- 강세 본문 이문 제외·포함 CSV 각 29개, Strong·형태 분석 CSV 27개를 읽었다. 85개 모두 명세 SHA-256과 일치했다. 세 열은 장·절·텍스트이며 분석 정보는 텍스트 안에 들어 있다. TEI XML도 선택할 수 있다.
- 강세본 두 종류는 각각 7,972행, 분석본은 7,957행이다. 공통 27개 파일의 장·절 순서는 같았다. 강세본의 별도 파일 PA(요 7:53~8:11) 12행과 ACT24(행 24:6~8) 3행이 차이를 만든다. 해당 주소는 본책에도 있으므로 별도 읽기로 보존하며 기본 집계에 중복 추가하지 않는다.
- 각 종류에 빈 본문 행이 4개 있다. 예를 들어 분석본의 행 24:7은 빈 행이다. 판본·본문 계열·책·장·절·원래 위치로 식별하고 다른 판본으로 임의 보충하지 않는다. 행 수 일치만으로 단어별 정렬을 확정하지 않는다.

## 2. 칠십인역과 비평 신약

- [eBible Brenton 그리스어본](https://ebible.org/bible/details.php?id=grcbrent)은 외경을 포함하고 공개 영역으로 표시된다. [USFM](https://ebible.org/Scriptures/grcbrent_usfm.zip) 본문 파일 52개에 절 표지 28,597개가 있었다. ESG·DAG·SUS·BEL 등 원래 책 코드를 보존한다. 이 숫자는 정경 권수나 중복 제거한 절 수를 뜻하지 않는다. 단어 표지와 Strong 속성은 확인되지 않았다. LXXStp와 같은 판본·번호 체계라고 전제하지 않는다. 영어 Brenton 번역본과도 구분한다. 그리스어 본문을 독립적으로 보관·가공·배포할 수 있다.
- [Faithlife SBLGNT](https://github.com/Faithlife/SBLGNT/blob/489e9591fcb25c7d13c953247376aec4e3b5f431/README.md) v1.2는 2023-07-10에 요 7:53~8:11을 추가했다. [공식 데이터](https://github.com/Faithlife/SBLGNT/tree/489e9591fcb25c7d13c953247376aec4e3b5f431/data)에서 본문 XML 27개와 제목·권리 안내 XML 1개, 이문 주석 XML 27개를 확인했다. 책별 본문과 주석에 각각 TXT 27개도 있다. 본문에는 절 번호·단어·앞뒤 부호가 있고 주석에는 절과 주가 분리된다. `sblgnt.xml`에는 본문이 없다. 책별 XML만 집계한다.
- SBLGNT는 [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/)에 따라 저작자·출처·라이선스와 변경 사항을 표시해 가공·내장·상업 배포할 수 있다. Michael W. Holmes 편집과 Society of Biblical Literature 및 Logos Bible Software의 고지를 유지한다. TAGNT의 SBL 표시와 독립 판본을 구분한다. 별도 [MorphGNT 분석·표제어](https://github.com/morphgnt/sblgnt)는 CC BY-SA 조건이 있으므로 이번 도입안에서 제외한다.

## 3. 한국어 대조본

[대한성서공회](https://bskorea.or.kr/bbs/board.php?bo_table=copyright_faq&wr_id=5)는 개역한글판의 국내 저작재산권 보호기간 경과와 성명표시·동일성 유지를 안내한다. [1961년 판본 표시](https://bible.bskorea.or.kr/copyright_notice)를 기준으로 삼되 전자화 출처와 배포 대상 지역을 별도로 확인한다.

[CrossWire KorRV 2.0.1](https://www.crosswire.org/sword/modules/ModInfo.jsp?modName=KorRV)은 위키문헌 유래 1952/1961로 설명하며 Public Domain으로 표시한다. [패키지](https://www.crosswire.org/ftpmirror/pub/sword/packages/rawzip/KorRV.zip) 설정은 UTF-8, OSIS 원천, 압축 zText, NRSV 장절 체계다. 파일에 표시된 판본명만으로 개역한글 1961과의 완전 일치를 보증할 수 없다. 기존 개역한글S의 번호 연결도 승계하지 않는다.

오프라인 모듈은 존재하지만 [SWORD 소프트웨어](https://crosswire.org/sword/about/license.jsp)는 GPL이다. 모듈 데이터와 엔진을 구분한다. GPL 엔진을 앱에 추가하지 않고 출처가 명확한 독립 전자본과 대조 가능한 경로를 먼저 확인한다. eBible [kor](https://ebible.org/bible/details.php?id=kor)는 1910년 번역이라 대체본으로 채택하지 않는다.

## 4. 영어 대조본

| eBible USFM | 차이 | 구조 확인 |
| --- | --- | --- |
| [engwebp](https://ebible.org/bible/details.php?id=engwebp) | Updated, 외경 제외 | 66권과 앞부분·용어집, 총 68파일 |
| [engwebu](https://ebible.org/bible/details.php?id=engwebu) | Updated, 외경 포함. 구약 신명 표기에 LORD 또는 GOD 사용 | 83파일 |
| [eng-web](https://ebible.org/bible/details.php?id=eng-web) | Classic, 외경 포함. 구약 신명 표기에 Yahweh 사용 | 83파일 |

세 자료 모두 USFM 66개 파일에서 Strong 속성이 확인됐다. 실제 태그 수는 Updated 두 자료에서 각각 683,872개, Classic에서 677,691개다. 단어 수·일치율이나 기존 KJV_S의 연결을 재현한다는 뜻은 아니다. 우선 영어 본문만 사용하고 번호 속성은 원천·사용 조건과 정렬 품질을 별도 확인한 뒤 연결한다. [공식 고지](https://ebible.org/engwebp/copyright.htm)는 본문을 공개 영역으로 제공하며 수정한 본문에 World English Bible 명칭을 쓰지 않도록 요청한다. 원문과 사용자 번역을 구별한다.

[CrossWire KJV 3.1](https://www.crosswire.org/sword/modules/ModInfo.jsp?modName=KJV)은 1769 계열이며 구약 번호는 Bible Foundation, 신약은 KJV2003·TR 계열이다. [패키지](https://www.crosswire.org/ftpmirror/pub/sword/packages/rawzip/KJV.zip)는 UTF-8·OSIS 기반 zText로 KJV 장절, Strong 및 문법 필터를 제공한다. 사용 목적을 제한하지 않는다는 설명과 배포 필드의 GPL 표시가 함께 있다. [Cambridge의 영국 내 권리 안내](https://assets.cambridge.org/97805211/63347/copyright/9780521163347_copyright_info.pdf)도 고려해야 한다. 적용 범위가 명확해질 때까지 모듈 편입과 재배포를 보류한다.

## 5. 3-4 검증 기준

- 승인한 자료만 버전과 파일 해시를 고정해 격리 보관한다. eBible의 다운로드 주소는 갱신될 수 있어 이 조사 시점과 다른 파일이면 차이를 먼저 확인한다.
- 네트워크 없이 재개봉해 각 판본의 책·장·절·단어 위치와 부호·주석을 다시 대조한다. RP 별도 읽기와 빈 절, Brenton 책 코드, SBLGNT 본문과 주석의 연결을 확인한다. 병합·분할 대응 자체는 4단계에서 설계한다.
- 기존 원문 집계·승인·개인 DB에 자동 반영하지 않는다. 출처 고지와 권리 조건을 충족한 자료만 내장 후보로 남긴다.

## 6. 3-4 오프라인 기술 검증 결과

[확보 명세](../../tool/data_provenance/manifests/offline_biblical_editions.json)에 공식 경로, 버전, 이용 조건과 SHA-256을 기록했다. 개발용 기기의 `tool/data_provenance/.source_cache/editions_v1/`에 RP 파일 146개와 ZIP 3개를 원래 바이트로 보관한다. 합계 149개, 17,522,302바이트다. 원자료와 로컬 검사 스크립트는 Git 제외 영역에 있다. 명세만으로는 다른 기기에서 오프라인으로 열 수 없다.

검증 프로세스의 소켓·외부 프로세스·URL 접근을 차단하고 Python 격리 모드와 표준 라이브러리로 로컬 자료를 다시 읽었다. 이 기기에서 `python -I -S -B tool/data_provenance/.source_cache/verify_3_4.py`로 재검사할 수 있다. 기존 OSHB 39개·TAGNT 2개와 Strong 자산 재현 검사도 네트워크 없이 통과했다. 전자 자료의 구조를 검증한 단계이며 앱 실행이나 실제 기기 전환 시험은 포함하지 않는다.

| 판본 | 원본 확인 및 검증 결과 | 4단계에서 지킬 사항 |
| --- | --- | --- |
| RP | 상위 명세와 대조한 원천 56개와 CSV 85개, README·라이선스·명세 5개. 분석본에서 표면 단위 140,149개 중 번호·분석 묶음 1개가 140,122건, 2개가 27건이다. | 한 단위에 분석이 여럿일 수 있다. PA·ACT24의 15개 주소는 본책에도 있다. 눅 17:36, 행 8:37·15:34·24:7의 빈 행을 그대로 둔다. |
| Brenton | USFM 52개, 장 표지 1,104개, 절 표지 28,597개. 숫자 뒤 문자가 붙은 절 표지 317개를 포함해 책·장·절 중복 0건이다. | 절을 정수로만 저장하지 않는다. 별도 책 코드와 원래 순서를 유지한다. |
| SBLGNT | 공식 고정 커밋의 파일 114개와 ZIP 내용을 대조했다. 본문 27권의 절 표지 7,927개, 단어 요소 137,554개, 앞 부호 6,958개, 뒤 부호 요소 137,554개다. 주석 6,934개의 절 표지 4,468개가 해당 책 본문에 존재한다. | 책별 절 ID와 원래 요소 순서, 부호를 보존한다. 주석의 다른 읽기를 본문에 합산하지 않는다. |
| WEB | USFM 68개, 장 표지 1,189개, 절 표지 31,103개. 중복 주소 0건. 일반 단어 표지 645,750개와 중첩 단어 표지 38,122개에서 Strong 속성 683,872개를 확인했다. 각주 1,232쌍과 상호 참조 340쌍을 확인했다. | 중첩 표지를 누락하지 않는다. 연결 정확성이나 태그 자체의 별도 권리를 확정한 것은 아니다. 번호 연결의 앱 적용은 보류한다. |

원문과 ZIP은 변경하지 않았다. 별도 변환 DB나 앱 자산을 만들지 않았다. USFM의 파일명 순으로 책·장·절 문자열 배열을 만들고 UTF-8 JSON(공백 없음)의 해시를 반복 대조했다. 이는 기술 검사용 순서이며 정경 순서를 정하는 근거가 아니다.

- Brenton 위치 SHA-256 `a90577e5853b6036d50855b85d97af655c97ca3680c85b0eba637c58430f82a6`
- WEB 위치 SHA-256 `c3f40f2c4360e6548ddb7e628b0b90ecce5aca2d360e94616b43ae92358bcf0e`
- SBLGNT v1.2 [고정 ZIP](https://codeload.github.com/Faithlife/SBLGNT/zip/489e9591fcb25c7d13c953247376aec4e3b5f431) SHA-256 `45182a81b099112149b7f8194f2c5ec7bcb1b2fc6990540877ae37fa3f0767c3`

### 개역한글 추가 검증 및 보류 사유

[대한성서공회 판본 연혁](https://www.bskorea.or.kr/bbs/content.php?co_id=subpage2_3_3_1_5&device=pc)에 따르면 1952년 초판 이후 표기법을 더 손질한 판본이 1961년에 나왔다. KorRV 2.0.1의 ZIP 해시는 3-3과 같았다. 메모리에서 구약 40개·신약 28개 압축 블록을 풀어 UTF-8 해독과 색인 범위를 확인했다. 블록 수는 권수가 아니다. OSIS 2.1.1, NRSV 장절 및 합절 연결 이력은 확인했지만 1952/1961 병기 외에 위키문헌의 특정 개정 ID나 1961년판과 대조할 기준 파일을 패키지에서 확인할 수 없었다. 1961년판과의 일치 및 해당 전자본의 표시·이용 범위를 확인하기 전에는 채택하지 않는다. 한국어 전자본 확정 뒤에는 합절·절 번호·본문 보존을 다시 검증한다.

### 3-3 조사 시점 다운로드 ZIP의 SHA-256

| 파일 | SHA-256 |
| --- | --- |
| [grcbrent](https://ebible.org/Scriptures/grcbrent_usfm.zip) | `a3c01a5facdc49ae7d10663919c3f9207062a0d7b0b77338e80885ba26163576` |
| [engwebp](https://ebible.org/Scriptures/engwebp_usfm.zip) | `b9d3c346ca744451a0061599d800125107ac5ffbfda0a45cbb3a068e3c00c003` |
| [engwebu](https://ebible.org/Scriptures/engwebu_usfm.zip) | `fed2d450e61f0deeb22cd003042b3aa9b27ee0864b461f2b493eb7afaf017064` |
| [eng-web](https://ebible.org/Scriptures/eng-web_usfm.zip) | `605690b7eb763809359ebcc0b0e78e839e5ab526a0c93d00475b24a87f13c624` |
| KorRV | `194dd52ceabdefb97a60f6627de22e97990e0a43b1b388caf4013d010884ecd7` |
| KJV | `873815aa4b4123025616d1f41eae75f412111275f4c3884e36f92d4f46dcba1d` |
