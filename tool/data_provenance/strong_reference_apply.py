"""고정된 H–H 5,676쌍 전용. 기본 동작은 읽기 전용 대조다."""
import argparse
from contextlib import closing
from datetime import datetime, timezone
import hashlib
import json
from pathlib import Path
import shutil
import sqlite3
import subprocess
import tempfile

import strong_reference_trial as trial

WORK = trial.WORK
SOURCE = "36e004c32b88796a3d2b93e96a39cb429ff9292023ffc78a5fefe7898e195e0e"
REPORT = "739f5ca86517d96119a97b5bf1e77110befb9f50fcd10cac7809d29dad2e8988"
PAIRS = "00739588c494ba21e30ab5ba49340e1975cd3acbbc58162bb8c2974e1986faf9"
TRIAL = trial.ROOT / ".dart_tool/strong_reference_trials/trial-mr0eig6l/report.json"
BACKUPS = Path.home() / "Documents/ReshetBackups"
BATCHES = trial.ROOT.parent / "reshet_research_output/strong_reference_batches"


def require(condition, message):
    if not condition:
        raise ValueError(message)


def encode(value):
    return json.dumps(value, ensure_ascii=False, sort_keys=True, separators=(",", ":")).encode()


def sha(data):
    return hashlib.sha256(data).hexdigest()


def save(path, value):
    with path.open("xb") as f:
        f.write(encode(value))
    require(path.read_bytes() == encode(value), f"기록 확인 실패 {path}")


def stable(path, expected):
    require(path.is_file() and path.resolve() == path and path.stat().st_nlink == 1,
            f"일반 파일 확인 필요 {path}")
    require(not list(path.parent.glob(path.name + "-*")), f"사이드카 발견 {path}")
    require(trial.digest(path) == expected, f"DB 해시 불일치 {path}")


def read_db(path):
    db = sqlite3.connect(path.as_uri() + "?mode=ro", uri=True, timeout=0)
    db.execute("PRAGMA query_only=ON")
    return closing(db)


def check_db(db, count):
    require(db.execute("PRAGMA journal_mode").fetchone() == ("delete",), "저널 모드 변경")
    require(db.execute("PRAGMA integrity_check").fetchall() == [("ok",)], "무결성 오류")
    require(not db.execute("PRAGMA foreign_key_check").fetchone(), "FK 위반")
    require(db.execute("SELECT count(*) FROM WORD_TABLE").fetchone() == (15033,), "단어 수")
    stats = db.execute("""SELECT count(*),sum(relation_type='strong_reference')
                          FROM WORD_RELATION""").fetchone()
    require(stats == (count, count-8635), f"관계 수 {stats}")


def check_pairs(items):
    require(len(items) == 5676 and sha(encode(items)) == PAIRS, "고정 H–H 목록 불일치")
    require(len({tuple(r["pair"]) for r in items}) == len(items), "중복 쌍")


def preview():
    stable(WORK, SOURCE)
    states, hashes, _, count = trial.authority(set())
    refs = list(trial.references())
    with read_db(WORK) as db:
        check_db(db, 8635)
        result = trial.plan(db, refs, states)
    check_pairs(result["hh"])
    require(count == 240 and list(states.values()).count(trial.APPROVED) == 1509,
            "승인 상태 변경")
    require(all(v in ("unapproved", trial.APPROVED) for v in states.values()), "보호 상태 확인 필요")
    stable(WORK, SOURCE)
    trial.progress._assert_inputs_unchanged(hashes)
    # 코드 줄바꿈이 Git 체크아웃 환경에 따라 달라지는 경우만 허용한다.
    fingerprints = {p.name: v for p, v in hashes.items()}
    require(len(fingerprints) == len(hashes), "입력 파일명 중복")
    for path in (Path(__file__), Path(trial.__file__)):
        fingerprints[path.name] = sha(path.read_bytes().replace(b"\r\n", b"\n"))
    result.update(states=states, inputs=fingerprints, pins=trial.reader.PINS,
                  protected=[], rule=trial.RULE, source=SOURCE, hh_sha256=PAIRS,
                  trial_report=REPORT, manifests=count, relation_type=trial.TYPE)
    return result, refs, hashes


