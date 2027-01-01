# SCHEMA

> 문서 분류: 현재 전체 DB schema authority
>
> 이 문서는 `data/reshet_work.db`를 기준으로 현재 데이터베이스 전체 스키마를 설명한다. relation v2 모델과 lookup metadata의 설계·참고 기준은 [SCHEMA_v2](SCHEMA_v2.md)에 있으며, 전체 DB의 현행 schema authority는 이 문서다.

## 데이터베이스 개요

Reshet 프로젝트는 SQLite 데이터베이스를 사용한다.

현재 앱 기준 주요 파일은 다음과 같다.

| 경로 | 역할 |
| --- | --- |
| `data/reshet_seed.db` | 앱 최초 설치·work DB 최초 생성·reset에 사용하는 유일한 runtime seed snapshot DB |
| `data/reshet_work.db` | 개발자가 데이터를 입력/수정하며 관리하는 권위 있는 작업 DB |
| `data/bbwdb_20260106.db` | 변형하지 않고 유지하는 보존 원본이며 runtime seed로 사용하지 않음 |

Windows Debug 개발 실행은 repository root의 `data/reshet_work.db`를 사용한다. 이 파일은 개발자의 실제 작업본이며 자동 테스트용 임시 DB가 아니다.
Windows Release/Profile의 DB 위치는 현재 작업 디렉터리와 무관하게 다음과 같이 결정한다.

| 모드 | 명시 조건 | work DB 위치 |
| --- | --- | --- |
| 포터블 | exe와 같은 폴더에 일반 파일 `reshet.portable` 존재 | exe 폴더의 `user_data/reshet_work.db` |
| 일반 배포 | `reshet.portable` 없음 | `%LOCALAPPDATA%/Reshet/data/reshet_work.db` |

`reshet.portable`은 내용이 없는 파일이어도 된다. 배포 준비자가 포터블 배포 폴더에 포함하며, 현재 작업 디렉터리의 표시 파일이나 DB 존재 여부로 모드를 추측하지 않는다. 일반 배포의 `LOCALAPPDATA`가 비었거나 절대 경로가 아니면 실패하고 상대경로로 우회하지 않는다. 포터블 저장소에 쓰지 못해도 일반 배포 위치로 우회하지 않는다.
포터블은 앱을 종료한 뒤 **표시 파일과 `user_data`를 포함한 폴더 전체**를 이동한다. 프로그램 업데이트 시 `user_data`를 보존해야 한다. 다른 모드로 바꾸거나 기존 상대경로 DB를 가져오는 작업은 자동 수행하지 않으며, 기존 파일은 원래 위치에 보존한다. 필요한 DB는 사용자가 백업·복원 기능으로 선택한다. 이 계약은 DB 저장에 관한 것이며 SharedPreferences 등 모든 사용자 설정의 이동을 보장하지 않는다.
Microsoft Store/MSIX는 실제 패키징에 따른 경로 재지정·업데이트·삭제 검증을 별도로 수행해야 하며, 이 경로 구현만으로 Store 지원 완료를 선언하지 않는다.

Android의 work DB는 기존 앱 내부 `files/data/reshet_work.db` 위치를 유지한다.
최초 work가 없으면 선택된 데이터 폴더의 `reshet_seed.db`를 사용하고, seed도 없는 Windows Release/Profile 및 Android에서는 `pubspec.yaml`의 `data/reshet_seed.db` asset을 읽는다. 개발/격리 테스트에서는 로컬 seed만 사용하며 legacy filename fallback은 지원하지 않는다.
새 work는 같은 데이터 폴더 아래의 고유 임시 디렉터리에서 복사·`integrity_check`·runtime schema 준비·재검사를 완료하고 연결을 닫은 뒤 최종 이름으로 배치한다. 준비 실패 시 해당 임시 사본을 제거하며 부분 work를 남기지 않는다. 최초 생성 잠금용 `reshet_work.db.bootstrap.lock` 파일은 유지한다. 기존 work가 있으면 seed를 읽거나 자동 교체하지 않고 기존 runtime ensure 경로로 연다. 따라서 기존 DB의 migration 오류는 seed 덮어쓰기로 숨기지 않는다.
앱 업데이트와 연구 콘텐츠 교체는 별개다. 새 seed를 포함해도 기존 사용자 work를 자동 교체하지 않는다. 개발자용 배포 seed 생성·승격은 [SEED_RELEASE](SEED_RELEASE.md)를 따른다. 배포 후보에서만 편집 이력을 비우고, 작업 DB와 사용자 백업의 이력은 보존한다. 사용자는 메뉴의 `제공 데이터로 전체 교체`에서 현재 데이터를 유지하거나 앱 번들의 `data/reshet_seed.db` 전체로 교체할 수 있다. 내부 데이터 폴더의 오래된 seed는 이 교체의 원본으로 사용하지 않는다. 자료 버전 표시와 자동 병합은 후속 범위다.

`data/reshet_seed.db`는 앱 설치/reset baseline 역할의 snapshot이며, 2026-08-01 기준으로 expression·meaning 물리 slot 없이 `word_expression_set`·`word_meaning_set` canonical baseline과 `RELATION_STATUS.inferred` lookup을 포함한다. 앱 공개 전까지 seed DB는 Git 미추적 로컬 private build asset으로 유지한다. 단, 완성 배포 DB를 뜻하지 않고 Hebrew Strong coverage 같은 콘텐츠 완성도는 별도 DB 완성도 phase에서 다룬다.
`data/reshet_work.db`는 mutable local work DB이므로 Git 미추적 상태로 유지한다.
clean clone에는 DB 파일이 포함되지 않으므로, Android full build와 fresh install smoke는 별도 private DB 준비 후 수행한다.

## 제공 데이터로 전체 교체

