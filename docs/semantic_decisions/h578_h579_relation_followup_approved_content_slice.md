# H0578 탄식과 H0579 닥치다·기회 관계 결정

- 상태 · active
- 기록 성격 · 이전 뜻·비고 반영에 이은 관계 승인
- 판단 근거 복원 수준 · 높음
- 결정 및 적용일 · 2026-12-07
- [관계 승인 매니페스트](../../tool/data_provenance/manifests/h578_h579_relation_followup_approved_content_slice.json)
- H0578 근거 · R1, `reshet_research_output/H0576_continuous_20261206_ed7c37ee/H0578_cluster_20261206_ed7c37ee/00_cluster_summary.md`. [H0578 기존 결정](h578_cluster_approved_content_slice.md)
- H0579 근거 · H0579·H8385 R2 및 H8387 R1, `reshet_research_output/H0576_continuous_20261206_ed7c37ee/H0579_cluster_20261206_ed7c37ee/00_cluster_summary.md`. [H0579 기존 결정](h579_cluster_approved_content_slice.md)

## 최종 결정

사용자는 보고서의 미반영 권장 관계를 채택했다. 작업 DB 적용은 신규 10건이다.

| 근거 보고서 | 의미 방향 | 관계 ID | 분류 / 유형 / 상태 / 저장 방향 | 조치 |
| --- | --- | --- | --- | --- |
| H0578 | H0578 → H0592 | 8821 | `morphological / derived / asserted / w1_to_w2` | 신규 |
| H0578 | H0578 → H8386 | 8822 | `morphological / derived / asserted / w1_to_w2` | 신규 |
| H0578 | H0578 → H0593 | 8823 | `morphological / compound / hypothesized / w1_to_w2` | 신규 |
| H0578 | H5971 → H0593 | 8824 | `morphological / compound / asserted / w2_to_w1` | 신규 |
| H0578 | H0592 ↔ H8386 | 8825 | `semantic / similar / asserted / undirected` | 신규 |
| H0578 | H0056 ↔ H0578 | 8826 | `semantic / similar / asserted / undirected` | 신규 |
| H0578 | H0578 → G4727 | 8827 | `translation / literal_translation / asserted / w2_to_w1` | 신규 |
| H0579 | H0579 → H8385 | 8828 | `morphological / derived / asserted / w1_to_w2` | 신규 |
| H0579 | H8385 → H8387 | 8829 | `morphological / compound / hypothesized / w1_to_w2` | 신규 |
| H0579 | H7887 → H8387 | 8830 | `morphological / compound / asserted / w1_to_w2` | 신규 |

## 핵심 판단 근거

H0578의 탄식은 히브리어 명사 형성과 병행 표현, 사 19:8의 칠십인역에서 확인한다. H0579의 기회 용법은 H8385 명사와 연결되고, 다아낫 실로의 둘째 이름 요소는 실로 표제와 대응한다.

## 채택하지 않은 주요 대안

탄식과 닥치다의 두 동형 표제는 관계를 생성하지 않는다. 배·그릇과 전치사 어군의 연관 추정도 근거를 보고서에 남긴다.

## 남은 불확실성 및 재검토 조건

아니암과 다아낫 실로의 첫 요소는 경쟁 풀이를 반영해 합성 가설로 기록한다. H0579에서 H8385로의 파생은 삿 14:4의 기회 명사형에 적용한다.

## 적용 검증

공식 모의 적용과 되돌리기, 반영기 테스트 31개, 적용 전 백업 및 공식 스냅숏에 대한 독립 SQL 대조를 통과했다. 이력 그룹 1796605567380014의 10행과 무결성 검사 정상·외래 키 위반 0건을 확인했다. 상세 검증은 `data/backups/approved_content_batch/relation_review_20261207/h578_h579_verification.json`에 있다.