def compare_trial(result):
    data = TRIAL.read_bytes()
    require(sha(data) == REPORT, "기존 시험 보고서 불일치")
    prior = json.loads(data)
    for key in ("summary", "hh", "gh_review", "excluded", "states", "pins", "rule",
                "protected", "manifests"):
        require(encode(prior[key]) == encode(result[key]), f"기존 시험과 차이 {key}")
    old = prior["hashes"].copy()
    current = result["inputs"].copy()
    for name in (Path(__file__).name, Path(trial.__file__).name):
        old.pop(name, None)
        current.pop(name, None)
    require(old == current, "시험 기준 입력 변경")


def checked_copy(path, dest):
    stable(path, SOURCE)
    with read_db(path) as db:
        db.execute("BEGIN")
        check_db(db, 8635)
        with path.open("rb") as src, dest.open("xb") as dst:
            shutil.copyfileobj(src, dst)
    stable(path, SOURCE)
    stable(dest, SOURCE)
    with read_db(dest) as db:
        check_db(db, 8635)


def prepare(result, stamp):
    compare_trial(result)
    backup = BACKUPS / f"reshet_work-pre-strong-reference-{stamp}.db"
    folder = BATCHES / f"{stamp}_HH_5676"
    for parent in (BACKUPS, BATCHES):
        require(parent.resolve() == parent, "출력 경로 우회")
        parent.mkdir(parents=True, exist_ok=True)
    folder.mkdir()
    checked_copy(WORK, backup)
    commit = subprocess.check_output(["git", "rev-parse", "HEAD"], cwd=trial.ROOT,
                                     text=True).strip()
    bundle = folder / "candidates.json"
    save(bundle, result)
    meta = dict(stage="prepared_only", backup=backup.name, backup_sha256=SOURCE,
                candidates_sha256=trial.digest(bundle), hh_sha256=PAIRS,
                base_commit=commit, timestamp_utc=stamp, summary=result["summary"])
    save(backup.with_suffix(".json"), meta)
    save(folder / "batch_manifest.json", meta)
    print(backup, bundle, meta["candidates_sha256"], sep="\n")


def load_bundle(folder, expected, result):
    require(folder.parent == BATCHES and folder.resolve() == folder, "배치 경로 확인 필요")
    data = (folder / "candidates.json").read_bytes()
    require(sha(data) == expected and data == encode(result), "후보 파일 또는 현재 입력 변경")
    meta = json.loads((folder / "batch_manifest.json").read_bytes())
    backup = BACKUPS / meta["backup"]
    require(backup.parent == BACKUPS and backup.suffix == ".db" and
            backup.name.startswith("reshet_work-pre-strong-reference-") and
            meta["candidates_sha256"] == expected and meta["backup_sha256"] == SOURCE and
            meta == json.loads(backup.with_suffix(".json").read_bytes()), "백업 기록 불일치")
    stable(backup, SOURCE)
    return backup


def audit(original, db, ids, result, refs):
    check_db(db, 14311)
    rows = trial.verify(original, db, ids, result["hh"])
    require(db.execute("SELECT * FROM RELATION_TYPE WHERE code=?", trial.TYPE[:1]).fetchone()
            == trial.TYPE, "관계 유형 불일치")
    require(db.execute("SELECT seq FROM sqlite_sequence WHERE name='WORD_RELATION'").fetchone()
            == (max(ids),), "관계 시퀀스 불일치")
    repeat = trial.plan(db, refs, result["states"])
    require(not repeat["hh"] and repeat["gh_review"] == result["gh_review"] and
            repeat["summary"]["isolated"] == 653, "재집계 불일치")
    return rows


def transact(target, backup, result, refs, hashes, out):
    stable(target, SOURCE)
    stable(backup, SOURCE)
    require(not target.samefile(backup), "백업 쓰기 금지")
    items = result["hh"]
    check_pairs(items)
    other = {p: v for p, v in hashes.items() if p != WORK}
    with read_db(backup) as original:
        check_db(original, 8635)

        def start():
            stable(target, SOURCE)
            check_db(db, 8635)
            trial.progress._assert_inputs_unchanged(other)

        def end(ids):
            rows = audit(original, db, ids, result, refs)
            save(out / "planned_rows.json", rows)
            stable(backup, SOURCE)
            trial.progress._assert_inputs_unchanged(other)

        with closing(sqlite3.connect(target.as_uri()+"?mode=rw", uri=True, timeout=0)) as db:
            ids = trial.insert_trial(db, items, check_start=start, check_end=end)
        print("COMMIT 완료. 재개방 검증 중", target, flush=True)
        with read_db(target) as reopened:
            rows = audit(original, reopened, ids, result, refs)
            require(encode(rows) == (out / "planned_rows.json").read_bytes(), "커밋 전후 불일치")
        stable(backup, SOURCE)
        trial.progress._assert_inputs_unchanged(other)
        return dict(added=len(ids), total=14311, isolated=653, remaining=0, fk=0,
                    integrity="ok", target_sha256=trial.digest(target),
                    rows_sha256=sha(encode(rows)))