- 기존 초기화 메뉴는 `제공 데이터로 전체 교체`로 대체한다. `내 데이터 유지` 또는 대화상자 취소는 DB를 변경하지 않는다.
- 현재 work와 제공 seed를 자동 병합하지 않는다. 새 콘텐츠는 새 seed를 포함한 앱 배포를 통해 전달한다.
- seed 사본의 호환성·runtime 검증이 끝난 뒤 현재 work의 전체 snapshot을 사용자 선택 위치에 저장한다. Windows에서는 앱 데이터 폴더 및 이번 교체 임시 폴더 안으로의 저장을 거부한다. Android는 기존 SAF 저장 창을 사용한다.
- 저장 취소·실패 시 work를 교체하지 않는다. 저장이 성공해야 기존 복원 서비스의 staging·원본 복구 경로로 교체하며, 사용자 백업은 성공과 실패 모두 자동 삭제하지 않는다.
- 교체 후 검색·탐색 상태와 graph cache를 갱신한다. 이전 데이터로 돌아가려면 `데이터 복원`에서 저장한 백업을 선택한다.
- DB schema, 개발 작업 DB 및 배포 seed 자체는 이 기능 구현으로 변경하지 않는다.

## 개인 번역 v1

[저장 구조](../../lib/database/translation_schema.dart)와 [저장·검증](../../lib/database/translation_store.dart)은 첫 초안 또는 직접 저장 트랜잭션에서 작업 DB에만 다음 6개 테이블을 만든다. 기존 DB와 seed에 번역 테이블이 전혀 없는 상태를 허용한다. 일부만 있거나 정의·버전이 다르면 자동 보충하지 않고 열기와 복원을 중단한다. 기존 DB 전체의 user_version은 변경하지 않는다.

| 테이블 | 보존 내용 |
|---|---|
| TRANSLATION_META | 단일 행, 형식 버전 1, 자료 세트 UUID, 전체 저장 세대 |
| TRANSLATION_UNIT | 단위 UUID, 책, 최신 개정 순번, 최근 확정 순번, 저장 세대, 생성·수정 시각 |
| TRANSLATION_REVISION | 단위와 순번 복합키, 개정 UUID, 상태, 번역문, 이유, 질문, 저장 시각, 복구 원본 순번, 범위·근거 수 |
| TRANSLATION_RANGE | 개정별 순서, 판본·책·장절, 원자료 버전·분석·반복 위치·구간·읽기·원참조·인용 여부를 포함한 v1 자료 |
| TRANSLATION_EVIDENCE | 개정별 순서, 선택적 어휘 UUID, 출처·버전·위치·읽기·형태·판단 이유를 포함한 v1 자료 |
| TRANSLATION_DRAFT | 단위당 최신 초안, 기반 개정과 저장 세대, 본문·범위·근거·이유·질문, 커서·선택 기준점과 저장 시각 |

[형식과 직렬화 순서](../../lib/data/models/translation.dart)는 v1 계약이다. 구간은 0부터 시작하며 끝은 제외한다. 구간 양쪽이 모두 null이면 단어 위치를 지정하지 않는다. 어휘 삭제로 근거가 연쇄 삭제되지 않도록 어휘 UUID는 당시 참조로 보존한다. 이전 개정은 같은 단위의 직전 순번으로 식별한다. 복구는 원본 순번을 기록한 새 초안 개정을 만든다. 자동 저장은 확정본을 변경하지 않는다.

## 개인 장절 대응 v1

[대응 구조](../../lib/database/alignment_schema.dart)와 [저장·검사](../../lib/database/alignment_store.dart)는 첫 저장 트랜잭션에서만 작업 DB에 아래 여섯 테이블을 만든다. 열람만 하면 만들지 않으며 기존 `user_version`을 유지한다. 기본 대응과 원문 자료는 별도로 유지한다.

| 테이블 | 보존 내용 |
| --- | --- |
| ALIGNMENT_META | 형식 버전 1, 자료 세트 UUID, 전체 저장 세대 |
| ALIGNMENT_RECORD | 대응 UUID, 최신 개정 번호, 현재 확정본 번호 또는 null |
| ALIGNMENT_REVISION | 개정 순번, 행위와 유형, 양쪽 판본, 대응 없음의 대상 버전, 판단 근거·메모·변경 사유, 시각, 복구 원본, 내용 검사용 SHA-256 |
| ALIGNMENT_RANGE | 좌우 구분과 순번, 책·장·절·반복 순번, 자료 버전·분석, 원참조와 본문 식별값, 단위 수와 시작·끝 위치 |
| ALIGNMENT_LINK | 순번별 기준 구간과 비교 구간의 명시적 연결 |
| ALIGNMENT_OVERRIDE | 기존 유지 또는 사용자 우선 결정 당시 확인한 충돌 대상과 순서 |

- 범위는 0부터 시작하고 끝은 제외한다. 구간 순번을 양방향으로 조회한다. ‘대응 없음’에는 상대 구간과 연결을 넣지 않는다. 자료가 없거나 버전·본문·기본 규칙이 달라지면 재검토 대상으로 표시한다.
- 확정과 사용자 우선만 확정본을 교체한다. 임시 저장·보류·기존 유지·복구는 이전 확정본을 유지한다. 사용 중단과 삭제는 확정본 지정을 해제한다. 복구는 선택한 개정을 새 초안으로 복사한다.
- 구조 일부 누락, 정의·버전 불일치, 개정·연결·충돌 기록의 손상은 열기와 복원에서 거부한다. 개인 대응은 전체 백업에 포함하며 제공 데이터와 seed에 포함할 수 없다.

## 데이터 백업·복원 경계

