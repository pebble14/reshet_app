# Semantic 결정 기록

이 디렉터리는 Reshet 어휘 연구에서 사용자가 최종 승인한 의미·비고·관계와 그 판단 근거를 단어 또는 논리적 클러스터 단위로 기록한다. 전체 조사 일지를 복제하지 않고, 나중에 프로젝트 열람자·사용자·Codex가 **무엇을 왜 선택했는지** 빠르게 확인하는 것이 목적이다.

## 문서의 역할

- 현재 사용자의 명시적 semantic 결정은 최종 선택이며 DB·문서·Git 실행 승인과 구별한다.
- 유효한 승인 manifest·hold ledger는 기록된 승인값·provenance·supersession·hold authority를 나타낸다.
- work DB는 실제 현재 적용 projection을 나타낸다.
- Evidence Packet·Review·cluster summary는 원자료·상세 증거·후보와 추천 이력을 보존한다.
- 이 디렉터리의 기록은 최종 선택과 그 근거·미채택 대안·남은 불확실성을 설명한다.

이 역할을 하나의 값 우선순위로 합치지 않는다. DB에 있다는 사실만으로 승인을 추정하거나 manifest에 있다는 이유로 실제 적용됐다고 가정하지 않는다. 불일치하면 유효한 승인 범위·supersession·적용 여부와 원인을 확인해 보고하며 어느 한쪽을 자동으로 덮어쓰지 않는다. 결정 기록만으로 DB나 manifest를 수정해서도 안 된다.

## 상태와 복원 수준

- `active`: 현재 결정이 그대로 유효하다.
- `partially_superseded`: 일부 의미나 관계가 후속 승인으로 대체되었고 나머지는 유효하다.
- `superseded`: 전체 결정이 후속 승인으로 대체되었다.
- 복원 수준 `높음`: 연구 산출물, 사용자 판단 대화, manifest와 Git 이력이 함께 남아 있다.
- 복원 수준 `중간`: 연구 산출물과 적용 기록은 있으나 당시의 대안 토론 일부가 남아 있지 않다.
- 복원 수준 `제한적`: manifest와 provenance로 최종값은 확인되지만 당시의 선택 이유는 최소한만 복원할 수 있다.
- 복원 수준 `미평가`: 기존 기록에 등급이 명시되지 않아 이번 색인 정리에서 새 등급을 부여하지 않았다. 낮은 신뢰도로 판정했다는 뜻은 아니다.

`소급 작성`은 결정 시점 이후에 기록을 작성했다는 뜻이며, 초기 소급 기록의 작성일은 2026-08-28이다. 실제 작성 성격과 복원 수준을 기록하고 확인되지 않은 이유를 추정해 채우지 않는다.

## 작성·재사용·변경 기준

다음은 새 결정 기록과 승인 반영 작업의 운영 기준이다. 이 기준으로 과거 개별 기록이나 승인값을 일괄 정규화하지 않는다.

1. 사용자가 meaning·sense·비고·relation·hold 또는 현행 meaning의 approval-only를 최종 선택하고 Production 반영까지 승인하면 결정 기록과 색인 갱신을 포함한다. 별도의 문서 작성 지시는 요구하지 않는다.
2. semantic 선택만 있거나 read-only 연구·미승인 추천 상태이면 tracked 결정 기록을 만들지 않는다. 외부 연구 산출물과 승인 authority는 구별한다.
3. 해당 적용 또는 approval-only/hold 검증, 독립 확인과 필요한 표준 progress 갱신이 성공한 뒤 commit 전에 기록한다. 적용 실패·blocker가 남아 있으면 완료된 active 기록으로 표시하지 않는다. Git은 실제 승인 범위에서만 진행한다.
4. 기록 단위는 논리적인 cluster·batch·결정 묶음이다. 여러 manifest에 걸친 하나의 결정을 연결하고 각 Strong·operation마다 별도 파일을 만들지 않는다. 최종 결정이 기존 active 기록과 정확히 같고 새 판단 변화가 없으면 해당 기록을 재사용하고 사유를 보고한다.
5. 새 기록에는 상태·결정일·대상·연결 authority·연구 산출물·실제로 확인한 복원 수준을 두고, `최종 결정`·`핵심 판단 근거`·`채택하지 않은 주요 대안`·`남은 불확실성 및 재검토 조건`을 포함한다. 정확한 최종값과 선택 이유를 쓰며 사용자가 말하지 않은 개인적 동기를 만들지 않는다. 상세 occurrence·감사표·실행 로그는 복제하지 않는다.
6. 새 사용자 승인이 기존 결정을 바꾸면 새 manifest 또는 hold authority와 새 기록을 연결한다. 이전 기록의 이력을 지우지 않고 변경 범위에 따라 `partially_superseded` 또는 `superseded`로 표시하며 색인도 갱신한다.
7. commit 전 최종값·비고·관계·hold를 manifest·현재 DB·ledger와 역할별로 대조하고, 표기 정책·개별 예외·supersession·색인 링크가 정확한지 확인한다. 필요한 기록이나 색인이 누락됐으면 해당 Production 작업을 완료로 보고하지 않는다.

## 결정 색인

