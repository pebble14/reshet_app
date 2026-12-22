"""2026-12-21 인수본의 승인 이력을 신규 시험 사본에만 이전한다."""

import argparse
from collections import Counter, defaultdict
from contextlib import closing
from datetime import datetime, timezone
import hashlib
import json
from pathlib import Path
import shutil
import sqlite3
import subprocess
import uuid

import semantic_progress_report as progress

ROOT = Path(__file__).resolve().parents[2]
MANIFESTS = ROOT / "tool/data_provenance/manifests"
LEDGER = "tool/data_provenance/manifests/semantic_research_dispositions.json"
BASE = "877f49b37a5fd7b9c224bf1119239445acb0a5ed"
DB_SHA = "d15767adbd6fa755b383e2821f7146246b6e213d0b297958558e37966bb282a8"
PROGRESS_SHA = "a6368544fb59b3f8d2f985b69eaa5ffd96652fc43bc08c6ea4a4604919781099"
SCHEMA = Path(__file__).with_name("research_approval_schema.sql")
TABLES = ("RESEARCH_SOURCE", "RESEARCH_SUBJECT", "RESEARCH_DECISION",
          "RESEARCH_MEANING_SNAPSHOT", "RESEARCH_RELATION_SNAPSHOT")
REL_FIELDS = ("category_code", "relation_type", "status_code", "note",
              "source", "description", "relation_group_id")


def check(ok, message):
    if not ok:
        raise ValueError(message)


def sha(path):
    with path.open("rb") as f:
        return hashlib.file_digest(f, "sha256").hexdigest()


def encode(value):
    return json.dumps(value, sort_keys=True, ensure_ascii=False, separators=(",", ":"))


def key(name):
    return str(uuid.uuid5(uuid.NAMESPACE_URL, "reshet:approval:" + name))


def read_only(path):
    check(not list(path.parent.glob(path.name + "-*")), "DB 보조 파일 발견")
    return progress.evidence._open_sqlite_read_only(path)[0]


def git(*args):
    return subprocess.check_output(["git", *args], cwd=ROOT)


def hold_changes():
    """첫 부모 경로에서 원장 전체를 비교한다. 커밋 시각은 판단 시각이 아니다."""
    revisions = git("log", "--first-parent", "--reverse", "--format=%H",
                    BASE, "--", LEDGER).decode().splitlines()
    before = {}
    for rev in revisions:
        raw = git("show", rev + ":" + LEDGER)
        entries = json.loads(raw)["entries"]
        after = {row["strong_number"]: row for row in entries}
        check(len(after) == len(entries), "보류 원장 중복")
        for strong in sorted(before.keys() | after.keys()):
            if before.get(strong) != after.get(strong):
                yield (rev, hashlib.sha256(raw).hexdigest(), strong,
                       before.get(strong), after.get(strong))
        before = after
    check(not before and len(revisions) == 13, "보류 이력 범위 불일치")


def load_inputs(package):
    db = package / "database/reshet_work.db"
    report = package / "research_progress/semantic_progress.json"
    check(sha(db) == DB_SHA and sha(report) == PROGRESS_SHA, "인수본 해시 불일치")
    check(not list(db.parent.glob(db.name + "-*")), "정지된 인수 사본 필요")
    expected = json.loads(report.read_bytes())
    snapshot, inputs = progress.collect_progress_snapshot(work_db=db, allow_fetch=False)
    for field in expected.keys() - {"source_fingerprints", "snapshot_identity"}:
        check(snapshot[field] == expected[field], f"진행표 불일치: {field}")
    field = "approved_content_manifests"
    actual = snapshot["source_fingerprints"]
    original = expected["source_fingerprints"]
    check(all(actual[k] == v for k, v in original.items() if k != field), "근거 불일치")
    names = {x["path"] for x in actual[field]}
    check(names == {x["path"] for x in original[field]} and len(names) == 253,
          "승인 manifest 집합 불일치")
    manifests = {}
    for entry in original[field]:
        name = entry["path"]
        raw = (MANIFESTS / name).read_bytes()
        if hashlib.sha256(raw).hexdigest() != entry["sha256"]:
            raw = raw.replace(b"\r\n", b"\n")
        check(hashlib.sha256(raw).hexdigest() == entry["sha256"], name)
        manifests[name] = (json.loads(raw), entry["sha256"])
    return db, snapshot["rows"], manifests, inputs


def source_documents():
    docs = ROOT / "docs/semantic_decisions"
    return {f.name: f.read_text(encoding="utf-8-sig") for f in docs.glob("*.md")
            if f.name != "README.md"}


def meaning(rows):
    return tuple((r["seq"], r["meaning"]) for r in rows)