- 개발용 `DatabaseService.resetToSeed`는 개인 번역과 장절 대응이 없는 작업 DB에서만 허용한다. 데이터 폴더의 `reshet_seed.db`를 후보로 사용하고 복원 서비스의 임시 스냅샷, 후보 사본 검증, 이전 파일 보관, 교체 후 재검사와 실패 시 원복 절차를 공유한다. `backup: false`는 성공 뒤에 남길 별도 백업만 생략한다. 기본 설정에서는 `backups` 아래에 보존본을 따로 저장하고 SHA-256을 검증한 뒤 교체한다.
- 번역 또는 장절 대응 구조가 있으면 일반 복원에도 현재 DB의 사용자 백업이 필수다. Windows에서 저장한 보존본과 원래 스냅샷의 SHA-256이 다르면 교체하지 않는다. 구형 백업에는 이후 번역이 없으므로 보존본을 유지한다. 직접 초기화는 차단하고 보존본을 저장하는 제공 데이터 전체 교체로 안내한다.
- 후보와 백업은 외래키, 단위별 개정 순서·확정 참조, 범위·근거의 수·순서·내용, 초안 세대와 커서 범위를 확인한다. 교체 중 앱 내 번역과 장절 대응 저장을 막는다. 작업 파일이 없고 복원 중 이동된 이전 DB가 하나이면 시작 시 검사 후 원위치로 되돌린다. 후보가 여럿이면 자동 초기화를 중지한다.

- 데이터 백업은 정상 runtime ensure가 완료된 현재 열린 `reshet_work.db` 전체를 `VACUUM INTO`로 생성한 단일 SQLite snapshot이다.
- snapshot에는 table, index, view, trigger가 그대로 포함되며 `RMAC_TABLE`, `RMAC_TABLE_KR`도 제외하지 않는다.
- SharedPreferences의 화면·session 상태는 SQLite snapshot에 포함되지 않는다.
- 백업 파일은 암호화되지 않으므로 신뢰할 수 있는 위치에 보관해야 한다.
- 현재 Reshet 복원 호환성 계약을 충족하는 전체 SQLite DB를 `reshet_work.db` 교체 대상으로 지원한다. 실제 백업 메뉴에서 생성됐는지 여부는 별도 marker가 없어 판별하지 않는다.
- 복원 원본은 read-only connection에서 integrity, 필수 table·column·PK·unique index, 대표 read를 검증하며 원본에는 runtime ensure나 migration을 실행하지 않는다.
- 현재 전체 백업 보존 계약에는 `RMAC_TABLE`, `RMAC_TABLE_KR`이 포함되며 복원 후보에도 두 table의 존재를 요구한다.
- 검증된 외부 원본은 work DB와 같은 filesystem의 앱 소유 staging 파일로 stream copy하고, runtime ensure는 staging copy에만 적용한다.
- `WORD_TABLE.관련1~7`이 모두 있는 구형 backup과 legacy 컬럼 없이 유효한 `WORD_LEGACY_RELATED_VALUE`가 있는 현행 backup을 허용한다. 일부 legacy 컬럼만 있거나 양쪽 상태가 모두 없거나 archive가 손상·충돌한 backup은 교체 전에 거부한다.
- 구형 full-legacy backup은 staging의 runtime ensure에서 미대응 raw 값을 archive한 뒤 `관련1~7`을 제거하며, 외부 원본 파일은 변경하지 않는다.
- expression은 `WORD_TABLE.표기1~6`·`음역1~6`·`발음1~6`이 모두 있는 구형 backup과, 해당 컬럼 없이 유효한 `word_expression_set`·`WORD_LEGACY_EXPRESSION_VALUE`가 있는 현행 backup을 허용한다. 일부 legacy 컬럼만 있거나 canonical 대응·archive가 충돌하면 교체 전에 거부한다.
- 구형 full-legacy expression backup은 staging에서 canonical 대응을 검증하고, 발음의 ASCII 끝 공백만 exact raw archive한 뒤 한 transaction에서 18컬럼을 제거한다. archive는 runtime read source나 fallback으로 사용하지 않는다.
- meaning은 `WORD_TABLE.의미1~7`이 모두 있는 구형 backup과 컬럼 없이 유효한 `word_meaning_set`이 있는 현행 backup을 허용한다. full legacy에서 canonical table이 없거나 비어 있으면 staging에서 raw slot을 exact `seq`로 materialize하고, canonical row가 있으면 모든 non-empty legacy 셀의 정확한 보존을 요구한 뒤 물리 컬럼을 제거한다.
- meaning legacy 컬럼이 일부만 있거나 legacy/canonical이 충돌하거나 legacy 컬럼과 canonical table이 모두 없으면 교체 전에 거부한다.
- live DB 교체 전 현재 열린 work DB에서 `VACUUM INTO` rollback snapshot을 생성·검증한다. 교체 또는 새 DB 검증 실패 시 previous work를 우선 복구하고, 불가능하면 rollback snapshot을 사용한다.
- 새 work DB open, runtime ensure, integrity/schema, 대표 read가 성공한 뒤 DB 복원 성공으로 확정한다. 이후 화면 상태 갱신이나 임시 파일 cleanup 실패는 검증된 DB를 rollback하는 조건이 아니다.
- SharedPreferences, 검색·탐색 session, graph session은 복원하지 않으며 복원 후 관련 화면 상태와 cache를 다시 초기화한다.
- 현재 백업·복원 입력/저장 경계의 검증 플랫폼은 Windows와 Android다.
- adapter 경계는 Windows에서 `file_selector`, Android에서 `flutter_file_dialog`을 사용한다. Android 복원 입력은 SAF 원본을 앱 cache path로 복사한 뒤 사용하고 best-effort 정리한다.
- Linux 백업·복원 지원은 이번 범위에 포함하지 않으며, 후속 Production phase에서 `file_selector` 경로와 Linux runtime을 별도로 검증한 뒤 완료를 판단한다.
- 배포 대상 플랫폼에서는 MPL 등 소스 제공 의무가 발생할 수 있는 dependency를 사용하지 않는다.