| 결정 단위 | 대상 | 상태 | 복원 수준 | 결정/최초 적용일 | 기록 |
|---|---|---|---|---|---|
| GH09-F04 혼·영 번역 | H5315 → G5590, H7307 → G4151 직접 번역에 한정해 5483·5480 교체 | active | 높음 | 2026-12-21 | [결정 기록](gh09_f04_approved_content_slice.md) |
| GH09-F03 생명 번역 | H2416 → G2222 명사 생명·삶에 한정한 관계 1건 | active | 높음 | 2026-12-21 | [결정 기록](gh09_f03_approved_content_slice.md) |
| H2416 생명과 생물 | R2 의미 5개·비고 반영, 관계 4건 유지·번호 재배정 유보 | active | 높음 | 2026-12-21 | [결정 기록](h2416_cluster_approved_content_slice.md) |
| G–H Strong 참조 9차 4쌍 | 문맥 한정 번역 4건 추가·최초 100쌍 검토 완료 | active | 높음 | 2026-12-21 | [결정 기록](gh09_strong_reference_approved_content_slice.md) |
| G–H Strong 참조 8차 7쌍 | 애논 공통 어근 가설 1건 추가·기존 관계 유지 6쌍 | active | 높음 | 2026-12-20 | [결정 기록](gh08_strong_reference_approved_content_slice.md) |
| G–H Strong 참조 7차 3쌍 | 포도주 번역 관계 1건 추가·사랑하다와 랍비 기존 유지 2쌍 | active | 높음 | 2026-12-20 | [결정 기록](gh07_strong_reference_approved_content_slice.md) |
| G–H Strong 참조 6차 7쌍 | 기는 생물·유월절 번역 관계 2건 추가·직접 제외 및 기존 유지 4쌍·관계 보류 1쌍 | active | 높음 | 2026-12-20 | [결정 기록](gh06_strong_reference_approved_content_slice.md) |
| G–H Strong 참조 5차 8쌍 | 벨리알·고라 이름 전승 2건 추가·기존 유지 및 제외 5쌍·관계 보류 1쌍 | active | 높음 | 2026-12-19 | [결정 기록](gh05_strong_reference_approved_content_slice.md) |
| G–H Strong 참조 4차 10쌍 | 소돔 지명 전승 1건 추가·기존 유지 및 제외 5쌍·관계 보류 4쌍 | active | 높음 | 2026-12-19 | [결정 기록](gh04_strong_reference_approved_content_slice.md) |
| G–H Strong 참조 3차 11쌍 | 기존 유지·제외 7쌍, 관계 보류 3쌍, GH49 기존 경로 유지. DB 변경 없음 | active | 높음 | 2026-12-19 | [결정 기록](gh03_strong_reference_decisions.md) |
| G–H Strong 참조 2차 11쌍 및 GH20 정정 | 합성 가설 2건 추가·상태 1건 정정·비생성 7쌍·관계 보류 2쌍 | active | 높음 | 2026-12-19 | [결정 기록](gh02_strong_reference_approved_content_slice.md) |
| G–H Strong 참조 1차 11쌍 | 추정 합성 1건 추가·기존 유지 및 제외 7쌍·관계 판정 보류 3쌍 | partially_superseded | 높음 | 2026-12-19 | [결정 기록](gh01_strong_reference_approved_content_slice.md) |
| H–H Strong 세부 번호 4쌍 | 관계 비고 1건·파생 전환 및 비고 1건·관계 판정 보류 2쌍 | active | 높음 | 2026-12-19 | [결정 기록](hh04_strong_subnumber_approved_content_slice.md) |
| H–H Strong 참조 24쌍 | 관계 19건 삭제·13건 생성·1건 교체 | active | 높음 | 2026-12-18 | [결정 기록](hh24_strong_reference_approved_content_slice.md) |
| H0588·H0590·H0596·H0597 네 어휘군 | 11개 뜻·비고, 관계 3건 신규·1건 교체 | active | 높음 | 2026-12-14 | [결정 기록](h588_h598_approved_content_slice.md) |
| 미완료 어휘 17개 마감 | 기존 15개 뜻·비고, 신규 단어 2개, 어휘 보류 8건 해제 | active | 높음 | 2026-12-14 | [결정 기록](lexical_closeout_17_approved_content_slice.md) |
| H0584 신음 어휘군 | 뜻·비고 각 2건, 파생 관계 1건 (R1 A·B) | active | 보통 | 2026-12-14 | [결정 기록](h584_cluster_approved_content_slice.md) |
| H0581 아람어 복수 대명사 | 뜻·비고 각 1건, 의미 유사 관계 1건 (R1 A·B·C) | active | 높음 | 2026-12-10 | [결정 기록](h581_cluster_approved_content_slice.md) |
| H0578 탄식과 H0579 닥치다·기회 관계 후속 승인 | 신규 10건 | active | 높음 | 2026-12-07 | [결정 기록](h578_h579_relation_followup_approved_content_slice.md) |
| H0576 1인칭 대명사 관계 후속 승인 | 신규 7건 | active | 높음 | 2026-12-07 | [결정 기록](h576_cluster_relation_followup_approved_content_slice.md) |
| H0525·H0527 동형 표제와 관련 어휘군 관계 후속 승인 | 신규 17건·교체 11건 | active | 높음 | 2026-12-07 | [결정 기록](h525_h527_relation_followup_approved_content_slice.md) |
| H0519·H8198 여종 관계 후속 승인 | 신규 1건 | active | 높음 | 2026-12-07 | [결정 기록](h519_cluster_relation_followup_approved_content_slice.md) |
| H0411 지시어·제시 감탄사 관계 후속 승인 | 신규 6건 | active | 높음 | 2026-12-07 | [결정 기록](h411_cluster_relation_followup_approved_content_slice.md) |
| H0001·H0002·G0005 아버지 호칭 관계 후속 승인 | 신규 1건·교체 1건 | active | 높음 | 2026-12-07 | [결정 기록](h1_h2_g5_relation_followup_approved_content_slice.md) |
| H0579 닥치다와 기회 어휘군 | 3어휘 뜻·비고 (H0579·H8385 R2, H8387 R1) | active | 높음 | 2026-12-07 | [결정 기록](h579_cluster_approved_content_slice.md) |
| H0578 탄식과 아니암 어휘군 | 4어휘 뜻·비고 (R1) | active | 높음 | 2026-12-07 | [결정 기록](h578_cluster_approved_content_slice.md) |
| H0576 1인칭 대명사 어휘군 | 7어휘 뜻·비고 (R1) | active | 높음 | 2026-12-07 | [결정 기록](h576_cluster_approved_content_slice.md) |
| H0574 에므타니와 허리 어휘군 | R1 2어휘·비고 2건·신규 관계 2건 | active | 높음 | 2026-12-06 | [결정 기록](h574_cluster_approved_content_slice.md) |
| H0572 자루와 펼침 어휘군 | R1 2어휘·비고 2건·신규 관계 1건 | active | 높음 | 2026-12-06 | [결정 기록](h572_cluster_approved_content_slice.md) |
| H0570 에메쉬 시간 부사 | R3 1어휘·비고 1건·신규 관계 1건 | active | 높음 | 2026-12-06 | [결정 기록](h570_cluster_approved_content_slice.md) |
| H0569 아므라벨 인명 | R1 1어휘·비고 1건 | active | 높음 | 2026-12-06 | [결정 기록](h569_cluster_approved_content_slice.md) |
| H0535 아말과 쇠함 어휘군 | R1 3어휘·비고 3건·신규 관계 2건 | active | 높음 | 2026-12-06 | [결정 기록](h535_cluster_approved_content_slice.md) |
| H0518 접속사 임 | R1 1어휘·비고 1건 | active | 높음 | 2026-12-05 | [결정 기록](h518_cluster_approved_content_slice.md) |
| H0519 여종 | R1 1어휘·비고 1건 | active | 높음 | 2026-12-05 | [결정 기록](h519_cluster_approved_content_slice.md) |
| H0525 장인과 양육·신뢰 관련 어휘군 | R2 23어휘·비고 23건 | active | 높음 | 2026-12-05 | [결정 기록](h525_cluster_approved_content_slice.md) |
| H0531 아모츠와 강함 어휘군 | R2 10어휘·비고 10건·관계 신규 7건 및 교체 1건 | active | 높음 | 2026-12-05 | [결정 기록](h531_cluster_approved_content_slice.md) |
| H0528 아몬과 노·테베 | R1 2어휘·비고 2건·관계 1건 | active | 높음 | 2026-12-05 | [결정 기록](h528_cluster_approved_content_slice.md) |
| H0527 무리와 소리·동요 어휘군 | R2 및 후속 13어휘·비고 13건·보류 1건 | active | 높음 | 2026-12-05 | [결정 기록](h527_cluster_approved_content_slice.md) |
| H0517 어머니와 관련 어휘군 | R4 9어휘·비고 9건·관계 신규 4건 및 교체 1건 | active | 높음 | 2026-12-04 | [결정 기록](h517_cluster_approved_content_slice.md) |
| H0514 엘드게·H0515 엘드곤과 תקן 어휘군 | R1 4어휘·뜻 4개·비고 4건·관계 1건, 새 hold 0건 | active | 높음 | 2026-12-04 | [결정 기록](h514_h515_cluster_approved_content_slice.md) |
| H0513 엘돌랏·돌랏과 계보 명사 | R1 3어휘·뜻 4개·비고 3건·관계 5건, 새 hold 0건 | active | 높음 | 2026-12-04 | [결정 기록](h513_cluster_approved_content_slice.md) |
| H0512 엘고스·엘코쉬 사람 | R2 뜻 1개·비고 1건, 관계·보류 0건 | active | 높음 | 2026-12-03 | [결정 기록](h512_cluster_approved_content_slice.md) |
| H0511 엘가나와 קנה 어휘군 | R2 8어휘·뜻 11개·비고 8건·신규 관계 8건·교체 1건, 새 hold 0건 | active | 높음 | 2026-12-03 | [결정 기록](h511_cluster_approved_content_slice.md) |
| H0509 다그치다 | R1 뜻 1개·비고 1건, 관계·hold 0건 | active | 높음 | 2026-12-03 | [결정 기록](h509_cluster_approved_content_slice.md) |
| H508 엘바알과 פעל 어휘군 | R2 6어휘·뜻 10개·비고 6건·신규 관계 8건, 새 hold 0건 | active | 높음 | 2026-11-29 | [결정 기록](h508_cluster_approved_content_slice.md) |
| H501 엘르아사와 하다·만들다 어휘군 | R2 13어휘·뜻 16개·비고 13건·신규 관계 17건·교체 1건, 새 hold 0건 | active | 높음 | 2026-11-28 | [결정 기록](h501_cluster_approved_content_slice.md) |
| H500 엘르알레와 오르다 어휘군 | R4 25어휘·뜻 39개·비고 25건·신규 관계 23건·교체 2건, 새 hold 0건 | active | 높음 | 2026-11-28 | [결정 기록](h500_cluster_approved_content_slice.md) |
| H498 엘루새와 힘·피난 어휘군 | R2 24어휘·뜻 25개·비고 24건·신규 관계 23건·교체 5건, 새 hold 0건 | active | 높음 | 2026-11-27 | [결정 기록](h498_cluster_approved_content_slice.md) |
| H497 엘르아다와 꾸밈 어휘군 | R2 9어휘·뜻 11개·비고 9건·신규 관계 11건, 새 hold 0건 | active | 높음 | 2026-11-27 | [결정 기록](h497_cluster_approved_content_slice.md) |
| H496 엘르앗과 증언 어휘군 | R2 10어휘·뜻 16개·비고 10건·신규 관계 14건, 새 hold 0건 | active | 높음 | 2026-11-25 | [결정 기록](h496_cluster_approved_content_slice.md) |
| H495 엘라살 어휘군 | R1 뜻 1개·비고 1건, 신규 관계·hold 0건 | active | 높음 | 2026-11-25 | [결정 기록](h495_cluster_approved_content_slice.md) |
| H494 엘라단과 נ־ת־ן 어휘군 | 최신안 29어휘·뜻33·비고29·신규관계22·교체14, 새 hold 없음 | active | 높음 | 2026-11-25 | [결정 기록](h494_cluster_approved_content_slice.md) |
| H493 엘라암과 נעם 어휘군 | R2 13어휘·뜻13·비고13·신규관계9·교체3, 새 hold 없음 | active | 높음 | 2026-11-25 | [결정 기록](h493_cluster_approved_content_slice.md) |
| H486 알모닷과 엘마담 어휘군 | R1 2어휘·뜻2·비고2·신규 가설 관계1 | active | 높음 | 2026-11-25 | [결정 기록](h486_cluster_approved_content_slice.md) |
| H478 엘리사밧과 심판하다 어휘군 | R2 14어휘·뜻21·비고14·신규관계13·교체4, 새 hold 없음 | active | 높음 | 2026-11-24 | [결정 기록](h478_cluster_approved_content_slice.md) |
| H476 엘리사마와 듣다 어휘군 | R2 34어휘·뜻39·비고34·신규관계20·교체19, 새 hold 없음 | active | 높음 | 2026-11-24 | [결정 기록](h476_cluster_approved_content_slice.md) |
| H475 엘리아십 어휘군 | R2 19어휘·뜻25·비고19·신규관계23, 새 hold 없음 | active | 높음 | 2026-11-24 | [결정 기록](h475_cluster_approved_content_slice.md) |
| H473 엘리사 어휘군 | R1 뜻 1개·비고 1건, 신규 관계·hold 0건 | active | 높음 | 2026-11-24 | [결정 기록](h473_cluster_approved_content_slice.md) |
| H472 엘리세바와 일곱·맹세 어휘군 | R1 8어휘·뜻9·비고8·신규관계7·교체3, 새 hold 없음 | active | 높음 | 2026-11-24 | [결정 기록](h472_cluster_approved_content_slice.md) |
| H471 엘리아김 어휘군 | R2 뜻11·비고11·신규관계14·교체3, 새 hold 없음 | active | 높음 | 2026-11-23 | [결정 기록](h471_cluster_approved_content_slice.md) |
| H470 엘리가와 토하다 어휘군 | R2 뜻6·비고6·신규관계4, 새 hold 없음 | active | 높음 | 2026-11-23 | [결정 기록](h470_cluster_approved_content_slice.md) |
| H469 숨김·방위 및 인명 어휘군 | 의미 교체8·현행 승인1·비고9·신규관계8, 새 hold 없음 | active | 높음 | 2026-11-23 | [결정 기록](h469_cluster_approved_content_slice.md) |
| H468 바위·포위·형상 및 두로 이름군 | R2 의미34·비고23·관계신규18/교체4, H6737 hold 추가 | active | 높음 | 2026-11-18 | [결정 기록](h468_cluster_approved_content_slice.md) |
| H467 구출·피난 및 인명 어휘군 | CORE15 의미19·비고15·신규관계23(확정21·가설2), R2 장소·구출/보존·집합 의미 보완, 새 hold 없음 | active | 높음 | 2026-11-17 | [결정 기록](h467_cluster_approved_content_slice.md) |
| H466 놀라움·구별·이름 대용 어휘군 | CORE12 의미15·비고12·관계14(확정7·가설7), R2.1 서원 과분할 수정·H6382 완전 병기, 새 hold 없음 | active | 높음 | 2026-11-17 | [결정 기록](h466_cluster_approved_content_slice.md) |
| H465 판단·기도 및 인명 어휘군 | CORE10 의미14·비고10·관계12(확정10·가설2), R2 에플랄·예상하다·기도 비고 간청, 새 hold 없음 | active | 높음 | 2026-11-17 | [결정 기록](h465_cluster_approved_content_slice.md) |
| H464 엘리바스·금·운동 어휘군 | 의미4·비고4·구성관계2(확정1·가설1), R2 정련하다·날래다/뛰다·파생 보류·새 hold 없음 | active | 높음 | 2026-11-17 | [결정 기록](h464_cluster_approved_content_slice.md) |
| H463 엘리암·암미엘 이름군 | R3 의미2·비고2·합성4·이형1, 관용명·분석형 병기·새 hold 없음 | active | 높음 | 2026-11-17 | [결정 기록](h463_cluster_approved_content_slice.md) |
| H461 도움·인명 어휘군 | 신규승인25·기존8유지, 비고25, 관계신규6/교체25, G1663·H3270 R2·새 hold 없음 | active | 높음 | 2026-11-17 | [결정 기록](h461_cluster_approved_content_slice.md) |
| H460 더함·요셉 이름군 | CORE10 의미·비고, 관계신규7/교체3, H3254 단일 뜻·요세 단형, hold 없음 | active | 높음 | 2026-11-17 | [결정 기록](h460_cluster_approved_content_slice.md) |
| H456 계절·모욕 및 인명 | CORE7 의미·비고, 추운 철 단일 정의, 관계 신규7·hold 없음 | active | 높음 | 2026-11-16 | [결정 기록](h456_cluster_approved_content_slice.md) |
| H455 숨김·사랑 계열과 인명 | 기존11어휘 의미·비고, 신규관계11, H3160 적용 제외·새 hold 없음 | active | 높음 | 2026-11-16 | [결정 기록](h455_cluster_approved_content_slice.md) |
| H453 엘리후 이름 | H0453 의미1·비고1·확정 합성관계2, hold 없음 | active | 높음 | 2026-11-16 | [결정 기록](h453_cluster_approved_content_slice.md) |
| H452 엘리야 이름군 | H0452·G2243 의미·비고, 관계교체3·hold 없음, G2243 원천 경계 보존 | active | 높음 | 2026-11-14 | [결정 기록](h452_cluster_approved_content_slice.md) |
| H447 엘리엘 이름 | H0447 의미1·비고1·확정 합성관계1, hold 없음 | active | 높음 | 2026-11-14 | [결정 기록](h447_cluster_approved_content_slice.md) |
| H446 엘리압 이름 | H0446 의미1·비고1·확정 구성관계2, hold 없음 | active | 높음 | 2026-11-14 | [결정 기록](h446_cluster_approved_content_slice.md) |
| H445 호의·간청 및 인명 | CORE34, 기존 승인2 유지·관계 신규26/교체12, 신규 hold 없음 | `active` | 높음 | 2026-11-14 | [기록](h445_cluster_approved_content_slice.md) |
| H444 도덕적 타락 | H0444 의미1·비고1, 관계 비생성·hold 없음 | `active` | 높음 | 2026-11-13 | [기록](h444_cluster_approved_content_slice.md) |
| H443 주다·선물 이름군 | CORE14 의미·비고·관계19(확정17·가설2), H2080 케레 근사는 비고만·hold 없음 | `active` | 높음 | 2026-11-13 | [기록](h443_cluster_approved_content_slice.md) |
| H441 연결 어휘군 | CORE7 의미12행·비고7·관계8(확정4·가설4), 씨족·사역 기능 보존·hold 없음 | `active` | 높음 | 2026-11-13 | [기록](h441_cluster_approved_content_slice.md) |
| H435 엘룰월 | H0435 의미·비고, 관계 비생성·hold 없음 | `active` | 높음 | 2026-11-13 | [기록](h435_cluster_approved_content_slice.md) |
| H418 알굼·알묵 목재 명칭군 | H0418·H0484 뜻·비고, 가설 이형관계1건·hold 없음 | `active` | 높음 | 2026-11-12 | [기록](h418_cluster_approved_content_slice.md) |
| H410 신명·우박 어휘군 | 8개 뜻·비고, 관계 신규4·교체3, H417/H1378 R3 | `active` | 높음 | 2026-11-12 | [기록](h410_cluster_approved_content_slice.md) |
| H411 연결 어휘군 | 의미·비고, 후속 지시어 문법 검토 | active | 미평가 | 2026-11-12 | [기록](h411_cluster_approved_content_slice.md) |
| H413 연결 어휘군 | 의미·비고·관계, G2069 후속 검토 | active | 미평가 | 2026-11-12 | [기록](h413_cluster_approved_content_slice.md) |
| H408 부정 표현 어휘군 | 7개 뜻·비고, 관계5건·추정 어원4쌍 비생성 | `active` | 높음 | 2026-11-12 | [기록](h408_cluster_approved_content_slice.md) |
| H406 농부 | H0406 뜻·비고, G1092 직접 번역 관계 1건 | `active` | 높음 | 2026-11-09 | [기록](h406_cluster_approved_content_slice.md) |
| H404 압박 어휘군 | H0404·H0405 뜻·비고, 가설 파생 관계 1건 | `active` | 높음 | 2026-11-09 | [기록](h404_cluster_approved_content_slice.md) |
| H397 아기스 | H0397 뜻·비고 | `active` | 높음 | 2026-11-09 | [기록](h397_cluster_approved_content_slice.md) |
| H396 먹다·먹을 것 어휘군 | 10개 표제어 뜻·비고, 관계 8건 | `active` | 높음 | 2026-11-09 | [기록](h396_cluster_approved_content_slice.md) |
| H393 잔인함 어휘군 | H0393·H0394·H0395 뜻·비고, 관계 2건 | `active` | 높음 | 2026-11-09 | [기록](h393_cluster_approved_content_slice.md) |
| H391 거짓·신뢰 어휘군 | H0391·H0392·H3538·H3576–H3580 뜻·비고, 관계 6건 | `active` | 높음 | 2026-11-09 | [기록](h391_cluster_approved_content_slice.md) |
| H390 악갓·아카드 | H0390 뜻·비고 | `active` | 높음 | 2026-11-08 | [기록](h390_cluster_approved_content_slice.md) |
| H389 한정·확언·대조 어휘군 | H0389·H0403 뜻·비고, 관계 1건 | `active` | 높음 | 2026-11-08 | [기록](h389_cluster_approved_content_slice.md) |
| H386 지속·견고함 어휘군 | H0386·H0387·H0388·H0860 뜻·비고, 관계 2건 | `active` | 높음 | 2026-11-08 | [기록](h386_cluster_approved_content_slice.md) |
| H384 이디엘 | 이디엘·이티-엘 뜻·비고, 합성 관계 2건 | `active` | 높음 | 2026-11-08 | [기록](h384_cluster_approved_content_slice.md) |
| H383 연결 어휘군 | 5개 표제어 뜻·비고, 관계 3건 | `active` | 높음 | 2026-11-08 | [기록](h383_cluster_approved_content_slice.md) |
| H376 연결 어휘군 | 17개 표제어 뜻·비고, 관계 16건 | `active` | 높음 | 2026-11-08 | [기록](h376_cluster_approved_content_slice.md) |
| H374 에바 | H0374 뜻·비고 | `active` | 높음 | 2026-11-08 | [기록](h374_cluster_approved_content_slice.md) |
| H369 연결 어휘군 | H0369 뜻·비고, H0371 비고, 반의·이형 관계 | `active` | 높음 | 2026-11-08 | [기록](h369_cluster_approved_content_slice.md) |
| H366 연결 어휘군 | H0366·H0367·H0368 | `active` | 높음 | 2026-11-07 | [기록](h366_cluster_approved_content_slice.md) |
| H336 연결 어휘군 | H0336·H0348·G2403·H0350 | `active` | 높음 | 2026-11-07 | [기록](h336_cluster_approved_content_slice.md) |
| H332 연결 어휘군 | H0332·H0333·H0334 | `active` | 높음 | 2026-11-07 | [기록](h332_cluster_approved_content_slice.md) |
| H331 막다 의미·비고 | H0331 | `active` | 높음 | 2026-11-07 | [기록](h331_cluster_approved_content_slice.md) |
| H330 실 의미·비고 | H0330 | `active` | 높음 | 2026-11-06 | [기록](h330_cluster_approved_content_slice.md) |
| P2 승인 배치 | H2020, H5005, H6306, H6772와 파생 관계 | `partially_superseded` | 제한적 | 2026-08-10 | [기록](p2_approved_content_slice.md) |
| H1672·H1674 | 걱정하다·걱정 | `active` | 중간 | 2026-08-13 | [기록](h1672_h1674_approved_content_slice.md) |
| 첫 5-Strong 배치 | H1618, H4200, H4461, H5807, H6378 | `partially_superseded` | 제한적 | 2026-08-13 | [기록](first_semantic_batch_approved_content_slice.md) |
| 두 번째 semantic 배치 | H1564, H2251, H3958, H5229; H1833 hold | `partially_superseded` | 중간 | 2026-08-14 | [기록](second_semantic_batch_approved_content_slice.md) |
| P1 historical 승인 복원 | H1653, H1655, H1656 | `partially_superseded` | 제한적 | 2026-08-14 | [기록](p1_historical_approval_approved_content_slice.md) |
| H2646 | 덮개·방 | `partially_superseded` | 중간 | 2026-08-14 | [기록](h2646_approved_content_slice.md) |
| 세 번째 semantic 배치 | H1563, H1652, H5228, H5229, H6770, H6772, H2645와 관계 | `active` | 중간 | 2026-08-14·20 | [기록](third_semantic_batch_approved_content_slice.md) |
| H1·H2·G5 | 아버지 계열과 G5 호격 | `partially_superseded` | 높음 | 2026-08-22 | [기록](h1_h2_g5_meaning_approval_approved_content_slice.md) |
| H3 클러스터 | H3, H4, H24와 합성 관계 | `active` | 높음 | 2026-08-22 | [기록](h3_cluster_approved_content_slice.md) |
| H5 인명 | 아박다·아바그타 | `active` | 높음 | 2026-08-25 | [기록](h5_name_approved_content_slice.md) |
| H6 클러스터 | 멸망·상실 계열과 아바돈 | `partially_superseded` | 높음 | 2026-08-25 | [기록](h6_cluster_approved_content_slice.md) |
| H14 클러스터 | 원함·갈망·적대 관련 14개 Strong | `partially_superseded` | 높음 | 2026-08-25 | [기록](h14_cluster_approved_content_slice.md) |
| H18 클러스터 | 구유·살찌우다·곡물 창고 | `active` | 높음 | 2026-08-27 | [기록](h18_cluster_approved_content_slice.md) |
| H19 | 칼의 번뜩임 | `active` | 높음 | 2026-08-27 | [기록](h19_cluster_approved_content_slice.md) |
| H20 | 수박 | `active` | 높음 | 2026-08-28 | [기록](h20_cluster_approved_content_slice.md) |
| H21 | 아비와 H1 파생 관계 | `active` | 높음 | 2026-08-28 | [기록](h21_cluster_approved_content_slice.md) |
| H22 | 아비엘과 H1·H410 합성 관계 | `partially_superseded` | 높음 | 2026-08-29 | [기록](h22_cluster_approved_content_slice.md) |
| H23 클러스터 | 아비아삽·아비-아사프와 에비아삽·에브야사프 | `active` | 높음 | 2026-08-30 | [기록](h23_cluster_approved_content_slice.md) |
| H25 | 기브온의 아버지와 H1·H1391 구성 관계 | `active` | 높음 | 2026-08-30 | [기록](h25_cluster_approved_content_slice.md) |
| H26 클러스터 | 아비가일·아비갈과 H1523–H1525 즐거움 계열 | `partially_superseded` | 높음 | 2026-08-31 | [기록](h26_cluster_approved_content_slice.md) |
| H27 클러스터 | 판단·송사·단·다니엘·미디안 계열 25개 승인과 H1777·H4092 hold | `partially_superseded` | 높음 | 2026-09-12 | [기록](h27_cluster_approved_content_slice.md) |
| H1777 | 심판·변호·다툼·다스림 의미와 창세기 6:3 해석 비고, hold 해제 | `active` | 높음 | 2026-09-12 | [기록](h1777_meaning_note_approved_content_slice.md) |
| 승인 meaning 표기 정책 정비 | 기존 승인 18개 Strong의 한국어 meaning 표기 | `active` | 높음 | 2026-09-12 | [기록](approved_meaning_notation_policy_correction.md) |
| H0026 분석 표기 | 아비가일·아비갈·아비-가일·아비-갈 | `active` | 높음 | 2026-09-12 | [기록](h0026_analytic_name_notation_approved_content_slice.md) |
| H0022·H1841·G1158 분석 표기 | 아비엘·아비-엘과 다니엘·다니-엘 | `active` | 높음 | 2026-09-13 | [기록](h0022_h1841_g1158_analytic_name_notation_approved_content_slice.md) |
| H28 클러스터 | 아비다·아비-다와 H0001·H3045 합성 관계 | `active` | 높음 | 2026-09-13 | [기록](h28_cluster_approved_content_slice.md) |
| H29 클러스터 | 아비야·아비-야와 H0001·H3050 합성 관계 및 G0007 음역 관계 | `active` | 높음 | 2026-09-14 | [기록](h29_cluster_approved_content_slice.md) |
| H30 클러스터 | 아비후·아비-후와 H0001·H1931 합성 관계 | `active` | 높음 | 2026-09-19 | [기록](h30_cluster_approved_content_slice.md) |
| H31 클러스터 | 아비훗·아비-후드와 H1·H1935 합성 및 G10 음역 관계 | `active` | 높음 | 2026-09-20 | [기록](h31_cluster_approved_content_slice.md) |
| H32 클러스터 | 아비하일·아비-하일과 H1·H2428 합성 관계 | `active` | 높음 | 2026-09-20 | [기록](h32_cluster_approved_content_slice.md) |
| H33 클러스터 | 아비에셀·이에셀 인명과 가문 소속형 4개, 파생·합성·가설 변이 관계 | `active` | 높음 | 2026-09-20 | [기록](h33_cluster_approved_content_slice.md) |
| H36 클러스터 | 아비둡·아비-투브와 H1·H2898 합성 관계 | `active` | 높음 | 2026-09-22 | [기록](h36_cluster_approved_content_slice.md) |
| H37 클러스터 | 아비달·아비-탈과 H1·H2919 합성 관계 | `active` | 높음 | 2026-09-22 | [기록](h37_cluster_approved_content_slice.md) |
| H38 클러스터 | 아비얌·아비-얌과 H1·H3220 합성 관계, H29·H8043 관계 비생성 | `active` | 높음 | 2026-09-23 | [기록](h38_cluster_approved_content_slice.md) |
| H39 클러스터 | 아비마엘·아비-마엘과 H1 합성 관계, H410 관계 비생성 | `active` | 높음 | 2026-09-24 | [기록](h39_cluster_approved_content_slice.md) |
| H40·H1125 클러스터 | 아비멜렉·아비-멜레크와 벤아비나답·벤-아비-나다브, 합성 관계 3건 | `active` | 높음 | 2026-09-27 | [기록](h40_cluster_approved_content_slice.md) |
| H41 클러스터 | 아비나답·아비-나다브와 H1·H5068 합성 관계, H1125 관계 보류 유지 | `active` | 높음 | 2026-09-27 | [기록](h41_cluster_approved_content_slice.md) |
| H42 클러스터 | 아비노암·아비-노암과 H1·H5278 합성 관계 | `active` | 높음 | 2026-09-28 | [기록](h42_cluster_approved_content_slice.md) |
| H45 클러스터 | 아비알본·아비-알본과 H1 합성 관계, H22 관계 비생성 | `active` | 높음 | 2026-10-03 | [기록](h45_cluster_approved_content_slice.md) |
| H46 클러스터 | 강하신 분·힘센·날개 어휘군과 세메벨 병기, 확정 3·가설 합성 2 관계 | `active` | 높음 | 2026-10-04 | [기록](h46_cluster_approved_content_slice.md) |
| H48 클러스터 | 아비람·아브람 인명 표기와 구성·단축형·개명 관계 6건 | `active` | 높음 | 2026-10-04 | [기록](h48_cluster_approved_content_slice.md) |
| H49 클러스터 | 아비삭·사게 인명과 빗나감·잘못·허물·식가욘, 확정 4·가설 1 관계 | `active` | 높음 | 2026-10-04 | [기록](h49_cluster_approved_content_slice.md) |
| H50 클러스터 | 아비수아·엘리사·밧세바 및 슈아 어휘군, 관계 18건·H7774 hold | `active` | 높음 | 2026-10-06 | [기록](h50_cluster_approved_content_slice.md) |
| H51 클러스터 | 아비술·아히살 및 담·이동·노래·소 어휘군, H7794/H8450 소·G5022 수소, 관계11건·H8284 hold | `active` | 높음 | 2026-10-06 | [기록](h51_cluster_approved_content_slice.md) |
| H52 클러스터 | 아비새·요사위야·이스위 표기와 같음·평원·예물 어휘군, 관계12건·어원 관계2개 보류 | `active` | 높음 | 2026-10-07 | [기록](h52_cluster_approved_content_slice.md) |
| H53 클러스터 | 압살롬·살렘·솔로몬과 평안·갚음·제사 어휘군, CORE31 승인·관계35건·H8003 hold | `active` | 높음 | 2026-10-07 | [기록](h53_cluster_approved_content_slice.md) |
| H54 클러스터 | 아비아달·남음·유익 어휘군, CORE19 승인·관계21건·H3491 hold | `active` | 높음 | 2026-10-12 | [기록](h54_cluster_approved_content_slice.md) |
| H55 클러스터 | 휘돌며 올라가다, 단일 용례의 의미·비고와 관계 비생성 | `active` | 높음 | 2026-10-13 | [기록](h55_cluster_approved_content_slice.md) |
| H56 클러스터 | 슬픔·애도(哀悼) 계열과 참으로·그러나·오빌, CORE5 승인·파생 관계2건·추정 관계2건 비생성 | `active` | 높음 | 2026-10-13 | [기록](h56_cluster_approved_content_slice.md) |
| H58 클러스터 | 풀밭·아벨 지명군·므홀랏 출신형·아빌레네, CORE12 승인·관계18건·본문2건 비고 보존 | `active` | 높음 | 2026-10-13 | [기록](h58_cluster_approved_content_slice.md) |
| H68 클러스터 | 돌·추·건축 어휘군, CORE25 승인·신규 관계26건·어원 관계4건 보류 | `active` | 높음 | 2026-10-13 | [기록](h68_cluster_approved_content_slice.md) |
| H73 클러스터 | 띠, 제사장·관리의 복장과 허리로 한정하지 않는 착용 범위, 관계 비생성 | `active` | 높음 | 2026-10-13 | [기록](h73_cluster_approved_content_slice.md) |
| H74 클러스터 | 아브넬·등불·농경·직조·화덕·네리야 이름군, CORE11 승인·관계8건·잠21:4 경쟁 독법 보존 | `active` | 높음 | 2026-10-15 | [기록](h74_cluster_approved_content_slice.md) |
| H76 확장 어휘군 | 물집·종기, 에베스·입산 이름군, 솟아나다·발하다와 샘, CORE6 승인·관계3건·비생성2건 | `active` | 높음 | 2026-10-15 | [기록](h76_cluster_approved_content_slice.md) |
| H79 클러스터 | 씨름하다·먼지·가루, CORE3 승인·여성명사 파생1건·H79–H80 관계 비생성 | `active` | 높음 | 2026-10-15 | [기록](h79_cluster_approved_content_slice.md) |
| H85·G11 이름군 | 아브라함·아브-라함, 의미·비고2건과 기존 관계3건 교체·H87/H48 승인 유지·어원 불확실성 보존 | `active` | 높음 | 2026-10-15 | [기록](h85_cluster_approved_content_slice.md) |
| H86 외침 어휘 | 무릎을 꿇다·불확실성 비고, 관계 비생성·신규 hold 없음 | `active` | 높음 | 2026-10-16 | [기록](h86_cluster_approved_content_slice.md) |
| H88·H178 어휘군 | 오봇 지명·신접한 자·가죽 부대·죽은 이의 영, CORE2 승인·파생1건·추정 어원 비생성 | `active` | 높음 | 2026-10-16 | [기록](h88_cluster_approved_content_slice.md) |
| H89·H90·H91 이름군 | 아게·아각·아가그 및 아각 사람·아가그 가문(家門) 사람, CORE3 승인·파생1건·비교 관계 비생성 | `active` | 높음 | 2026-10-16 | [기록](h89_cluster_approved_content_slice.md) |
| H92 묶음·결속 어휘 | 묶음·묶는 줄·무리·둥근 천장, 의미4·비고1·관계 비생성·아모스 불확실성 보존 | `active` | 높음 | 2026-10-16 | [기록](h92_cluster_approved_content_slice.md) |
| H93 호두 어휘 | 호두 의미1·집합적 호두나무 문맥 비고1, 일반 견과 대안과 수종 불확실성 보존·관계 비생성 | `active` | 높음 | 2026-10-16 | [기록](h93_cluster_approved_content_slice.md) |
| H94·H95·H103 어휘군 | 아굴·아구르, 삯, 거두어 모으다, 의미3·비고2·가설 파생1건·신규 hold 없음 | `active` | 높음 | 2026-10-16 | [기록](h94_cluster_approved_content_slice.md) |
| H96·H97 클러스터 | 방울·에글라임 및 가설 파생 관계 | `active` | 높음 | 2026-10-16 | [기록](h96_cluster_approved_content_slice.md) |
| H98·H99·H100 클러스터 | 못·늪, 슬픔, 갈대·밧줄 및 공통 어근2건(가설1 포함) | `active` | 높음 | 2026-10-16 | [기록](h98_cluster_approved_content_slice.md) |
| H101 클러스터 | 오목한 그릇·연주하다·음악·포도즙 틀 및 가트 이름군, CORE14 승인·관계13건·추정 어원2건 비생성 | `active` | 높음 | 2026-10-17 | [기록](h101_cluster_approved_content_slice.md) |
| H102 클러스터·H6211 수록 | 군사 집단·타격 계열 Strong6, 파생2, 아람어 풀 보충1 | active | 높음; Strong 표제와 보충 어휘 분리 | 2026-10-17 | [기록](h102_cluster_approved_content_slice.md) |
| H104 클러스터 | 편지 어휘2·강제 역무 G29, 의미3·비고3·공통어원 대응1·기존 비교 관계 유지 | `active` | 높음 | 2026-10-17 | [기록](h104_cluster_approved_content_slice.md) |
| H105 그릇 어휘 | 그릇 의미1·비고1, 형태·어원 불확실성 보존·관계 비생성 | `active` | 높음 | 2026-10-17 | [기록](h105_cluster_approved_content_slice.md) |
| H106 어휘군 | 주먹·휩쓸어가다·흙 덩어리 의미3 유지 승인·비고3·파생2, 욜1:17 해석 미해결 보존 | `active` | 높음 | 2026-10-17 | [기록](h106_cluster_approved_content_slice.md) |
| H108 클러스터 | 안개·불탄 나무·원인/관련 기능·재앙·정도/힘, meaning5·비고4·관계 비생성 | `active` | 높음 | 2026-10-17 | [기록](h108_cluster_approved_content_slice.md) |
| H109·H110 클러스터 | 슬프게 하다 유지 승인·앗브엘/아드베엘 병기·비고2, 붙임표 및 추정 구성 관계 비사용 | `active` | 높음 | 2026-10-18 | [기록](h109_cluster_approved_content_slice.md) |
| H111 클러스터 | CORE34 검토·33 신규 승인, 신명/지명 경쟁 해석·높임/아름다움/영광 정돈·관계38 | `active` | 높음 | 2026-10-19 | [기록](h111_cluster_approved_content_slice.md) |
| H112 잇도 | 기존 meaning 유지 승인·비고1, 관계 비생성·hold 없음 | `active` | 높음 | 2026-10-19 | [기록](h112_cluster_approved_content_slice.md) |
| H113 클러스터 | 주·주인/받침·아도니 이름군 CORE16, 최종 표기 보완·비고16·확정관계15·가설4 | `active` | 높음 | 2026-10-19 | [기록](h113_cluster_approved_content_slice.md) |
| 히브리어·아람어 표현 정비 | 원어·발음·음역, 누적2308단어·2334표현 | active | 미평가 | 2026-10-08~09 (결정 기간) | [기록](hebrew_aramaic_transliteration_approved_content_slice.md) |
| 헬라어 표현 정비 | 최초 6,106표현 검수와 승인 적용, G2458 Strong 악센트 일치·사용자 어형 미확인 비고, 현재 표현 보류6 | `active` | Strong 표제 선택과 역사적 인명 해석 구분 | 2026-10-11 | [기록](greek_expression_approved_content_slice.md) |
| 라틴어 표현 정비 | 최초 159단어·166표현 검수 후 유보5 정리, populus 분리로 현재 160단어·167표현, 역사적 독법 일부 미확정 | `active` | 사전 장단·교재식 독법·서로 다른 어휘 구분 | 2026-10-11 | [기록](latin_expression_approved_content_slice.md) |
| 영어·현대 외국어 표현 정비 | 영어 155단어·166표현 음역 NULL 유지, 독일어·러시아어·이탈리아어 4표현 교정·발음 보완 | `active` | 출처 확인·한글 근사·복수형 전사 구성 구분 | 2026-10-10 | [기록](modern_foreign_expression_approved_content_slice.md) |
| 기타 고대 언어 정비 | 고대 페르시아어·아카드어·우가릿어 전량 3단어의 표현·의미·비고 | `active` | 학술 읽기·재구 읽기·한정기호와 불확실성 구분, 상업 재배포 가능한 원천과 참고용 자료 분리 | 2026-10-10 | [기록](other_ancient_languages_approved_content_slice.md) |
| H115 클러스터 | 아도라임·장엄함 CORE11, 앗다르·아드람멜레크 병기, 비고11·관계10 | `active` | 높음 | 2026-10-19 | [기록](h115_cluster_approved_content_slice.md) |
| H116 시간·서사 부사 | 그때·이에 1 sense·비고1, 관계 비생성·hold 없음 | `active` | 높음 | 2026-10-19 | [기록](h116_cluster_approved_content_slice.md) |
| H258 연결 어휘군 | CORE25·의미30행·관계18 | `active` | 높음 | 2026-10-29 | [기록](h258_cluster_approved_content_slice.md) |
| H119 클러스터 | CORE22 의미·비고·관계20, H726 아람 사람 및 Ketiv/Qere 설명·신규 hold 없음 | `active` | 높음 | 2026-10-19 | [기록](h119_cluster_approved_content_slice.md) |
| H133 아드마다·아드마타 | 동일 인명 병기·비고1, 관계 비생성·hold 없음 | `active` | 높음 | 2026-10-20 | [기록](h133_cluster_approved_content_slice.md) |
| H143·H144 아달월 | 아달·아다르 월명2·비고2·무방향 대응1, 어원 추정 보존·hold 없음 | `active` | 높음 | 2026-10-20 | [기록](h143_cluster_approved_content_slice.md) |
| H149 충실한 이행 부사 | 충실히(忠實히) 단일 의미·문맥 비고, 관계 비생성·hold 없음·어원 불확실성 보존 | `active` | 높음 | 2026-10-21 | [기록](h149_cluster_approved_content_slice.md) |
| H150·H1871 화폐 단위 | H150 다릭·H1871 화폐 단위, 비고2·화폐 동일시 불확실성 보존·관계 비생성 | `active` | 높음 | 2026-10-21 | [기록](h150_cluster_approved_content_slice.md) |
| H153 클러스터 | CORE14 팔·힘·군대·씨·이스르엘 의미·비고 및 관계13, 권세는 힘에 포함·표기 병기 | `active` | 높음 | 2026-10-21 | [기록](h153_cluster_approved_content_slice.md) |
| H156 클러스터 | CORE8 타작·사랑·호소, H577 아!·H4994 부디/자 및 파생2·의미유사1 관계 | `active` | 높음 | 2026-10-21 | [기록](h156_cluster_approved_content_slice.md) |
| H161 클러스터 | 오핫·오하드와 에훗·에후드 인명 병기·비고 및 가설 공통 어근 관계1 | `active` | 높음 | 2026-10-21 | [기록](h161_cluster_approved_content_slice.md) |
| H162 클러스터 | CORE17 감탄사·지시 조사·동물명·인명 및 관계11, H338 재칼·H1888 단일 의미·불확실성 보존 | `active` | 높음 | 2026-10-21 | [기록](h162_cluster_approved_content_slice.md) |
| H163 아하와 지명 | 기존 단일 의미 승인·비고 추가, 강·지점 식별과 외래 기원 추정 보존·관계 비생성·hold 없음 | `active` | 높음 | 2026-10-21 | [기록](h163_cluster_approved_content_slice.md) |
| H165 장소 의문 클러스터 | CORE11 최신 단일/복수 의미·구문 비고·관계7, 허브 제외·hold 없음 | `partially_superseded` | 높음 | 2026-10-22 | [기록](h165_cluster_approved_content_slice.md) |
| H166 천막 클러스터 | CORE8 단일 의미·비고6·관계9, 천막 대표어·삿19:9 해석 한계·신규 hold 없음 | `active` | 높음 | 2026-10-22 | [기록](h166_cluster_approved_content_slice.md) |
| H174·G250 침향 | 단일 의미·비고2, 기존 inferred 관계 유지·신규 hold 없음 | `active` | 높음 | 2026-10-22 | [기록](h174_cluster_approved_content_slice.md) |
| H175·G2 아론 이름 | 공통 아론·아하론 meaning·비고2, 직접 음역 관계 교체1·hold 없음 | `active` | 높음 | 2026-10-22 | [기록](h175_cluster_approved_content_slice.md) |
| H176 클러스터 | CORE12 의미·비고, 파생·합성 관계11·신규 hold 없음 | `active` | 높음 | 2026-10-22 | [기록](h176_cluster_approved_content_slice.md) |
| H180 클러스터 | CORE15 의미·비고, 물길·소산 보완·관계10·신규 hold 없음 | `active` | 높음 | 2026-10-22 | [기록](h180_cluster_approved_content_slice.md) |
| H184 표시 동사 | 표시하다(標示하다)와 경계 문맥 구분·비고1·관계 생성 없음 | `active` | 높음 | 2026-10-22 | [기록](h184_cluster_approved_content_slice.md) |
| H186·H5813·H5810 클러스터 | 인명 병기·강하다 단일 의미·비고3·파생1, 어원·용례 분석 차이 보존 | `active` | 높음 | 2026-10-22 | [기록](h186_cluster_approved_content_slice.md) |
| H187 우살·우잘 | 단일 고유명 meaning·비고, 겔27:19 독법 차이·어원·위치 미확정 보존·관계 비생성·hold 없음 | `active` | 높음 | 2026-10-22 | [기록](h187_cluster_approved_content_slice.md) |
| H191 클러스터 | H191·H196 어리석은 및 H200 어리석음 통일·비고·파생1·공통 어근1·경쟁 해석 보존·hold 없음 | `active` | 높음 | 2026-10-22 | [기록](h191_cluster_approved_content_slice.md) |
| H192 메로다크 이름 계열 | H192·H1255·H4757·H4781 관용명·원문 근사 병기·비고4·형태 변이1·신규 hold 없음 | `active` | 높음 | 2026-10-23 | [기록](h192_cluster_approved_content_slice.md) |
| H193 클러스터 | CORE25 최신 의미·비고19·형성/변이/공통 어근 관계28·H354 사슴·H440 가문 사람·신규 hold 없음 | `partially_superseded` | 높음 | 2026-10-23 | [기록](h193_cluster_approved_content_slice.md) |
| H195 을래 강 이름 | 을래·울라이 단일 의미·비고, 관계 비생성·신규 hold 없음 | `active` | 높음 | 2026-10-23 | [기록](h195_cluster_approved_content_slice.md) |
| H197 클러스터·H361 후속 | CORE12 의미·비고, H361 현관·주랑 보완, H490 건축 공간 풀이 보존, H492 관용 기능, 관계10·신규 hold 없음 | `active` | 높음 | 2026-10-23 | [기록](h197_cluster_approved_content_slice.md) |
| H201 클러스터 | CORE14 의미15개·비고13건·관계11건, H559 2의미·H564 인지명 통합·H3982/H3983 명령 | `active` | 높음 | 2026-10-23 | [기록](h201_cluster_approved_content_slice.md) |
| H202 클러스터 | CORE13 의미18개·비고11건·관계17건, 번역 구별 대안·어원 보류·의미 유사 관계 | `active` | 높음 | 2026-10-24 | [기록](h202_cluster_approved_content_slice.md) |
| H210·H211 이름 클러스터 | 우바스·우파즈와 오빌·오피르 단일 의미·비고2, 금 환유·본문 대안 보존·관계 비생성·hold 없음 | `active` | 높음 | 2026-10-24 | [기록](h210_cluster_approved_content_slice.md) |
| H212 바퀴 | 바퀴 단일 의미·비고 NULL 유지, 관계 비생성·hold 없음 | `active` | 높음 | 2026-10-25 | [기록](h212_cluster_approved_content_slice.md) |
| H213 재촉·서두름과 좁음 | 의미2개·몰아붙임/מִן 구문 비고, 관계 비생성·hold 없음 | `active` | 높음 | 2026-10-25 | [기록](h213_cluster_approved_content_slice.md) |
| H214 저장·창고·에셀 클러스터 | CORE3 의미·비고, 가설 파생2·느13:13 본문비평 유보·hold 없음 | `active` | 높음 | 2026-10-25 | [기록](h214_cluster_approved_content_slice.md) |
| H215 빛·불·들 및 관련 이름 클러스터 | CORE20 의미26개·비고19·관계20, 가문 소속·관용/원문 표기 병기·본문 불확실성 보존·hold 없음 | `active` | 높음 | 2026-10-25 | [기록](h215_cluster_approved_content_slice.md) |
| H220 우리·궤·사자 및 관련 이름 클러스터 | CORE17 의미19개·비고17·관계12, H739 용사/아리엘 비고·H741/H2025 화덕·H3833 성별 구분·hold 없음 | `active` | 높음 | 2026-10-26 | [기록](h220_cluster_approved_content_slice.md) |
| H225 동의·표징·도래 및 엘리아다 클러스터 | 의미7·비고7·관계6(확정4·가설2), H2978 입구·진입 통로 설명·H184 기존 승인 유지·신규 hold 없음 | `active` | 높음 | 2026-10-26 | [기록](h225_cluster_approved_content_slice.md) |
| H227·H233 시간·상황 지시 부사 클러스터 | 그때·그러면 각1의미·비고2·가설적 이형 관계1, 렘11:15 미해결 보존·신규 hold 없음 | `active` | 높음 | 2026-10-26 | [기록](h227_cluster_approved_content_slice.md) |
| H228 가열 동사 | 뜨겁게 하다 단일 의미·비고1, 능동·수동 통합·관계 비생성·hold 없음 | `active` | 높음 | 2026-10-26 | [기록](h228_cluster_approved_content_slice.md) |
| H229 에스배·히솝 식물명 클러스터 | 인명 병기·식물명1의미 통합·비고3, 가설 파생1·번역 대응 교체1·종 식별 유보·hold 없음 | `active` | 높음 | 2026-10-26 | [기록](h229_cluster_approved_content_slice.md) |
| H230 확고함 | 확고하다(確固하다) 단일 의미·비고1, 떠남·공표 대안 보존·관계 비생성·hold 없음 | `active` | 높음 | 2026-10-26 | [기록](h230_cluster_approved_content_slice.md) |
| H232 허리띠·결박구·불 계열 클러스터 | CORE5 meaning5·비고5·관계2, 수갑의 형태 불확실성·사슬 의미 보존·hold 없음 | `active` | 높음 | 2026-10-27 | [기록](h232_cluster_approved_content_slice.md) |
| H234 기념·기억·남성 및 인명 클러스터 | CORE14 meaning18행·비고14·신규관계9·교체3, G2197 원천 이름 병기·관계4쌍 보류·신규 hold 없음 | `active` | 높음 | 2026-10-27 | [기록](h234_cluster_approved_content_slice.md) |
| H235 이동·염소·아사셀 클러스터 | CORE6 meaning8행·비고6·신규관계3(확정2·가설1), H5795/H5796 암염소 보존·H5799 명칭 승인·hold 없음 | `active` | 높음 | 2026-10-27 | [기록](h235_cluster_approved_content_slice.md) |
| H238 듣다·귀·저울·고유명사 클러스터 | CORE14 meaning15행·비고14·신규관계14(확정11·가설3), H239 헤아리다·H240 장비·H3153 붙임표 보충·hold 없음 | `active` | 높음 | 2026-10-27 | [기록](h238_cluster_approved_content_slice.md) |
| H249 본토·돋다·세라 가문 클러스터 | CORE11 meaning12행·비고11·신규관계10·교체3(확정9·가설4), 가문 소속 풀이·돋다 일관성·hold 없음 | `active` | 높음 | 2026-10-27 | [기록](h249_cluster_approved_content_slice.md) |
| H251 클러스터·H91 가문 표기 | CORE36·H91 의미 정리·비고35·신규관계55, H301·H3505 유지·hold 없음 | `active` | 높음 | 2026-10-29 | [기록](h251_cluster_approved_content_slice.md) |
| H254 화로 | 화로(火爐) 1의미·비고1, 관계 비생성·hold 없음 | `active` | 높음 | 2026-10-29 | [기록](h254_cluster_approved_content_slice.md) |
| H118 아달리야·아달랴 | 동일 인명 병기·비고, 관계 비생성·hold 없음 | `active` | 높음 | 2026-10-19 | [기록](h118_cluster_approved_content_slice.md) |
| H260 습지 풀 | 의미1·비고1, 관계 비생성·hold 없음 | `active` | 높음 | 2026-10-29 | [기록](h260_cluster_approved_content_slice.md) |
| H262 클러스터 | 전달·하와·마을9개 의미·비고, 관계8·H3265 누락 행 보완 분리 | `active` | 높음 | 2026-10-30 | [기록](h262_cluster_approved_content_slice.md) |
| H268 뒤·이후 연결군 | CORE17 중 신규15 승인·H315 유지·H318 hold, 신규관계13 | `partially_superseded` | 높음 | 2026-10-30 | [기록](h268_cluster_approved_content_slice.md) |
| H270 잡음·소유 연결군 | CORE10 meaning14행·비고10·신규관계9·교체2, H270 의미 재분할·G881 원천 이름 병기·신규 hold 없음 | `active` | 높음 | 2026-10-30 | [기록](h270_cluster_approved_content_slice.md) |
| H280 수수께끼 연결군 | 신규4개 의미·비고4·무방향 관계2, H284 유지·H4240 어원 관계 보류·hold 없음 | `active` | 높음 | 2026-10-30 | [기록](h280_cluster_approved_content_slice.md) |
| H303 알랍·기름·젖 연결군 | CORE7 meaning8행·비고7·관계5(확정1·가설4), 풍자향 병기·관계2보류·hold 없음 | `active` | 높음 | 2026-10-30 | [기록](h303_cluster_approved_content_slice.md) |
| H306 보석·일생·꿈 연결군 | CORE15 의미·비고·신규관계6 | active | 미평가 | 2026-11-01 | [기록](h306_cluster_approved_content_slice.md) |
| H307 악메다 지명 | meaning1·비고1, 관용명·교재식 근사 병기·관계 비생성·hold 없음 | `active` | 높음 | 2026-11-01 | [기록](h307_cluster_approved_content_slice.md) |
| H308 아하스배 인명 | meaning1·비고1, 관용명·교재식 근사 병기·관계 비생성·hold 없음 | `active` | 높음 | 2026-11-01 | [기록](h308_cluster_approved_content_slice.md) |
| H318 시간 부사 | 마침내 1의미·비고·hold 해제, 관계 비생성·기존 승인 유지 | `active` | 높음 | 2026-11-01 | [기록](h318_cluster_approved_content_slice.md) |
| H323 태수 관직명 연결군 | H323·H324 각1의미·비고2·무방향 관계1·hold 없음 | `active` | 높음 | 2026-11-01 | [기록](h323_cluster_approved_content_slice.md) |
| H325 아하수에로 인명 | 관용명·교재식 근사 병기1의미·비고1, 관계 비생성·hold 없음 | `active` | 높음 | 2026-11-01 | [기록](h325_cluster_approved_content_slice.md) |
| H326·H327 비교군 | 식별명칭 병기·왕의 형용사 의미2·비고2, 관계 비생성·hold 없음 | `active` | 높음 | 2026-11-01 | [기록](h326_cluster_approved_content_slice.md) |
| H328 의미·비고 | H0328 | active | 높음 | 2026-11-01 | [결정 기록](h328_cluster_approved_content_slice.md) |
| H329 의미·지명·비고 | H0329 | active | 높음 | 2026-11-01 | [결정 기록](h329_cluster_approved_content_slice.md) |
| H407 악삽·주술 어휘군 | H0407·H3784·H3785·H3786 의미·비고, 가설 파생1·공통 어근2·hold 없음 | active | 높음 | 2026-11-12 | [결정 기록](h407_cluster_approved_content_slice.md) |
| H415·H416 야곱의 엘 복합 명칭 | H0415·H0416 의미·비고·구성관계5, hold 없음 | active | 높음 | 2026-11-12 | [결정 기록](h415_cluster_approved_content_slice.md) |
| H419 사랑·친족·용기·식물·인명 클러스터 | CORE16 의미23행·비고16·신규관계16·교체1, R2 및 G1138 수정 반영, hold 없음 | active | 높음 | 2026-11-13 | [결정 기록](h419_cluster_approved_content_slice.md) |
| H420 엘다아 인명 | H0420 의미1·비고1·합성관계2(확정1·가설1), hold 없음 | active | 높음 | 2026-11-13 | [결정 기록](h420_cluster_approved_content_slice.md) |
| H421 슬픔·맹세·저주 연결군 | CORE6 의미9행·비고6·관계3(확정2·가설1), H451 성서 용법 명시·hold 없음 | active | 높음 | 2026-11-13 | [결정 기록](h421_cluster_approved_content_slice.md) |
| H442 알루스 지명 | H0442 의미1·비고1·관계 비생성·hold 없음 | active | 높음 | 2026-11-13 | [결정 기록](h442_cluster_approved_content_slice.md) |
| H450·H1182 이름 클러스터 | 의미2·비고2·합성4·무방향 이름형1, hold 없음 | active | 높음 | 2026-11-14 | [결정 기록](h450_cluster_approved_content_slice.md) |

| H458 엘리멜렉·말기엘 이름과 소속형 | 의미3·비고3·신규관계5, 가문 소속·어원 차이 보존·hold 없음 | active | 높음 | 2026-11-17 | [결정 기록](h458_cluster_approved_content_slice.md) |

## 열람 및 후속 판단 원칙

1. 새 제안을 만들기 전에 관련 Strong이 이 색인에 있는지 확인한다.
2. 관련 기록의 최종 결정·배제 대안·잔여 불확실성을 읽은 뒤 active manifest와 현재 DB projection을 대조한다.
3. 기존 결정을 단순히 다시 제안하지 않는다. 새 근거 또는 현재 사용자의 명시적 변경 지시가 기존 판단에 영향을 줄 때 해당 범위만 재검토 후보로 보고한다.
4. 새 근거가 있어도 Codex가 기존 결정을 자동으로 폐기하지 않는다. 사용자가 최종 결정한다.
5. 로컬 연구 산출물 이름은 상세 근거를 찾기 위한 식별자다. 연구 산출물은 Git tracked authority가 아니며 다른 checkout에 존재하지 않을 수 있다.