class History:
    """현재 UUID로 방향을 맞춘 뒤, 취소되지 않은 변경 전후 값으로만 연결한다."""

    def __init__(self, db):
        self.words = dict(db.execute("SELECT id, 스트롱넘버 FROM WORD_TABLE"))
        self.legacy = defaultdict(list)
        for old, current in db.execute("SELECT legacy_word_id, word_uuid "
                                       "FROM LEGACY_WORD_ID_MAP WHERE was_live=1"):
            self.legacy[old].append(current)
        self.changes = defaultdict(list)
        for row in db.execute("SELECT * FROM CHANGE_HISTORY WHERE undone_at IS NULL"):
            before, after = [json.loads(row[k]) if row[k] else None
                             for k in ("before_json", "after_json")]
            if row["entity_type"] == "word" and row["action_type"] == "update":
                for scope, field in (("meaning", "_normalized_meaning_rows"), ("word_note", "비고")):
                    if field not in before or field not in after:
                        continue
                    values = (before[field], after[field])
                    if scope == "meaning":
                        values = tuple(map(meaning, values))
                    self.changes[scope, row["entity_id"], *values].append(row)
            elif row["entity_type"] == "relation":
                # 과거 호환 이력 중 완전한 스냅샷만 후보로 쓴다.
                if any(r is not None and not set(REL_FIELDS).issubset(r)
                       for r in (before, after)):
                    continue
                pair = tuple(self.relation(r, historical=True) if r else None
                             for r in (before, after))
                self.changes["relation", row["action_type"], *pair].append(row)

    def resolve(self, value):
        if value in self.words:
            return value
        matches = self.legacy[value]
        check(len(matches) == 1 and matches[0] in self.words, f"UUID 대응 실패: {value}")
        return matches[0]

    def relation(self, row, historical=False):
        a, b = row["word_id_1"], row["word_id_2"]
        if not historical:
            a, b = self.resolve(a), self.resolve(b)
        direction = row["direction_code"]
        if a > b:
            a, b = b, a
            direction = {"w1_to_w2": "w2_to_w1", "w2_to_w1": "w1_to_w2"}.get(
                direction, direction)
        return (a, b, direction, *(row[k] for k in REL_FIELDS))

    def match(self, signature, relation_id=None):
        matches = [r for r in self.changes[signature]
                   if relation_id is None or str(relation_id) == r["entity_id"]]
        check(len(matches) == 1, f"변경 이력 연결 실패: {signature[:2]} {relation_id}")
        return matches[0]