검증 기준:

- 주 기준 DB는 `data/reshet_work.db`
- `data/reshet_seed.db`는 앱 설치/reset baseline 재현성 확인용 snapshot DB
- 아래 컬럼 메타데이터는 `PRAGMA table_info(...)` 기준으로 정리한다.

실제 테이블:

핵심 테이블:

- `WORD_TABLE`
- `WORD_RELATION`
- `CHANGE_HISTORY`

보조/참조 테이블:

- `RELATION_CATEGORY`
- `RELATION_TYPE`
- `RELATION_STATUS`
- `WORD_LEGACY_RELATED_VALUE`
- `WORD_LEGACY_EXPRESSION_VALUE`
- `RMAC_TABLE`
- `RMAC_TABLE_KR`

---

# WORD_TABLE

언어 식별 컬럼은 앱이 작업 DB를 준비할 때 추가한다.

- `language_tag`는 앱의 IANA 목록에서 선택한 표준 태그다.
- `user_language_id`는 사용자 언어에만 설정하며 `USER_LANGUAGE.id`를 참조한다. `USER_LANGUAGE`는 `name`, `source`, 선택적으로 기록한 `unverified_tag`를 저장하며 이름·출처·태그 조합이 유일하다.
- `언어`는 기존 표시값과 미확정 언어명을 보존한다. 표준 태그와 사용자 언어 참조는 한 단어에 동시에 지정할 수 없다. 단어 편집 이력에는 사용 당시 식별자가 함께 기록된다.


단어 기본 정보 테이블.

Primary Key:

```text
id TEXT
```

예:

```text
H0001_0000
```

## 실제 컬럼 구조

| 컬럼 | 타입 | PK | NOT NULL | 기본값 | 설명 |
| --- | --- | --- | --- | --- | --- |
| `id` | `TEXT` | Y | N | - | 단어 ID |
| `언어` | `TEXT` | N | N | - | 언어 |
| `스트롱넘버` | `TEXT` | N | N | - | Strong Number |
| `비고` | `TEXT` | N | N | - | 기타 정보 |
| `graph_expand_mode` | `TEXT` | N | Y | `'default'` | 그래프 확장 표시 정책 |

메모:

- 실제 DB에 `graph_expand_mode` 컬럼이 존재한다.
- 현재 `reshet_work.db` 레코드에서 `default`, `full`, `outgoing_limited` 값이 확인된다.
- `표기1~6`·`음역1~6`·`발음1~6`은 2026-08-01 migration에서 work·seed DB 양쪽의 `WORD_TABLE`에서 물리 제거됐다. expression runtime authority는 `word_expression_set`이다.
- `의미1~7`은 2026-07-29 migration에서 work·seed DB 양쪽의 `WORD_TABLE`에서 물리 제거됐다. meaning runtime authority는 `word_meaning_set`이다.
- `관련1~7`은 2026-07-29 migration에서 work·seed DB 양쪽의 `WORD_TABLE`에서 물리 제거됐다. 관계 runtime authority는 계속 `WORD_RELATION`이다.

---

# WORD_LEGACY_RELATED_VALUE

`WORD_RELATION`으로 정규화되지 않은 legacy `WORD_TABLE.관련1~7` raw 값의 비권위적 격리 테이블.

이 테이블은 repository, 검색, 그래프, 상세, 관계 편집, history/undo에서 소비하지 않으며 relation metadata나 semantic direction을 표현하지 않는다.

## 실제 DDL

```sql
CREATE TABLE WORD_LEGACY_RELATED_VALUE (
  source_word_id TEXT NOT NULL,
  source_column TEXT NOT NULL CHECK (
    source_column IN (
      '관련1',
      '관련2',
      '관련3',
      '관련4',
      '관련5',
      '관련6',
      '관련7'
    )
  ),
  target_raw_value TEXT NOT NULL,
  preservation_state TEXT NOT NULL CHECK (
    preservation_state = 'unresolved_legacy'
  ),
  source_table TEXT NOT NULL CHECK (
    source_table = 'WORD_TABLE'
  ),
  PRIMARY KEY (source_word_id, source_column)
)
```

운영 계약:

- 각 non-null legacy 셀은 정확한 승인 폐기 5건, 기존 `WORD_RELATION`의 양방향 endpoint pair 대응값, 미대응 raw 값 순으로 분류한다.
- 승인 폐기 5건과 기존 relation 대응값은 archive하지 않는다. 미대응 값만 source ID, 원본 slot, target raw value를 그대로 보존한다.
- relation 대응 여부는 metadata를 보지 않고 `(word_id_1 = source AND word_id_2 = target) OR (word_id_2 = source AND word_id_1 = target)`로 판정한다.
- 빈 문자열도 non-null이면 같은 규칙으로 분류하며, 새 `WORD_RELATION`이나 관계 metadata를 만들지 않는다.
- 현재 work·seed DB에는 `G1606_0000/관련3/H5301_0000`, `H5397_0000/관련1/H5315_0000`, `H4320_0000/관련1/H0410_0000`, `H4976_0000/관련1/H5414_0000`의 4행만 저장돼 있다.
- FK, trigger, view, timestamp, PK 이외 index는 없다.
- 유효한 archive schema는 legacy 컬럼 제거 완료 상태의 증거다. full legacy는 하나의 transaction에서 archive·검증·직접 `DROP COLUMN`하며 partial/neither/충돌 상태는 fail-closed한다.

---

# WORD_LEGACY_EXPRESSION_VALUE

