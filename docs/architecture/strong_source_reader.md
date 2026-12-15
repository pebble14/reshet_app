# Strong 원자료 열람

단어 상세와 Explorer가 공유하는 `WordInfoPanel`은 H/G 번호가 있을 때 기본적으로 접힌 원자료 영역을 제공한다. 검토 상태는 사용하지 않는다. 기존 검색과 상세 조회로 UUID를 확인하고 연결 단어를 읽기 전용 화면으로 연다. 참조 자체는 연구 관계로 저장하지 않는다.

## 자료 생성과 확인

[고정 원본 목록](../../tool/data_provenance/manifests/strong_sources.json)의 download_location에서 확보한 `HebrewStrong.xml`과 `strongsgreek.xml`을 `tool/data_provenance/.source_cache/`에 둔다. 출처와 변환 안내는 [앱의 자료 출처](../legal/data_attributions.md)에 있다. 원본 버전 변경 시 권리 고지, 해시, 변환 규칙, 앱의 번호 범위와 테스트를 함께 확인한다.

저장소 루트에서 실행한다.

```text
python -B tool/data_provenance/build_strong_reader.py
python -B tool/data_provenance/build_strong_reader.py --check
flutter test --no-pub test/ui/strong_source_section_test.dart test/ui/word_info_panel_test.dart
```

생성기는 두 파일의 SHA-256, 커밋과 라이선스가 고정값과 일치해야 출력한다. 검증 모드는 재생성 결과와 전체 파일 목록 및 내용을 대조한다. 앱은 XML을 해석하거나 네트워크에서 내려받지 않는다. `assets/strong_v1/`의 번호 500개 구간별 JSON 한 개를 펼칠 때 읽는다. 사용자 DB, 백업 및 스키마에 원자료를 추가하지 않는다.

항목 본문은 문자열과 `[표시 문자, 대상 번호]`를 순서대로 담는다. H는 w 요소의 본문과 src를 구분한다. G의 빈 greek, pronunciation, strongsref 요소는 각각 unicode, strongs, strongs 속성을 표시한다. G 참조의 language가 대상 H/G를 정한다. XML의 모든 속성이나 서문을 표시하는 기능은 아니다.

## 수동 확인

1. 격리한 시험 DB에서 네트워크 없이 H2를 열고 원자료를 펼친다. 숫자 1을 눌러 H1을 확인하고 뒤로 가서 원래 문맥을 확인한다. Windows Explorer와 좁은 단어 상세에서 반복한다.
2. G2의 0175는 H175로 이동하고 H2421의 2421은 현재 단어 안내를 표시하는지 확인한다. H7207의 7200a는 H7200을 가리킨다.
3. 시험용 중복 번호는 후보를 선택할 수 있고 미등록 번호는 원문을 유지하며 안내하는지 확인한다. 다른 단어를 선택하면 접힌 상태에서 시작한다.
4. 앱의 자료 출처에서 두 판본의 제공자, 라이선스, 변환 안내를 확인한다.