def rehearse(backup, result, refs, hashes, out):
    with tempfile.TemporaryDirectory(prefix="reshet-hh-") as tmp:
        target = Path(tmp).resolve() / "work.db"
        checked_copy(backup, target)

        def interrupt(ids):
            require(len(ids) == 5676, "롤백 시험 건수 불일치")
            raise InterruptedError("의도한 커밋 직전 중단")

        with closing(sqlite3.connect(target)) as db:
            try:
                trial.insert_trial(db, result["hh"], check_end=interrupt)
            except InterruptedError:
                require(not db.in_transaction, "롤백 실패")
            else:
                raise ValueError("의도한 중단 누락")
        stable(target, SOURCE)
        report = transact(target, backup, result, refs, hashes, out)
        try:
            transact(target, backup, result, refs, hashes, out)
        except ValueError as exc:
            require("DB 해시 불일치" in str(exc), "예상 밖 재실행 오류")
        else:
            raise ValueError("중복 실행 차단 실패")
        stable(target, report["target_sha256"])
        restored = target.with_name("restore.db")
        checked_copy(backup, restored)
        restored.replace(target)  # 이 함수가 새로 만든 임시 DB만 복구한다.
        stable(target, SOURCE)
        with read_db(target) as db:
            check_db(db, 8635)
        trial.progress._assert_inputs_unchanged(hashes)
        report.update(mode="rehearsal", rollback=True, replay_blocked=True,
                      restored_sha256=trial.digest(target))
        return report


def verified_rehearsal(folder, expected):
    for path in folder.glob("rehearsal-*/verified.json"):
        record = json.loads(path.read_bytes())
        checks = dict(mode="rehearsal", candidates_sha256=expected, restored_sha256=SOURCE,
                      rollback=True, replay_blocked=True, added=5676, total=14311,
                      isolated=653, remaining=0, fk=0, integrity="ok")
        if (all(record.get(k) == v for k, v in checks.items()) and
                record.get("rows_sha256") == trial.digest(path.with_name("planned_rows.json"))):
            return True
    return False


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    mode = parser.add_mutually_exclusive_group()
    mode.add_argument("--prepare", action="store_true")
    mode.add_argument("--rehearse", action="store_true")
    mode.add_argument("--apply", action="store_true", help="별도 승인 후 실제 연구 DB 반영")
    parser.add_argument("--batch", type=Path)
    parser.add_argument("--sha256")
    parser.add_argument("--confirm-work-sha256")
    args = parser.parse_args()
    if args.apply and args.confirm_work_sha256 != SOURCE:
        parser.error("실제 반영은 승인된 원본 전체 SHA-256 확인 필요")
    if (args.rehearse or args.apply or args.batch or args.sha256) and not (args.batch and args.sha256):
        parser.error("고정한 배치 폴더와 후보 파일 SHA-256 필요")
    result, refs, hashes = preview()
    print(result["summary"], PAIRS)
    stamp = datetime.now(timezone.utc).strftime("%Y%m%d-%H%M%SZ")
    if args.prepare:
        prepare(result, stamp)
    elif args.batch:
        backup = load_bundle(args.batch, args.sha256, result)
        if args.rehearse or args.apply:
            out = args.batch / ("production" if args.apply else "rehearsal-" + stamp)
            if args.apply:
                require(verified_rehearsal(args.batch, args.sha256),
                        "동일 후보 사본 시험 기록 없음")
            out.mkdir()
            if args.rehearse:
                report = rehearse(backup, result, refs, hashes, out)
            else:
                report = transact(WORK, backup, result, refs, hashes, out)
                report["mode"] = "production"
            report["candidates_sha256"] = args.sha256
            save(out / "verified.json", report)
            print(report, out)
    else:
        compare_trial(result)
    if not args.apply:
        stable(WORK, SOURCE)
        trial.progress._assert_inputs_unchanged(hashes)


if __name__ == "__main__":
    main()