legacy expression raw와 canonical의 차이가 발음 값 뒤 ASCII 공백뿐인 경우 원문을 변형 없이 보존하는 비권위적 archive다.

이 테이블은 repository, 검색, 그래프, 상세, 표현 편집, history/undo에서 소비하지 않으며 runtime read source나 fallback이 아니다.

## 실제 DDL

```sql
CREATE TABLE WORD_LEGACY_EXPRESSION_VALUE (
  source_word_id TEXT NOT NULL,
  expression_type TEXT NOT NULL CHECK (
    expression_type IN ('spelling', 'transliteration', 'pronunciation')
  ),
  source_slot INTEGER NOT NULL CHECK (source_slot BETWEEN 1 AND 6),
  raw_value TEXT NOT NULL,
  preservation_reason TEXT NOT NULL CHECK (
    preservation_reason = 'trailing_space_only'
  ),
  source_table TEXT NOT NULL CHECK (source_table = 'WORD_TABLE'),
  PRIMARY KEY (source_word_id, expression_type, source_slot)
)
```

운영 계약:

- full legacy schema는 단어 ID와 compact canonical `seq`를 기준으로 모든 expression의 종류·순서·값 대응을 먼저 검증한다.
- exact canonical 대응값은 archive하지 않는다. canonical 발음 뒤에 ASCII 공백만 하나 이상 추가된 raw 값만 `raw_value`에 그대로 보존한다.
- legacy-only, canonical-only, 표기·음역 raw 불일치, 발음의 비공백 불일치, 일부 legacy 컬럼, 호환되지 않는 archive는 쓰기 전에 fail-closed한다.
- 현재 work·seed DB에는 `E0000_0032/pronunciation/slot 1`과 `E0000_0118/pronunciation/slot 1`의 2행만 저장돼 있다.
- current schema의 재실행은 archive·canonical·schema를 변경하지 않는 no-op이다.
- FK, trigger, view, timestamp, PK 이외 index는 없다.

---

# word_expression_set

표현 세트 정규화 테이블.

현재 상태:

- `reshet_work.db`에 migration으로 생성한다.
- 현재 로컬 private `reshet_seed.db`는 `reshet_work.db` 기준 snapshot이므로 이 테이블을 포함한다.
- 이전 Android 설치 DB나 legacy fallback처럼 이 테이블이 없거나 비어 있는 DB를 work DB로 열 때는
  `DatabaseService.openDatabaseFile()`이 `word_expression_set` 테이블과 인덱스를
  보장하고, 테이블이 비어 있을 때만 legacy expression slot에서 최소 backfill한다.
- runtime ensure는 기존 테이블에 nullable `pronunciation_notation`, `pronunciation_notation_name` 열이 없으면 안전한 `ALTER TABLE ... ADD COLUMN`으로 추가한다. 기존 pronunciation 본문은 변경하지 않고, 본문이 있는 미분류 행만 `unknown`으로 멱등 보강한다.
- 현재 앱 expression read/write와 신규 word history의 authority는 `word_expression_set`이다. production `NORMALIZED_WITH_FALLBACK` context와 live `WORD_TABLE` expression slot은 없다.
- legacy-shaped raw map이 필요한 내부 호환 경계는 canonical row를 메모리에서 materialize하며 `WORD_LEGACY_EXPRESSION_VALUE`를 조회하지 않는다.
- expression create/update는 repository transaction 안에서 canonical normalized row만 저장한다.
- `word_expression_set.id`는 surrogate key이다.
- 의미 비교와 정합성 검증은 `(word_id, seq)`를 natural identity로 본다.

운영 원칙:

- expression write authority는 repository 내부 canonical expression set과 `word_expression_set` write path를 우선한다.
- create/update는 repository transaction 안에서 canonical expression set을 normalized row로만 저장한다. 신규 word history도 normalized expression rows를 저장하며 18개 legacy key를 포함하지 않는다.
- normalized payload가 없는 구형 history의 18개 key decoder는 canonical expression 복원 입력으로 유지한다. 해당 key는 undo의 `WORD_TABLE` insert/update column list에서 제외한다.
- legacy `WORD_TABLE` expression slot은 현행 schema에 없으며, full-legacy startup·restore 입력과 normalized payload가 없는 구형 history decoder에서만 호환 입력으로 해석한다.
- 검증은 신규 history key 부재, 구형 history canonical 복원, canonical-only schema의 active read/write/undo, full/none/partial restore 계약을 함께 확인한다.

## 실제 컬럼 구조

| 컬럼 | 타입 | PK | NOT NULL | 기본값 | 설명 |
| --- | --- | --- | --- | --- | --- |
| `id` | `INTEGER` | Y | N | - | surrogate key |
| `word_id` | `TEXT` | N | Y | - | `WORD_TABLE.id` 참조 |
| `seq` | `INTEGER` | N | Y | - | canonical compacting 순서 |
| `is_representative` | `INTEGER` | N | Y | - | 대표 세트 여부 (`0/1`) |
| `spelling` | `TEXT` | N | Y | - | 표기 |
| `transliteration` | `TEXT` | N | N | - | 음역 |
| `pronunciation` | `TEXT` | N | N | - | 발음 |
| `pronunciation_notation` | `TEXT` | N | N | - | 발음 표기 방식 코드 |
| `pronunciation_notation_name` | `TEXT` | N | N | - | `other` 표기 체계명(선택) |

제약:

