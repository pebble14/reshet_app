# Reshet Windows 개발 재개 부록

2026-12-28 · OMEN 8-7 인수 기준. 사용자용 복구 절차는 [설명서 10장](../manual/ko/10.md)과 [11장](../manual/ko/11.md)에 있다.

## 1. 어디까지 끝났는지 확인하기

먼저 저장소 루트에서 현재 상태를 읽는다.

```powershell
git status -sb
git log -1 --oneline
git rev-parse main origin/main
git ls-remote origin refs/heads/main
```

마지막 명령은 네트워크가 있을 때 원격을 확인한다. 8-7 작업의 출발점은 8-6 완료 커밋 `5c3a5c4a`다. 8-7은 `test/independent-acceptance`에서 진행했다. 이 문서가 포함된 변경의 반영 여부는 현재 Git 상태와 `git log -1 -- docs/architecture/development_resume.md`로 확인한다. 미커밋 파일이 있으면 먼저 내용을 확인한다.

[전체 진행표](independent_research_and_translation_progress.md)에서 단계별 검사 결과와 보류 사항을, [요구사항 16절](independent_research_and_translation_plan.md)에서 완료 범위를 확인한다. 이후 [개발 절차](DEVELOPMENT_WORKFLOW.md)를 따른다. 개역한글 전자본 확정과 한국어 대조는 별도 과제이고 KJV는 보류다. 실제 타 기기 이전은 [이전 절차](../release/windows_backup_recovery_trial.md)에 따라 기기별로 기록한다.

## 2. 환경과 자료 준비

검증 환경은 Windows x64, Flutter stable 3.41.6, Dart 3.11.4, Visual Studio Community 18의 C++ 도구, 앱 1.1.0+6이다. 새 환경에서는 [pubspec.yaml](../../pubspec.yaml)과 잠금 파일, `flutter doctor -v`로 SDK·Windows 도구를 확인한다. [README](../../README.md)의 DB 경계도 확인한다.

| 준비물 | 용도와 보관 위치 |
| --- | --- |
| 추적 소스 | 별도 작업 폴더에 해당 버전의 소스, windows, assets, docs, tool, test, pubspec.yaml과 pubspec.lock을 함께 둔다. 미커밋 변경을 검증할 때도 대상 파일을 반영한다. |
| data/reshet_seed.db | Git에서 제외된 앱 초기 자료. 해당 버전의 검증된 seed 사본이 필요하다. 기존 포터블의 data/flutter_assets/data/reshet_seed.db에서 버전을 확인해 복사할 수 있다. 개인 작업 DB로 대체하지 않는다. |
| user_data/reshet_work.db | 개인 기록이 있는 포터블 DB. 개발 경로의 data/reshet_work.db와 구별한다. 시험에는 격리 사본만 쓴다. 앱을 닫고 WAL·SHM·journal 파일이 남으면 DB 파일 하나만 복사하지 않는다. 일관된 전체 백업을 사용한다. |
| scripture | 실행 파일 옆에 있는 원문·용례 색인 폴더 전체. DB 백업에 포함되지 않는다. 검증된 동일 버전 폴더를 쓰거나 [원문·색인 재검증 절차](occurrence_inventory_and_index.md)에서 고정 캐시와 변환 명령을 확인한다. |

새 프로젝트 사본에서 `flutter pub get`을 실행한다. 필요한 패키지가 캐시에 모두 있으면 `flutter pub get --offline`을 쓸 수 있다. 복사해 온 다른 프로젝트의 build와 .dart_tool은 재사용하지 않는다.

## 3. Windows 포터블 시험본 구성

1. 격리 프로젝트 루트에서 `flutter build windows --release --no-pub`을 실행한다. 성공 후 `build/windows/x64/runner/Release`의 **내용 전체**를 새 빈 Portable 폴더에 복사한다. 기존 사용자 폴더에 덮어쓰지 않는다.
2. study.exe 옆에 빈 파일 `reshet.portable`과 `user_data` 폴더를 만든다. 승인된 시험 사본을 `user_data/reshet_work.db`로 준비하고 같은 버전의 `scripture`를 둔다. 개인 시험본과 외부 배포 자료를 분리한다.
3. [설명서 원본](../manual/ko/index.txt)이 있는 docs/manual/ko 폴더 내용을 Portable/Manual에 복사한다. 목차와 11개 장이 data/flutter_assets/docs/manual/ko와 일치해야 한다. 기존 시험본의 ‘먼저 읽기.txt’도 확인해 함께 둔다.
4. 실행 후 홈 ⋮ → 데이터베이스 정보에서 Windows 포터블과 새 폴더의 user_data 경로를 대조한다. 예상과 다르면 입력·복원을 멈춘다. [포터블 사용·복구 안내](../release/windows_research_portable.md)를 참고한다.

## 4. 최근 검증 재현

격리 프로젝트 루트에 각 시험 **시작 시점**의 닫힌 포터블 사본을 아래 이름으로 준비한다. 최종 시험까지 진행된 최신 DB는 과거 검사의 초기 조건과 다르다. 입력이 맞지 않으면 원래 시험 사본을 찾고 기대값은 유지한다.

| 폴더 | 기준 문단의 초안 / 유효 확정 개정 | 검사 |
| --- | --- | --- |
| Trial85 | 7 / 3 | 8-4-G 완료 사본에서 개정·복구·내보내기 |
| Trial86 | 13 / 10 | 8-5 완료 사본에서 백업 왕복과 재개 |
| Portable | 15 / 10 | 8-6 완료 사본에서 8-7 도움말·연속 작업 |

모두 RP 마태복음 1장 1~2절 가상 문단 한 개와 연결 근거 3건이 있는 시험 자료다. 필요한 행에 해당하는 명령만 실행한다. Windows에서 SQLite DLL 복사 충돌을 피하도록 한 프로젝트에서는 순차 실행한다.

```powershell
flutter test --no-pub "--dart-define=TRIAL85_COPY=$PWD/Trial85/user_data/reshet_work.db" test/ui/translation_integration_trial.dart
flutter test --no-pub "--dart-define=PORTABLE_TRIAL=$PWD/Trial86" test/database/backup_recovery_trial.dart
flutter test --no-pub --concurrency=1 -r expanded "--dart-define=PORTABLE_TRIAL=$PWD/Portable" test/ui/user_manual_test.dart test/ui/independent_acceptance_trial.dart
```

마지막 명령의 기준은 도움말 9건과 연속 작업 1건이다. 위 명령은 최근 핵심 경로를 재현한다. 8-5·8-6의 전체 회귀 검사 수와 구분한다. [사용자 인수 과제](../release/windows_independent_acceptance_trial.md)는 별도 사본에서 수행한다. 실제 기능 오류나 기록 손실 가능성이 보이면 해당 작업을 멈추고 사본과 로그를 보존한다.
