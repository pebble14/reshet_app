# AGENTS.md

이 지침은 Reshet 저장소 전체에 적용한다. 하위 `AGENTS.md`가 있으면 함께 적용한다. Reshet는 Windows Desktop을 우선하는 Flutter·SQLite 단어 관계 탐색 도구다. 단어 상세와 관계 그래프가 핵심이며, 주요 테이블은 `WORD_TABLE`과 `WORD_RELATION`이다. 그래프 관계는 `WORD_RELATION`을 기준으로 한다.

보고, 커밋 메시지, 새 공식 문서는 한국어를 기본으로 한다. 코드 식별자와 기존 파일명은 프로젝트 관례를 따른다.

## 승인과 실제 근거

- 사용자는 최종 승인자다. 코드·문서·설정·DB 수정과 커밋·병합·push·브랜치 정리는 사용자가 승인한 범위에서만 수행한다.
- 한 번의 명시적 승인이 여러 단계를 포함하면 각 단계의 검증을 통과한 뒤 이어서 진행한다. 새 semantic 판단, 범위 확대, 안전 실패가 생기면 필요한 결정을 요청한다.
- 어휘 의미 선택과 DB·문서·Git 실행 승인을 구별한다. DB 구조나 데이터 의미를 바꾸려면 사용자의 별도 사전 승인을 받는다.
- 읽기 전용 확인은 바로 수행할 수 있다. 입력 DB·source와 저장소는 읽기 전용으로 다룬다. 작업 지시에서 허용한 저장소 밖 research/progress derivative는 해당 범위에서 작성·갱신할 수 있다. Approval manifest·hold ledger·tracked 문서·DB 수정은 별도 실행 승인 범위를 따른다.
- 설계·정책·스키마·UX·구현 상태와 검증 결과는 실제 파일·DB·Git 및 실행 결과에 근거해 보고한다.

## 작업별 참조

| 작업 | 먼저 읽을 문서 |
| --- | --- |
| 작업 루틴 개선, 수정 제안, 문서·테스트·기능 변경, Git 마무리 | [개발 워크플로](docs/architecture/DEVELOPMENT_WORKFLOW.md)의 해당 작업 유형과 단계 |
| Flutter/Dart 설계·구현 | [lib/AGENTS.md](lib/AGENTS.md). Repository 계약을 다룰 때는 [데이터 경계 정책](docs/architecture/repository_data_boundary_policy.md)도 확인한다. |
| UX·그래프 설계 | [문서 색인의 현행 UX 계약](docs/README.md#ux와-navigation-계약)에서 관련 정책을 확인한다. Phase·audit 문서는 문서에 표시된 성격과 현재 구현을 확인하고 사용한다. |
| DB 구조·조회·쓰기 경로 | [스키마](docs/database/SCHEMA.md)와 [개발 워크플로의 SQL 검증 기준](docs/architecture/DEVELOPMENT_WORKFLOW.md#6-sql-검증-기준)을 확인한다. |
| 어휘 후보·착수 범위 제안, 연구, 보고서 재개, 승인 반영 | [reshet-lexical-research 스킬](.agents/skills/reshet-lexical-research/SKILL.md)에서 해당 단계의 절차를 확인한다. |

단순 읽기 전용 확인은 질문에 필요한 실제 자료를 확인한다. 작업 유형이나 검증 범위를 정해야 할 때 개발 워크플로의 해당 절을 읽는다. 한 요청에 여러 영역이 걸리면 영향이 있는 항목을 함께 적용한다.

## 공통 작업 원칙

- 목적에 맞는 가장 작은 작업 유형으로 시작한다. 파일 변경은 유형별 작업 브랜치에서 수행한다. 범위 변경이 필요하면 확인된 사실과 다음 작업 후보를 보고한다.
- 필요한 검증과 사용자 판단 비용을 함께 고려한다. 새 판단에 도움이 되는 조사와 문서화를 우선하고, 작성한 변경은 관련 명령으로 검증한다.
- 재현 가능한 명령어 검증은 Codex가 수행한다. UX 판단이 필요한 UI 테스트는 사용자가 수행하며, 실제 수행 결과에 근거해 보고한다.
- 기본 계층은 `UI → State/Controller → Repository → Data Source`다. UI의 데이터 접근은 Repository 경계를 따르며, 새 public boundary는 가능한 한 typed contract를 사용한다. `Map<String, dynamic>`은 legacy compatibility나 transition boundary에서 최소화한다. 핵심 기능은 오프라인에서 동작해야 한다.
- 대규모 구조 변경은 별도 승인 범위로 다룬다. 관계 방향·상태 코드·fallback은 실제 자료로 확인하고, transition/hybrid의 완료는 검증 후 판단한다.

## 어휘 표기와 결정 기록

- 한국어 meaning·비고·고유명사·발음 설명을 연구하거나 제안할 때는 [한국어 어휘 표기 정책](docs/semantic_research/korean_lexical_notation_policy.md)과 승인안 제출 전 필수 검토표를 적용한다. 불확실한 음가와 합성 경계에는 근거와 한계를 제시한다. 기존 승인 값의 변경은 해당 어휘에 대한 별도 사용자 승인을 따른다.
- 자동화는 증거 수집과 경고를 담당하며, 사용자가 semantic 표기와 hold 여부를 결정한다.
- 최종 semantic 결정과 Production 반영을 승인받으면 [결정 기록 기준과 색인](docs/semantic_decisions/README.md)을 적용한다. 기존 기록의 재사용·대체와 이력 보존도 해당 기준을 따른다. 상세 원자료와 연구 로그는 외부 research output에 둔다.

## 의존성과 라이선스

- 패키지를 추가하기 전에 패키지명, 목적, 라이선스, 선택 이유, 대체 가능성, 기존 코드로 해결할 수 없는 이유를 보고하고 승인을 받는다.
- 기본 허용 라이선스는 MIT, BSD, Apache 2.0이다. GPL·AGPL·LGPL 등 공개 의무가 발생할 수 있는 라이선스, 비상업 및 사용 범위 제한 라이선스는 금지한다.
- 의존성 변경 후에는 `pubspec.yaml`과 `pubspec.lock`에서 변경 패키지와 라이선스를 검증한다.