def build_rows(db, rows, manifests):
    history = History(db)
    approved = {r["strong"]: r["approval_authority"] for r in rows
                if r["semantic_status"] == "explicit_approved"}
    check(len(approved) == 1510 and all(len(x) == 1 for x in approved.values()),
          "현재 승인 범위 오류")
    docs = source_documents()
    receipts = {sha(f) for f in (ROOT / "data/backups/approved_content_batch").rglob("*.json")
                if f.stat().st_size < 2_000_000}
    now = datetime.now(timezone.utc).isoformat()
    sources, subjects, decisions, meanings, relations = [], {}, [], [], []
    chains = {}
    superseded = set()
    events = set()
    queue = []

    def record(scope, target, source, action, operation, item, change=None, *,
               values=(), note=None, relation=None, reason=None, reopen=None):
        if scope == "relation":
            left, right = relation[:2]
            subject = f"relation:{target}:{left}:{right}"
            identity = (None, None, target, left, right)
        else:
            subject = f"{scope}:{target}"
            identity = (target, history.words[target], None, None, None)
        sid = key(subject)
        subjects.setdefault(sid, (sid, scope, subject, *identity, now))
        revision, previous = chains.get(sid, (0, None))
        event = key(subject + ":" + source + ":" + operation)
        decisions.append((event, sid, revision + 1, action, previous, source, source,
                          change["group_id"] if change else None,
                          change["id"] if change else None, reason, reopen, note,
                          None, now, operation, encode(item)))
        chains[sid] = revision + 1, event
        meanings.extend((event, seq, value) for seq, value in values)
        if relation:
            relations.append((event, target, *relation, int(action != "approve_deletion")))

    for name, (batch, digest) in manifests.items():
        batch_id = batch["batch_id"]
        source = key(batch_id)
        provenance = batch["provenance"]
        refs = {k: v for k, v in docs.items() if name in v}
        check(refs, f"결정 문서 없음: {name}")
        doc_hash = provenance["document_sha256"]
        level = "original_hash_matched" if doc_hash in receipts else "manifest_verified"
        sources.append((source, "batch", batch_id, name, digest, provenance["document_id"],
                        doc_hash, encode(sorted(refs)), level, batch_id, now,
                        encode({"batch": batch, "documents": refs})))
        for old in batch.get("supersedes", []):
            superseded.add((old["strong_number"], old["batch_id"]))
        for op in ("meaning_replacements", "meaning_approvals", "word_note_replacements"):
            for item in batch.get(op, []):
                word = history.resolve(item["word_id"])
                strong = history.words[word]
                if op == "word_note_replacements":
                    change = history.match(("word_note", word, item["before"], item["after"]))
                    queue.append((change["id"], "word_note", word, source, "approve",
                                  op, item, change, {"note": item["after"]}))
                    continue
                values = meaning(item.get("meanings", item.get("after")))
                change = None
                if op == "meaning_replacements":
                    change = history.match(("meaning", word, meaning(item["before"]), values))
                check(strong in approved and (strong, batch_id) not in events, name)
                events.add((strong, batch_id))
                # 동일 값을 유지한 승인은 CHANGE_HISTORY가 없어도 유효하다.
                order = 1 if name in approved[strong] else 0
                queue.append((order, "meaning", word, source, "approve", op, item,
                              change, {"values": values}))
        for op, action in (("relation_creates", "create"), ("relation_replacements", "update"),
                           ("relation_deletions", "delete")):
            for item in batch.get(op, []):
                before = history.relation({**item, **item["before"]}) if action != "create" else None
                after = history.relation({**item, **item.get("after", {})}) if action != "delete" else None
                change = history.match(("relation", action, before, after), item.get("relation_id"))
                rid = int(change["entity_id"])
                decision = "approve_deletion" if action == "delete" else "approve"
                queue.append((change["id"], "relation", rid, source, decision, op, item,
                              change, {"relation": after or before, "reason": item.get("reason")}))

    active = {(s, manifests[names[0]][0]["batch_id"]) for s, names in approved.items()}
    check(len(events) == 1536 and len(superseded) == 26 and events - superseded == active,
          "대체 승인 연결 불일치")
    # 이 인수본의 과거 보류 10개는 모두 해제 후 단 한 번 승인되었다.
    ledger = {}
    for rev, digest, strong, old, new in hold_changes():
        matches = [w for w, s in history.words.items() if s == strong]
        check(len(matches) == 1 and strong in approved and
              not any(s == strong for s, _ in superseded), f"보류 순서 확인 필요: {strong}")
        source = key("ledger:" + rev)
        ledger.setdefault(rev, (source, "hold_ledger", None, LEDGER, digest, rev, None,
                                None, "git_verified", "ledger:" + rev, now,
                                encode({"commit": rev, "ledger": LEDGER})))
        record("meaning", matches[0], source, "hold" if new else "release_hold",
               "hold_update" if old and new else "hold" if new else "release_hold",
               {"before": old, "after": new}, reason=new["reason"] if new else None,
               reopen=new["reopen_condition"] if new else None)
    sources.extend(ledger.values())
    for _, scope, target, source, action, op, item, change, extra in sorted(queue, key=lambda e: e[0]):
        record(scope, target, source, action, op, item, change, **extra)
    return dict(zip(TABLES, (sources, list(subjects.values()), decisions, meanings, relations)))


