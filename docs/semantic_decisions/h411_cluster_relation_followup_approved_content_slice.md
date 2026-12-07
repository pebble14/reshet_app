# H0411 지시어·제시 감탄사 관계 결정

- 상태 · active
- 기록 성격 · 이전 뜻·비고 반영에 이은 관계 승인
- 판단 근거 복원 수준 · 높음
- 결정 및 적용일 · 2026-12-07
- [관계 승인 매니페스트](../../tool/data_provenance/manifests/h411_cluster_relation_followup_approved_content_slice.json)
- H0411 근거 · R1 관계표와 후속 근칭·원칭 결정, `reshet_research_output/H0411_cluster_20261112_005a9c2b/00_cluster_summary.md`. [H0411 기존 결정](h411_cluster_approved_content_slice.md)

## 최종 결정

사용자는 보고서의 미반영 권장 관계를 채택했다. 작업 DB 적용은 신규 6건이다.

| 근거 보고서 | 의미 방향 | 관계 ID | 분류 / 유형 / 상태 / 저장 방향 | 조치 |
| --- | --- | --- | --- | --- |
| H0411 | H0411 ↔ H0428 | 8790 | `morphological / variant / asserted / undirected` | 신규 |
| H0411 | H0411 ↔ H0412 | 8791 | `etymological / root_shared / asserted / undirected` | 신규 |
| H0411 | H0428 ↔ H0429 | 8792 | `etymological / root_shared / asserted / undirected` | 신규 |
| H0411 | H0412 ↔ H0459 | 8793 | `morphological / variant / asserted / undirected` | 신규 |
| H0411 | H0412 → H0431 | 8794 | `morphological / derived / hypothesized / w1_to_w2` | 신규 |
| H0411 | H0431 ↔ H0718 | 8795 | `morphological / variant / hypothesized / undirected` | 신규 |

## 핵심 판단 근거

히브리어와 아람어 지시어의 형태·기능 대응, 같은 계열 안의 이형, 두 아람어 감탄사의 형태와 제시 기능을 구별했다.

## 채택하지 않은 주요 대안

H0412–H0479의 단순 이형 제안은 후속 근칭·원칭 판정을 반영하여 재검토 대상으로 둔다.

## 남은 불확실성 및 재검토 조건

지시어의 역사적 형성 순서와 H0431·H0718의 정확한 기원은 열린 문제다. 감탄사의 파생 및 이형 두 건은 가설이다.

## 적용 검증

공식 모의 적용과 되돌리기, 반영기 테스트 31개, 적용 전 백업 및 공식 스냅숏에 대한 독립 SQL 대조를 통과했다. 이력 그룹 1796605493264510의 6행과 무결성 검사 정상·외래 키 위반 0건을 확인했다. 상세 검증은 `data/backups/approved_content_batch/relation_review_20261207/h411_cluster_verification.json`에 있다.