- `FOREIGN KEY(word_id) REFERENCES WORD_TABLE(id) ON DELETE CASCADE`
- `CHECK(seq >= 1)`
- `CHECK(is_representative IN (0, 1))`
- `CHECK(LENGTH(TRIM(spelling)) > 0)`
- `CHECK(transliteration IS NULL OR LENGTH(TRIM(transliteration)) > 0)`
- `CHECK(pronunciation IS NULL OR LENGTH(TRIM(pronunciation)) > 0)`
- `CHECK(pronunciation_notation IS NULL OR pronunciation_notation IN ('strong_dictionary', 'ipa_phonemic', 'ipa_phonetic', 'other', 'unknown'))`
- `CHECK(pronunciation_notation_name IS NULL OR LENGTH(TRIM(pronunciation_notation_name)) > 0)`

기존 테이블 전체 재작성이나 trigger는 사용하지 않는다. pronunciation과 두 metadata 열의 교차 필드 규칙은 repository·normalized write·history restore 공통 write 경계에서 검증한다.

인덱스:

- `ux_word_expression_set_word_seq`
  - `UNIQUE(word_id, seq)`
- `ux_word_expression_set_one_representative`
  - `UNIQUE(word_id) WHERE is_representative = 1`

정합성 원칙:

- 대표 세트는 항상 `seq = 1`
- `pronunciation`이 `NULL`이면 두 notation 열도 `NULL`이다. 본문이 있으면 `pronunciation_notation`은 허용 코드 중 하나이며, `other`가 아닐 때 체계명은 `NULL`이다.
- `other`의 체계명은 선택 사항이지만 값이 있으면 trim 후 비어 있지 않아야 한다.
- `ipa_phonemic`과 `ipa_phonetic`은 DB에 바깥 delimiter를 제외한 본문만 저장한다. 화면·검색 결과·복사는 공통 formatter가 각각 `/본문/`, `[본문]`으로 표시한다.
- full-legacy migration 입력에는 별도 notation slot이 없으므로 발음 본문이 있으면 `unknown`, 없으면 notation도 `NULL`로 materialize한다.
- `spelling`이 있는 slot만 row로 승격한다.
- `spelling` 없이 `transliteration` 또는 `pronunciation`만 있는 slot은 row로 저장하지 않고 migration exception으로 분리한다.
- semantic compare에서는 `id`를 제외하고
  `word_id, seq, is_representative, spelling, transliteration, pronunciation, pronunciation_notation, pronunciation_notation_name`
  집합만 비교한다.

---

# word_meaning_set

의미 slot 정규화 테이블.

현재 상태:

- 2026-07-29 기준 `data/reshet_seed.db`와 `data/reshet_work.db`는 모두 `word_meaning_set` 테이블과 `ux_word_meaning_set_word_seq` 인덱스를 포함하며 `WORD_TABLE.의미1~7`은 없다.
- 앱은 work DB가 있으면 work DB를 열고, 없을 때만 seed를 복사한다.
- `DatabaseService.openDatabaseFile()`과 `resetToSeed()`의 runtime ensure 경로는 full legacy DB를 열 수 있는 compatibility 안전망으로 유지한다.
- full legacy 7개 컬럼과 canonical table 부재 또는 empty 상태는 raw 의미 문자열을 수정하지 않고 기존 slot 번호를 `seq`로 one-time materialize한 뒤 컬럼을 제거한다.
- canonical row가 이미 있으면 모든 non-empty legacy 셀이 같은 `(word_id, seq, meaning)` row로 보존되는지 검증한 뒤 컬럼을 제거한다. canonical 전용 row와 `seq>7` row는 그대로 보존한다.
- legacy 컬럼이 일부만 있거나 canonical 값이 충돌하면 transaction 전체를 fail-closed한다. meaning 컬럼이 모두 없는 현행 schema는 no-op한다.
- 현재 meaning read/write authority는 `word_meaning_set`이다.
- 현재 앱 meaning create/update path는 `word_meaning_set`만 갱신하며 live fallback이나 dual-write는 없다.
- 구형 history의 legacy meaning key는 `word_meaning_set` 복원 입력으로만 사용하며 `WORD_TABLE` undo insert/update payload에서는 제외한다.
- meaning 표시 목록은 `seq ASC, id ASC` 순서로 materialize하며, trim 후 빈 값은 제외한다.
- 대표 meaning은 materialized 표시 목록의 첫 번째 값이다.
- `word_meaning_set.id`는 surrogate key이다.
- 의미 비교와 정합성 검증은 `(word_id, seq)`를 natural identity로 본다.

## 실제 컬럼 구조

| 컬럼 | 타입 | PK | NOT NULL | 기본값 | 설명 |
| --- | --- | --- | --- | --- | --- |
| `id` | `INTEGER` | Y | N | - | surrogate key |
| `word_id` | `TEXT` | N | Y | - | `WORD_TABLE.id` 참조 |
| `seq` | `INTEGER` | N | Y | - | legacy `의미N` slot 번호 |
| `meaning` | `TEXT` | N | Y | - | 의미 raw 문자열 |

제약:

- `FOREIGN KEY(word_id) REFERENCES WORD_TABLE(id) ON DELETE CASCADE`
- `CHECK(seq >= 1)`
- `CHECK(meaning <> '')`

인덱스:

- `ux_word_meaning_set_word_seq`
  - `UNIQUE(word_id, seq)`

정합성 원칙:

- initial backfill은 `ROW_NUMBER()` 재번호 부여, hole 재압축, 순서 변경, trim, 중복 제거, 문자열 수정을 하지 않는다.
- `NULL`과 빈 문자열은 normalized row로 저장하지 않는다.
- 공백 전용 문자열은 trim 기준으로 제거하지 않는다.
- semantic compare에서는 `id`를 제외하고 `word_id, seq, meaning` 집합만 비교한다.

---

# WORD_RELATION

단어 간 관계 테이블.

각 레코드는 두 단어 사이의 관계 1건을 의미한다.

## 실제 컬럼 구조