def verify(original, db, data, rows):
    check(db.execute("PRAGMA integrity_check").fetchall()[0][0] == "ok", "무결성")
    check(not db.execute("PRAGMA foreign_key_check").fetchall(), "외래키")
    sql = "SELECT name, sql FROM sqlite_master WHERE type='table'"
    old, new = dict(original.execute(sql)), dict(db.execute(sql))
    check(new == {**old, **{t: new[t] for t in TABLES}}, "스키마 변경 범위")
    for name in old:
        query = f'SELECT * FROM "{name}" ORDER BY rowid'
        check(list(map(tuple, original.execute(query))) == list(map(tuple, db.execute(query))),
              f"원래 행 변경: {name}")
    for name, expected in data.items():
        check(list(map(tuple, db.execute(f"SELECT * FROM {name} ORDER BY rowid"))) == expected,
              f"이전 기록 불일치: {name}")

    latest = """
        SELECT s.*, d.id AS event, d.decision_type, d.note_snapshot, src.manifest_name
        FROM RESEARCH_SUBJECT s JOIN RESEARCH_DECISION d ON d.subject_id=s.id
        JOIN RESEARCH_SOURCE src ON src.id=d.source_id
        WHERE NOT EXISTS (SELECT 1 FROM RESEARCH_DECISION n WHERE n.previous_decision_id=d.id)
    """
    current = list(db.execute(latest))
    approved = {r["strong"]: r for r in rows if r["semantic_status"] == "explicit_approved"}
    check(Counter(r["subject_type"] for r in current) ==
          {"meaning": 1510, "word_note": 1410, "relation": 1479}, "대상 수")
    words = {r["id"]: r for r in db.execute("SELECT id, 스트롱넘버, 비고 FROM WORD_TABLE")}
    relations = {r["id"]: r for r in db.execute("SELECT * FROM WORD_RELATION")}
    seen = set()
    values = live = deleted = 0
    for r in current:
        if r["subject_type"] == "relation":
            snap = db.execute("SELECT * FROM RESEARCH_RELATION_SNAPSHOT WHERE decision_id=?",
                              (r["event"],)).fetchone()
            rid = r["relation_id"]
            check(snap["relation_id"] == rid, "관계 식별자")
            if r["decision_type"] == "approve_deletion":
                check(not snap["relation_exists"] and rid not in relations, f"삭제: {rid}")
                deleted += 1
            else:
                fields = ("word_id_1", "word_id_2", "direction_code", *REL_FIELDS)
                check(snap["relation_exists"] and r["decision_type"] == "approve" and
                      all(snap[k] == relations[rid][k] for k in fields), f"관계: {rid}")
                live += 1
            continue
        strong, wid = r["strong_number"], r["word_id"]
        check(r["decision_type"] == "approve" and words[wid]["스트롱넘버"] == strong, strong)
        if r["subject_type"] == "word_note":
            check(words[wid]["비고"] == r["note_snapshot"], f"비고: {strong}")
            continue
        seen.add(strong)
        snap = meaning(db.execute("SELECT seq, meaning FROM RESEARCH_MEANING_SNAPSHOT "
                                  "WHERE decision_id=? ORDER BY seq", (r["event"],)))
        actual = meaning(db.execute("SELECT seq, meaning FROM word_meaning_set "
                                    "WHERE word_id=? ORDER BY seq", (wid,)))
        check(snap == actual and [v for _, v in actual] == approved[strong]["current_meanings"]
              and [r["manifest_name"]] == approved[strong]["approval_authority"], strong)
        values += len(snap)
    check(seen == set(approved) and (values, live, deleted) == (1839, 1460, 19),
          "승인 대상 또는 내용 불일치")
    counts = dict(db.execute("SELECT operation, count(*) FROM RESEARCH_DECISION GROUP BY operation"))
    check(counts == dict(meaning_replacements=1412, meaning_approvals=124,
                         word_note_replacements=1412, relation_creates=1247,
                         relation_replacements=216, relation_deletions=19,
                         hold=10, hold_update=1, release_hold=10), "이력 수")
    return counts


def import_copy(package, output):
    package, output = package.resolve(), output.resolve()
    check(output.parent.is_dir() and not output.exists(), "존재하지 않는 새 시험 폴더 필요")
    check(not output.is_relative_to(package) and not output.is_relative_to(ROOT),
          "인수본 및 저장소 외부에만 출력 가능")
    source, rows, manifests, inputs = load_inputs(package)
    with closing(read_only(source)) as original:
        check(not original.execute("PRAGMA foreign_key_check").fetchall(), "원본 외래키")
        data = build_rows(original, rows, manifests)
        output.mkdir()
        stage = output / "incomplete.sqlite"
        result = output / "research_trial.db"
        with source.open("rb") as src, stage.open("xb") as dst:
            shutil.copyfileobj(src, dst)
        check(sha(stage) == DB_SHA, "복사 검증 실패")
        with closing(sqlite3.connect(stage, isolation_level=None)) as db:
            db.row_factory = sqlite3.Row
            db.execute("PRAGMA foreign_keys=ON")
            db.executescript("BEGIN IMMEDIATE;\n" + SCHEMA.read_text(encoding="utf-8"))
            for table, records in data.items():
                marks = ",".join("?" for _ in records[0])
                db.executemany(f"INSERT INTO {table} VALUES ({marks})", records)
            verify(original, db, data, rows)
            db.commit()
        with closing(read_only(stage)) as reopened:
            counts = verify(original, reopened, data, rows)
        progress._assert_inputs_unchanged(inputs)
        check(sha(source) == DB_SHA and not result.exists(), "원본 또는 출력 경로 변경")
        stage.rename(result)
    print(encode({"operations": counts, "rows": {k: len(v) for k, v in data.items()},
                  "source_sha256": DB_SHA, "trial_sha256": sha(result),
                  "verified_original_tables": 14, "approved": 1510, "result": str(result)}))


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--package", type=Path, required=True)
    parser.add_argument("--new-trial-dir", type=Path, required=True)
    args = parser.parse_args()
    import_copy(args.package, args.new_trial_dir)
