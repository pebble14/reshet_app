"""7-2 격리 실험. 저장소 루트에서 python -B tool/data_provenance/translation_trial.py"""
import hashlib
import json
import os
from pathlib import Path
import shutil
import sqlite3
import statistics
import subprocess
import sys
import tempfile
import time
from contextlib import closing

ROOT = Path(__file__).resolve().parents[2]
LAB = ROOT / "build/r72"
N = 500
MARK = "PRIVATE-72-가상문단"
DDL = """
CREATE TABLE translation_meta(version INTEGER, identity TEXT);
INSERT INTO translation_meta VALUES(1,'trial');
CREATE TABLE translation_unit(id INTEGER PRIMARY KEY,book TEXT,confirmed INTEGER);
CREATE TABLE translation_revision(unit INTEGER REFERENCES translation_unit, rev INTEGER,
 body TEXT,reason TEXT,question TEXT,PRIMARY KEY(unit,rev));
CREATE TABLE translation_range(unit INTEGER,rev INTEGER,seq INTEGER,addr TEXT,
 PRIMARY KEY(unit,rev,seq),FOREIGN KEY(unit,rev) REFERENCES translation_revision);
CREATE TABLE translation_evidence(unit INTEGER,rev INTEGER,origin TEXT,
 PRIMARY KEY(unit,rev),FOREIGN KEY(unit,rev) REFERENCES translation_revision);
CREATE TABLE translation_draft(unit INTEGER PRIMARY KEY REFERENCES translation_unit,
 generation INTEGER,payload TEXT);
CREATE INDEX book_idx ON translation_unit(book);
"""
TABLES = {line.split()[2].split("(")[0] for line in DDL.splitlines()
          if line.startswith("CREATE TABLE")}
CASES = [
    ["1:1#1[0,3)"], ["1:31#1[2,5)", "2:1#1[0,2)"],
    ["2:1#1", "2:5#1"], ["3:1#1", "3:1#2"],
]


def sha(path):
    with path.open("rb") as f:
        return hashlib.file_digest(f, "sha256").hexdigest()


def connect(path, write=False):
    assert path.resolve().is_relative_to(LAB.resolve())
    db = sqlite3.connect(path.resolve().as_uri() + ("?mode=rw" if write else "?mode=ro"),
                         uri=True)
    db.execute("PRAGMA foreign_keys=ON")
    return db


def names(db):
    return {r[0] for r in db.execute("SELECT name FROM sqlite_master WHERE type='table'")}


def digest(db, tables):
    h = hashlib.sha256()
    for t in sorted(tables):
        h.update(t.encode())
        for row in sorted(map(repr, db.execute(f'SELECT * FROM "{t}"'))):
            h.update(row.encode() + b"\n")
    return h.hexdigest()


def create(path):
    path.touch(exist_ok=True)
    with closing(connect(path, True)) as db:
        db.executescript(DDL)
        with db:
            for i in range(N):
                db.execute("INSERT INTO translation_unit VALUES(?,?,2)", (i, f"B{i%10}"))
                for rev in [1, 2]:
                    body = f"{MARK} {i} / {rev}\n둘째 줄"
                    db.execute("INSERT INTO translation_revision VALUES(?,?,?,?,?)",
                               (i, rev, body, "시험 이유", "질문"))
                    for j, ref in enumerate(CASES[i % 4]):
                        db.execute("INSERT INTO translation_range VALUES(?,?,?,?)",
                                   (i, rev, j, "SIM-v1:" + ref))
                    db.execute("INSERT INTO translation_evidence VALUES(?,?,?)",
                               (i, rev, f"SIM-v1:원행{i}"))
                db.execute("INSERT INTO translation_draft VALUES(?,1,?)", (i, body + " 수정"))


def describe(paths):
    return {p.name: sha(p) for p in paths}


def verify(paths, baseline, expected):
    for p in paths:
        with closing(connect(p)) as db:
            assert db.execute("pragma integrity_check").fetchall() == [("ok",)]
            assert not db.execute("pragma foreign_key_check").fetchall()
            if p == paths[0]:
                assert digest(db, baseline[0]) == baseline[1]
            if p == paths[-1]:
                assert TABLES <= names(db)
                assert db.execute("SELECT * FROM translation_meta").fetchall() == [(1, "trial")]
                assert digest(db, TABLES) == expected


def backup(paths, folder):
    folder.mkdir()
    for p in paths:
        with closing(connect(p)) as db:
            db.execute("VACUUM INTO ?", (str(folder / p.name),))
    files = [folder / p.name for p in paths]
    (folder / "manifest.json").write_text(json.dumps(describe(files)))
    return files


def recover(paths):
    folder = paths[0].parent
    flag = folder / "pending"
    if flag.exists():
        for p in paths:
            shutil.copyfile(p.with_suffix(".old"), p)
        assert describe(paths) == json.loads(flag.read_text())
        flag.unlink()


