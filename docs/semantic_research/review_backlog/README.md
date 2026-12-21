# Strong 참조 연구 대기 목록

| 목록 | 검토 범위 | 처리 결과 |
|---|---|---|
| [H–H 28쌍](hh_strong_reference_review.md) | 번호 의심 24쌍과 세부 번호 확인 4쌍 | 28쌍 검토 완료 · 관계 보류 7쌍 포함 |
| [G–H 72쌍](gh_strong_reference_review.md) | 헬라어 표제어 60개가 참조한 H 번호 | 72쌍 검토 완료 · 관계 보류 14쌍 포함 |

두 목록은 2026-12-18 배치 `20261218-065332Z_HH_5676`에서 선별한 연구 과제다. H는 히브리어·아람어 사전, G는 헬라어 사전 번호다. 번호와 검토 사유만으로 의미나 관계를 승인하지 않는다.

## 최초 100쌍 검토 완료

2026-12-21 [9차 승인 반영](../../semantic_decisions/gh09_strong_reference_approved_content_slice.md)으로 사용자 결정 100/100쌍을 기록했다. 미검토 0쌍이다. 원래 쌍 기준 신규 14, 수정 2, 삭제 19, 유지·직접선 제외 44, 관계 판단 보류 21쌍이다. 보류는 어휘 자체의 보류와 구분한다.

- H–H 보류 7쌍은 B01·02·03·04·06과 C03·04다. B04는 원래 선을 보류하고 다른 관계를 추가했다.
- G–H 보류 14쌍은 GH03·13·19·21·29·35·38·41·53·59·60·64·66·67이다.
- 대체 관계 생성과 GH20 상태 정정 등을 포함한 누적 DB 작업은 생성 27건, 수정 4건, 삭제 19건이다. 판단 사유와 재검토 조건은 [결정 기록](../../semantic_decisions/README.md)을 따른다.

## 별도 후속 연구

5~9차 후속 후보는 최초 16건에 GH09-F05와 F06~F08을 추가해 총 20건이다. GH09-F01~F04 네 건을 검토했고 16건이 대기 중이다. 번호 재배정은 유보하고 H2416의 의미·비고와 생명·혼·영의 번역 관계를 반영했다.

[G–H 5차 후속 후보 4건](gh05_followup_review.md)은 위 두 목록과 별도로 관리한다.

[G–H 6차 후속 후보 1건](gh06_followup_review.md)은 히브리어 몰약과 그리스어 몰약의 번역 대응을 다룬다.

[G–H 7차 후속 후보 3건](gh07_followup_review.md)은 랍비의 뜻풀이와 사랑하다·새 포도주의 번역 대응을 다룬다.

[G–H 8차 후속 후보 4건](gh08_followup_review.md)은 베데스다·벳새다의 풀이, 호산나의 중간 표현, 삼하 10:11의 원자료 번호를 다룬다.

[G–H 9차 후속 후보 8건](gh09_followup_review.md) 중 G2222, 혼 어휘군, 영 어휘군의 의미 정비와 H5397 생명의 숨 연구가 남았다.

## 연구용 기기에서 이어가기

1. 최신 `main`을 받은 뒤 각 표의 항목 번호와 Strong 번호로 검토 대상을 정한다. Git으로 공유되는 것은 문서이며 작업 DB와 상세 연구 자료는 별도로 관리한다.
2. 현재 DB의 관계와 [기존 승인 결정](../../semantic_decisions/README.md)을 먼저 확인한다. 앱의 [Strong 원자료](../../architecture/strong_source_reader.md)에서 해당 참조가 놓인 문장을 읽는다. 앱 없이도 아래 XML에서 항목을 찾을 수 있다.
3. 원문·독립 근거·반대 근거·미해결 사항을 구분한다. 정식 관계 채택, Strong 임시 참조 유지 또는 추가, 기존 관계로 충분, 제외, 보류 중 해당하는 의견을 제안한다. 단어의 의미 변경은 별도로 판단한다.
4. 세부 연구와 사용자 판단은 외부 연구 보고서에 항목 번호와 함께 남긴다. 목록 검토만으로 연구 진도나 DB를 변경하지 않는다. 승인 후 실제 반영한 결정은 기존 결정 기록 절차를 따른다.

## 원자료

- [Open Scriptures Hebrew Bible Project · HebrewStrong.xml](https://github.com/openscriptures/HebrewLexicon/blob/21c9add13bc727d3a951361778e97e3ff7afd1ce/HebrewStrong.xml) · CC BY 4.0
- [morphgnt · strongsgreek.xml 1.9](https://github.com/morphgnt/strongs-dictionary-xml/blob/dd6758b82f46b620804a8ea677d715844679eea1/strongsgreek.xml) · CC0 1.0

고정 XML에서 표제어와 참조 번호를 추려 번호를 네 자리로 정리했다. 한국어 검토 사유와 분류는 Reshet의 예비 의견이다. [출처와 이용 조건](../../legal/data_attributions.md) 및 [임시 관계 설계](../../architecture/strong_reference_relation_design.md)를 함께 참조한다.