| 컬럼 | 타입 | PK | NOT NULL | 기본값 | 설명 |
| --- | --- | --- | --- | --- | --- |
| `id` | `INTEGER` | Y | N | - | 관계 ID |
| `word_id_1` | `TEXT` | N | Y | - | 정렬 저장 기준 첫 번째 단어 |
| `word_id_2` | `TEXT` | N | Y | - | 정렬 저장 기준 두 번째 단어 |
| `category_code` | `TEXT` | N | N | - | 관계 상위 분류 |
| `relation_type` | `TEXT` | N | N | - | 관계 타입 코드 |
| `status_code` | `TEXT` | N | N | `'asserted'` | 관계 상태 코드 |
| `note` | `TEXT` | N | N | - | 메모 |
| `source` | `TEXT` | N | N | - | 출처 |
| `created_at` | `TEXT` | N | N | `CURRENT_TIMESTAMP` | 생성 시간 |
| `updated_at` | `TEXT` | N | N | `CURRENT_TIMESTAMP` | 수정 시간 |
| `direction_code` | `TEXT` | N | Y | `'unknown'` | 방향 해석 코드 |
| `description` | `TEXT` | N | N | - | 개별 관계 설명 |
| `relation_group_id` | `TEXT` | N | N | - | 관련 관계 묶음 식별자 |

메모:

- 실제 스키마에는 `CHECK(word_id_1 < word_id_2)` 제약이 있어 두 단어 ID는 정렬 저장을 전제로 한다.
- `relation_type`은 방향성을 포함하지 않으며, 방향 해석은 `direction_code`가 담당한다.
- `strong_reference`는 앱이 관계 유형 목록에 등록한다. 생성·수정 시 상태는 `unknown`으로 제한하고 방향은 별도로 기록한다. DB 열기나 복원만으로 참조 관계를 생성하지 않는다.
- `status_code`의 스키마 기본값은 `asserted`다.
- relation create/update는 스키마 기본값에 암묵적으로 의존하지 않고, trim 후 비어 있지 않으며 `RELATION_STATUS.code`에 존재하는 상태를 같은 transaction에서 검증해 `status_code`에 명시적으로 저장한다.
- 기존 relation의 다른 필드를 편집해도 기존 `status_code`를 `asserted`로 자동 승격하지 않는다.
- runtime schema 보정은 `idx_word_relation_signature_lookup`과 `idx_word_relation_pair_type_direction_unique`의 `sqlite_master.sql`을 기대 정의와 비교한다. 인덱스가 없거나 정의가 다를 때만 생성·교체하며, 공백·대소문자 차이만 있는 동일 정의에는 DDL을 실행하지 않는다.
- signature 충돌 조회는 계속 수행하며, `idx_word_relation_pair_type_direction_unique`는 충돌이 없을 때만 보장한다.

## direction_code

| 값 | 의미 |
| --- | --- |
| `w1_to_w2` | `word_id_1`에서 `word_id_2`로 향하는 관계 |
| `w2_to_w1` | `word_id_2`에서 `word_id_1`로 향하는 관계 |
| `undirected` | 무방향 관계 |
| `unknown` | 방향 미확정 관계 |

원칙:

- `relation_type`은 방향성을 포함하지 않는다.
- 방향 해석은 `direction_code`가 담당한다.

---

# RELATION_CATEGORY

관계 카테고리 lookup 테이블.

## 실제 컬럼 구조

| 컬럼 | 타입 | PK | NOT NULL | 기본값 | 설명 |
| --- | --- | --- | --- | --- | --- |
| `code` | `TEXT` | Y | N | - | 내부 식별용 코드 |
| `label` | `TEXT` | N | Y | - | UI 표시용 카테고리명 |
| `description` | `TEXT` | N | N | - | 카테고리 설명 |
| `sort_order` | `INTEGER` | N | N | `0` | 정렬 순서 |

현재 카테고리:

| code | label | sort_order |
| --- | --- | --- |
| `semantic` | 개념 관계 | `1` |
| `lexical` | 어휘 관계 | `2` |
| `morphological` | 형태 관계 | `3` |
| `etymological` | 어원 관계 | `4` |
| `phonological` | 음운 관계 | `5` |
| `transliteration` | 음역 관계 | `6` |
| `translation` | 번역 관계 | `7` |
| `unspecified` | 미분류 관계 | `999` |

---

# RELATION_TYPE

관계 타입 lookup 테이블.

## 실제 컬럼 구조

| 컬럼 | 타입 | PK | NOT NULL | 기본값 | 설명 |
| --- | --- | --- | --- | --- | --- |
| `code` | `TEXT` | Y | N | - | 내부 식별용 코드 |
| `category_code` | `TEXT` | N | Y | - | 소속 카테고리 코드 |
| `label` | `TEXT` | N | Y | - | UI 표시용 타입명 |
| `description` | `TEXT` | N | N | - | 타입 설명 |
| `sort_order` | `INTEGER` | N | N | `0` | 정렬 순서 |

현재 `reshet_work.db`의 `RELATION_TYPE` 행 수는 25건이다. 아래 표는 대표 타입만 적는다.

| category_code | code | label |
| --- | --- | --- |
| `semantic` | `similar` | 의미 유사 |
| `semantic` | `contrast` | 의미 대조 |
| `semantic` | `broader` | 상위 개념 |
| `semantic` | `narrower` | 하위 개념 |
| `lexical` | `synonym` | 동의어 |
| `lexical` | `antonym` | 반의어 |
| `lexical` | `hypernym` | 상위어 |
| `lexical` | `hyponym` | 하위어 |
| `morphological` | `derived` | 파생어 |
| `morphological` | `inflected` | 굴절형 |
| `morphological` | `variant` | 형태 변이 |
| `morphological` | `compound` | 합성 |
| `unspecified` | `related` | 일반 관련 |
| `unspecified` | `strong_reference` | Strong 원자료 참조 |