def restore(paths, folder, failure=None, *, allow_replace=False):
    # 시험 중 다른 쓰기는 없다. 실제 앱에서는 저장 잠금과 재시작 복구가 필요하다.
    files = [folder / p.name for p in paths]
    if describe(files) != json.loads((folder / "manifest.json").read_text()):
        raise ValueError("세트 불일치")
    for f in files:
        with closing(connect(f)) as db:
            if db.execute("PRAGMA integrity_check").fetchall() != [("ok",)] or list(
                    db.execute("PRAGMA foreign_key_check")):
                raise ValueError("손상")
            if f == files[-1]:
                if not TABLES <= names(db):
                    raise ValueError("구형 또는 불완전")
                if db.execute("SELECT * FROM translation_meta").fetchall() != [(1, "trial")]:
                    raise ValueError("형식")
    if not allow_replace and describe(paths) != describe(files):
        raise PermissionError("현재 자료와 다름")
    flag = paths[0].parent / "pending"
    for p, f in zip(paths, files):
        shutil.copyfile(p, p.with_suffix(".old"))
        shutil.copyfile(f, p.with_suffix(".new"))
    flag.write_text(json.dumps(describe(paths)))
    try:
        for i, p in enumerate(paths):
            os.replace(p.with_suffix(".new"), p)
            if i == 0 and failure == "exit":
                os._exit(72)
            if i == 0 and failure == "error":
                raise OSError("교체 실패 주입")
        if describe(paths) != describe(files):
            raise ValueError("교체 불일치")
        flag.unlink()
    finally:
        recover(paths)


def timed(fn):
    start = time.perf_counter_ns()
    fn()
    return (time.perf_counter_ns() - start) / 1e6


def guarded_copy(source, dest):
    with closing(connect(source)) as db:
        if any(t.lower().startswith("translation_") for t in names(db)):
            raise PermissionError("개인 번역 포함")
        db.execute("VACUUM INTO ?", (str(dest),))


