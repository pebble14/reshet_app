# H0576 1인칭 대명사 관계 결정

- 상태 · active
- 기록 성격 · 이전 뜻·비고 반영에 이은 관계 승인
- 판단 근거 복원 수준 · 높음
- 결정 및 적용일 · 2026-12-07
- [관계 승인 매니페스트](../../tool/data_provenance/manifests/h576_cluster_relation_followup_approved_content_slice.json)
- H0576 근거 · R1, `reshet_research_output/H0576_continuous_20261206_ed7c37ee/H0576_cluster_20261206_ed7c37ee/00_cluster_summary.md`. [H0576 기존 결정](h576_cluster_approved_content_slice.md)

## 최종 결정

사용자는 보고서의 미반영 권장 관계를 채택했다. 작업 DB 적용은 신규 7건이다.

| 근거 보고서 | 의미 방향 | 관계 ID | 분류 / 유형 / 상태 / 저장 방향 | 조치 |
| --- | --- | --- | --- | --- |
| H0576 | H0576 ↔ H0589 | 8814 | `etymological / root_shared / asserted / undirected` | 신규 |
| H0576 | H0580 ↔ H0587 | 8815 | `morphological / variant / asserted / undirected` | 신규 |
| H0576 | H0586 ↔ H0587 | 8816 | `etymological / root_shared / asserted / undirected` | 신규 |
| H0576 | H0587 ↔ H5168 | 8817 | `morphological / variant / asserted / undirected` | 신규 |
| H0576 | H0589 ↔ H0595 | 8818 | `morphological / variant / asserted / undirected` | 신규 |
| H0576 | H0576 → G1473 | 8819 | `translation / literal_translation / asserted / w2_to_w1` | 신규 |
| H0576 | H0586 → G2249 | 8820 | `translation / literal_translation / asserted / w2_to_w1` | 신규 |

## 핵심 판단 근거

히브리어·아람어의 독립 1인칭 대명사를 수와 형태에 따라 비교하고, 칠십인역에서 대명사가 명시적으로 옮겨진 직접 대응을 기록했다.

## 채택하지 않은 주요 대안

H0595와 H0587의 단수·복수 대응은 1인칭 체계의 관찰로 보존한다. H0595를 H0587의 역사적 모형으로 삼을 직접 근거는 부족하다.

## 남은 불확실성 및 재검토 조건

기록형과 낭독형의 대응, 같은 화자의 표기 병용, 실제 축약·차용의 방향을 구별한다. 번역 관계는 대명사가 명시된 확인 구절에 적용한다.

## 적용 검증

공식 모의 적용과 되돌리기, 반영기 테스트 31개, 적용 전 백업 및 공식 스냅숏에 대한 독립 SQL 대조를 통과했다. 이력 그룹 1796605549020076의 7행과 무결성 검사 정상·외래 키 위반 0건을 확인했다. 상세 검증은 `data/backups/approved_content_batch/relation_review_20261207/h576_cluster_verification.json`에 있다.
