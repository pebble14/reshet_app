# H0001·H0002·G0005 아버지 호칭 관계 결정

- 상태 · active
- 기록 성격 · 이전 뜻·비고 반영에 이은 관계 승인
- 판단 근거 복원 수준 · 높음
- 결정 및 적용일 · 2026-12-07
- [관계 승인 매니페스트](../../tool/data_provenance/manifests/h1_h2_g5_relation_followup_approved_content_slice.json)
- H0001 근거 · 의미 승인과 함께 검토한 관계 평가, `reshet_research_output/H1_cluster_20260822_ab8ec1aa/00_cluster_summary.md`. [H0001 기존 결정](h1_h2_g5_meaning_approval_approved_content_slice.md)

## 최종 결정

사용자는 보고서의 미반영 권장 관계를 채택했다. 작업 DB 적용은 신규 1건·교체 1건이다.

| 근거 보고서 | 의미 방향 | 관계 ID | 분류 / 유형 / 상태 / 저장 방향 | 조치 |
| --- | --- | --- | --- | --- |
| H0001 | H0001 ↔ H0002 | 1 | `etymological / root_shared / asserted / undirected` | 교체 |
| H0001 | H0002 → G0005 | 8789 | `etymological / borrowed_from / asserted / w2_to_w1` | 신규 |

## 핵심 판단 근거

히브리어와 아람어의 ‘아버지’가 형태와 뜻에서 대응한다. 신약의 ἀββά는 아람어 호칭을 옮긴 형태로 세 신약 용례가 모두 ‘아바, 아버지’에 해당한다.

## 채택하지 않은 주요 대안

H0178·H0251은 사전의 어원 추정과 용법 비교로 읽었다. 독립된 형태를 담은 기존 G0005 음역 관계는 이 검토의 배경이다.

## 남은 불확실성 및 재검토 조건

히브리어와 아람어 사이의 직접 차용 방향 및 생산적인 인명 분기는 각각 다른 근거가 필요한 문제다.

## 적용 검증

공식 모의 적용과 되돌리기, 반영기 테스트 31개, 적용 전 백업 및 공식 스냅숏에 대한 독립 SQL 대조를 통과했다. 이력 그룹 1796605475221521의 2행과 무결성 검사 정상·외래 키 위반 0건을 확인했다. 상세 검증은 `data/backups/approved_content_batch/relation_review_20261207/h1_h2_g5_verification.json`에 있다.