현행 relation 분류 해석과 용어 설명은 [RELATION_MODEL_v1.md](./RELATION_MODEL_v1.md)를 참고한다.  
[SCHEMA_v2.md](./SCHEMA_v2.md)는 차기 구조 설계 문서다.

---

# RELATION_STATUS

관계 상태 lookup 테이블.

## 실제 컬럼 구조

| 컬럼 | 타입 | PK | NOT NULL | 기본값 | 설명 |
| --- | --- | --- | --- | --- | --- |
| `code` | `TEXT` | Y | N | - | 내부 식별용 상태 코드 |
| `label` | `TEXT` | N | Y | - | UI 표시용 상태명 |
| `description` | `TEXT` | N | N | - | 상태 설명 |
| `sort_order` | `INTEGER` | N | N | `0` | 정렬 순서 |

현재 상태 코드:

| code | label | sort_order |
| --- | --- | --- |
| `asserted` | 확정 | `1` |
| `hypothesized` | 가설 | `2` |
| `disputed` | 이견 | `3` |
| `uncertain` | 불확실 | `4` |
| `rejected` | 부정됨 | `5` |
| `unknown` | 미정 | `6` |
| `inferred` | 기존 데이터 기반 | `7` |

메모:

- `WORD_RELATION.status_code`의 스키마 기본값은 `asserted`다.
- relation UI는 repository가 `RELATION_STATUS`에서 materialize한 `label`과 `description`을 표시하며, lookup 불일치 시에도 원시 `status_code`를 식별 가능한 fallback으로 보존한다.
- 기존 relation 편집에서는 현재 lookup 상태 7개를 선택할 수 있고 기존 상태를 그대로 유지한다. 새 relation은 `asserted`를 기본 선택으로 사용하며 기존 데이터 보존 상태인 `inferred`는 생성 선택지에서 제외한다.
- `inferred`는 seed baseline에 물리적으로 포함되며, runtime lookup 보정 경로도 기존/과거 DB 안전망으로 유지된다.
- `inferred`는 기존 데이터와 기존 처리 경로에서 보존된 관계 상태를 뜻하며, 관계 유형·방향·근거가 현재 기준에서 독립적으로 확정·검증되었음을 뜻하지 않는다.
- 이 보정은 relation 데이터 재작성이나 `WORD_RELATION.status_code` FK 추가를 포함하지 않는다.

---

# CHANGE_HISTORY

변경 이력 기록 테이블.

## 실제 컬럼 구조

| 컬럼 | 타입 | PK | NOT NULL | 기본값 | 설명 |
| --- | --- | --- | --- | --- | --- |
| `id` | `INTEGER` | Y | N | - | 변경 이력 ID |
| `group_id` | `TEXT` | N | Y | - | 변경 묶음 식별자 |
| `action_type` | `TEXT` | N | Y | - | 동작 유형 |
| `entity_type` | `TEXT` | N | Y | - | 대상 엔터티 유형 |
| `entity_id` | `TEXT` | N | Y | - | 대상 엔터티 ID |
| `before_json` | `TEXT` | N | N | - | 변경 전 스냅샷 JSON |
| `after_json` | `TEXT` | N | N | - | 변경 후 스냅샷 JSON |
| `created_at` | `TEXT` | N | Y | - | 생성 시간 |
| `undone_at` | `TEXT` | N | N | - | 되돌림 처리 시간 |

---

# RMAC_TABLE / RMAC_TABLE_KR

형태 분석 참조용 보조 테이블. 두 테이블은 동일한 컬럼 구조를 가진다.

## 실제 컬럼 구조

| 컬럼 | 타입 | PK | NOT NULL | 기본값 | 설명 |
| --- | --- | --- | --- | --- | --- |
| `RMAC` | `TEXT` | Y | N | - | RMAC 코드 |
| `Part_of_Speech` | `TEXT` | N | N | - | 품사 |
| `Tense` | `TEXT` | N | N | - | 시제 |
| `Voice` | `TEXT` | N | N | - | 태 |
| `Mood` | `TEXT` | N | N | - | 법 |
| `Person` | `TEXT` | N | N | - | 인칭 |
| `Case` | `TEXT` | N | N | - | 격 |
| `Number` | `TEXT` | N | N | - | 수 |
| `Gender` | `TEXT` | N | N | - | 성 |
| `Degree` | `TEXT` | N | N | - | 등급 |
| `Form` | `TEXT` | N | N | - | 형식 |

적용 대상:

- `RMAC_TABLE`
- `RMAC_TABLE_KR`

---

# lookup 정합화

앱은 DB를 열 때 다음 흐름으로 relation metadata를 맞춘다.

1. seed DB를 work DB로 복사한다.
2. `database_service.dart`가 `RELATION_CATEGORY.code`, `RELATION_TYPE.code`, `RELATION_STATUS.code` 기준으로 upsert를 수행한다.
3. 기존 work DB와 reset 후 work DB 모두 같은 label, description, sort_order를 갖게 된다.

이 방식은 DB 파일을 직접 수정하지 않고도 lookup 정합화를 유지하기 위한 것이다.

---

# 관계 조회 규칙

특정 단어와 연결된 단어는 다음 로직으로 조회한다.

```sql
SELECT * FROM WORD_TABLE
WHERE id IN (
  SELECT CASE
    WHEN word_id_1 = ?
      THEN word_id_2
    ELSE word_id_1
  END
  FROM WORD_RELATION
  WHERE word_id_1 = ?
     OR word_id_2 = ?
)
```

이 쿼리는 양쪽 컬럼을 모두 확인하므로 양방향 조회가 가능하다.