def trial(base, mode, parent, baseline):
    folder = parent / mode
    folder.mkdir()
    paths = [folder / "work.db"]
    shutil.copyfile(base, paths[0])
    if mode == "B":
        paths.append(folder / "translation.db")
    target = paths[-1]
    create(target)
    with closing(connect(target, True)) as db:
        def save():
            with db:
                db.execute("UPDATE translation_draft SET generation=generation+1,"
                           "payload=payload||'가' WHERE unit=0")
        save_ms = statistics.median(timed(save) for _ in range(30))
        assert db.execute("SELECT generation FROM translation_draft WHERE unit=0").fetchone() == (31,)
        expected = digest(db, TABLES)
        limit = db.execute("pragma page_count").fetchone()[0]
        db.execute(f"pragma max_page_count={limit}")
        try:
            with db:
                db.execute("UPDATE translation_draft SET generation=999 WHERE unit=0")
                db.execute("UPDATE translation_draft SET payload=zeroblob(16000000) WHERE unit=0")
        except sqlite3.OperationalError as exc:
            assert exc.sqlite_errorcode == sqlite3.SQLITE_FULL
        else:
            raise AssertionError("SQLITE_FULL")
        assert digest(db, TABLES) == expected

    def reopen():
        with closing(connect(target)) as db:
            assert db.execute("SELECT generation FROM translation_draft WHERE unit=0").fetchone() == (31,)

    reopen_ms = statistics.median(timed(reopen) for _ in range(15))
    with closing(connect(target)) as db:
        def book():
            rows = db.execute("SELECT body FROM translation_unit JOIN translation_revision "
                              "ON unit=id AND rev=confirmed WHERE book='B3'").fetchall()
            assert len(rows) == N // 10
        book_ms = statistics.median(timed(book) for _ in range(30))
    verify(paths, baseline, expected)
    snap = folder / "backup"
    backup_ms = timed(lambda: backup(paths, snap))
    copies = [snap / p.name for p in paths]
    verify(copies, baseline, expected)
    # 현행 작업 DB 전체 복사 후 CHANGE_HISTORY만 제거하는 경로의 전파 여부
    probe = folder / "copy.db"
    shutil.copyfile(copies[0], probe)
    with closing(connect(probe, True)) as db:
        with db:
            db.execute("DELETE FROM CHANGE_HISTORY")
        db.execute("VACUUM")
        present = bool(TABLES & names(db))
        assert present == (mode == "A")
        if present:
            assert digest(db, TABLES) == expected
    assert (MARK.encode() in probe.read_bytes()) == present
    # 보호 실험: 원본의 번역 테이블 존재 시 복사 전 거부
    probe.unlink()
    try:
        guarded_copy(paths[0], probe)
    except PermissionError as exc:
        assert str(exc) == "개인 번역 포함" and present and not probe.exists()
    else:
        assert not present and MARK.encode() not in probe.read_bytes()
        probe.unlink()
    # 백업 후 다른 시점의 연구 파일은 격리본의 user_version으로 표시한다.
    with closing(connect(paths[0], True)) as db:
        db.execute("PRAGMA user_version=72")
    with closing(connect(target, True)) as db:
        with db:
            db.execute("UPDATE translation_draft SET payload='최신 초안' WHERE unit=0")
    current = describe(paths)
    # 기존 단일 파일 방식으로 과거 사본을 덮으면 A는 번역이 사라지고 B는 시점이 섞인다.
    legacy = folder / "legacy.db"
    shutil.copyfile(paths[0], legacy)
    shutil.copyfile(base, legacy)
    with closing(connect(legacy)) as db:
        assert not (TABLES & names(db))
        assert db.execute("pragma user_version").fetchone() == (0,)
    if mode == "B":
        with closing(connect(target)) as db:
            assert db.execute("SELECT payload FROM translation_draft WHERE unit=0").fetchone() == ("최신 초안",)
    legacy.unlink()
    bad = folder / "bad"
    bad.mkdir()
    damaged = [bad / p.name for p in paths]
    for fault in ["old", "partial", "future", "truncated", "mixed", "missing"]:
        for f, dest in zip(copies, damaged):
            shutil.copyfile(f, dest)
        if fault == "old":
            shutil.copyfile(base, damaged[0])
            if mode == "B":
                damaged[-1].unlink()
        if fault in ("partial", "future"):
            with closing(connect(damaged[-1], True)) as db:
                with db:
                    db.execute("DROP TABLE translation_evidence" if fault == "partial"
                               else "UPDATE translation_meta SET version=2")
        if fault == "truncated":
            with damaged[-1].open("r+b") as f:
                f.truncate(2048)
        if fault == "mixed":
            shutil.copyfile(paths[0], damaged[0])
        if fault == "missing":
            damaged[-1].unlink()
        manifest = describe(copies) if fault in ("mixed", "missing") else describe(
            [f for f in damaged if f.exists()])
        (bad / "manifest.json").write_text(json.dumps(manifest))
        try:
            restore(paths, bad)
        except (ValueError, FileNotFoundError, sqlite3.DatabaseError):
            assert describe(paths) == current
        else:
            raise AssertionError(fault)
    try:
        restore(paths, snap)
    except PermissionError as exc:
        assert str(exc) == "현재 자료와 다름" and describe(paths) == current
    else:
        raise AssertionError("명시적 교체 동의 누락")
    try:
        restore(paths, snap, "error", allow_replace=True)
    except OSError as exc:
        assert "실패 주입" in str(exc) and describe(paths) == current
    else:
        raise AssertionError("교체 실패")
    child = subprocess.run([sys.executable, "-B", __file__, str(folder)])
    assert child.returncode == 72 and (folder / "pending").exists()
    assert sha(paths[0]) == sha(copies[0])
    if mode == "B":
        assert sha(target) == current[target.name]
    recover(paths)
    assert describe(paths) == current
    retained = folder / "retained"
    retained.mkdir()
    for p in paths:
        shutil.copyfile(p, retained / p.name)
    restore_ms = timed(lambda: restore(paths, snap, allow_replace=True))
    assert describe([retained / p.name for p in paths]) == current
    verify(paths, baseline, expected)
    assert describe(paths) == describe(copies)
    print(parent.name, mode, "save/reopen/book/backup/restore ms",
          *(round(v, 3) for v in (save_ms, reopen_ms, book_ms, backup_ms, restore_ms)),
          "bytes", sum(p.stat().st_size for p in copies), "marker", present,
          "digest", expected[:12], flush=True)
    return expected


def main():
    if not __debug__:
        raise RuntimeError("assert 활성화 필요")
    LAB.mkdir(parents=True, exist_ok=True)
    if not LAB.resolve().is_relative_to(ROOT):
        raise RuntimeError("격리 경로 확인")
    if len(sys.argv) > 1:
        folder = Path(sys.argv[1]).resolve()
        assert folder.is_relative_to(LAB.resolve()) and folder.name in ("A", "B")
        paths = [folder / "work.db"]
        if folder.name == "B":
            paths.append(folder / "translation.db")
        restore(paths, folder / "backup", "exit", allow_replace=True)
        raise AssertionError("중단 실패")
    run = Path(tempfile.mkdtemp(dir=LAB))
    print(run, flush=True)
    results = set()
    for case, source in [("work", ROOT / "data/reshet_work.db"),
                         ("approval", ROOT / "build/r66/data/approval.db")]:
        parent = run / case
        parent.mkdir()
        base = parent / "base.db"
        assert not list(source.parent.glob(source.name + "-*"))
        before = sha(source)
        shutil.copyfile(source, base)
        assert sha(base) == before and not list(source.parent.glob(source.name + "-*"))
        with closing(connect(base)) as db:
            tables = names(db)
            assert not tables & TABLES
            if case == "approval":
                assert db.execute("SELECT count(*) FROM RESEARCH_DECISION").fetchone() == (4451,)
            baseline = tables, digest(db, tables)
        for mode in ("AB" if case == "work" else "BA"):
            results.add(trial(base, mode, parent, baseline))
        assert sha(source) == before
    assert len(results) == 1
    print("PASS")


if __name__ == "__main__":
    main()
