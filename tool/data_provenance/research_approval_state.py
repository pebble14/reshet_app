"""앱 판단과 동일한 이력 순서로 현재 상태를 읽는다. 과거 자료에는 쓰지 않는다."""
from __future__ import annotations

from collections import defaultdict
from contextlib import closing
from dataclasses import dataclass
import json
from pathlib import Path
import re
import sqlite3

from research_environment import stable

FIELDS = ("word_id_1", "word_id_2", "direction_code", "category_code",
          "relation_type", "status_code", "note", "source", "description", "relation_group_id")
TABLES = {"RESEARCH_" + s for s in ("SOURCE", "SUBJECT", "DECISION",
                                    "MEANING_SNAPSHOT", "RELATION_SNAPSHOT")}


def strong_key(value):
    key = (value or "").strip().upper()
    match = re.fullmatch(r"([HG])0*([1-9]\d*)", key)
    return f"{key[0]}{int(match[2]):04}" if match else key


def relation_key(row, rid):
    a, b = row["word_id_1"], row["word_id_2"]
    if a >= b:
        raise ValueError("관계 양 끝 순서 오류")
    if rid is not None:
        return f"relation:{rid}:{a}:{b}"
    return "candidate:" + json.dumps([a, b, row["relation_type"], row["direction_code"]],
                                     separators=(",", ":"), ensure_ascii=False)


def effective(events, subject, snapshots, relations):
    stack = []
    previous = None
    kind = subject["subject_type"]
    if not events:
        raise ValueError("빈 판단 이력")
    for rev, row in enumerate(events, 1):
        action, key = row["decision_type"], row["id"]
        if row["revision"] != rev or row["previous_decision_id"] != previous:
            raise ValueError("판단 이력 연결 오류")
        previous = key
        source = row["source_type"]
        allowed = {"approve", "hold", "release_hold", "undo", "revoke"}
        if kind.startswith("relation"):
            allowed.update(("approve_deletion", "reject_relation"))
        if source not in ("direct", "batch", "hold_ledger") or action not in allowed:
            raise ValueError("판단 유형 또는 출처 오류")
        data = json.loads(row["operation_json"])
        if action == "hold" and not (row["reason"] or "").strip():
            raise ValueError("보류 사유 누락")
        if kind.startswith("relation"):
            snap = relations.get(key)
            if snap is None or relation_key(snap, snap["relation_id"]) != subject["subject_key"]:
                raise ValueError("관계 스냅샷 불일치")
            if (snap["word_id_1"], snap["word_id_2"], snap["relation_id"]) != (
                    subject["word_id_1"], subject["word_id_2"], subject["relation_id"]):
                raise ValueError("관계 대상 불일치")
            if source == "direct" and (
                data.get("key") != subject["subject_key"]
                or data.get("value") != {k: snap[k] for k in FIELDS}
                or (action in ("approve_deletion", "reject_relation") and not (row["reason"] or "").strip())
            ):
                raise ValueError("직접 관계 판단 불일치")
        elif kind == "meaning":
            if source == "direct" and data.get("word_id") != subject["word_id"]:
                raise ValueError("직접 의미 판단 대상 오류")
            if action == "approve":
                raw = data.get("meanings", data.get("after"))
                if not raw or snapshots[key] != [(v["seq"], v["meaning"]) for v in raw]:
                    raise ValueError("승인 의미 스냅샷 불일치")
        if action == "undo":
            if not stack or stack.pop()["id"] != data.get("undo_target"):
                raise ValueError("취소 연결 오류")
        else:
            stack.append(row)
    return stack[-1] if stack else None


@dataclass
class Current:
    words: dict
    numbers: dict
    relations: dict
    notes: dict
    events: dict
    previous: dict

    def gate(self, strong):
        ids = self.numbers.get(strong_key(strong), [])
        if len(ids) != 1:
            return {"state": "ambiguous" if ids else "missing", "evidence": []}
        wid = ids[0]
        active = self.events.get("meaning:" + wid)
        state = self.words[wid]
        source = active["manifest_name"] if active else None
        history = self.previous.get("meaning:" + wid, [])
        return {"state": {"approved": "explicit_approved", "pending": "unclassified"}.get(state, state),
                "word_id": wid, "decision_id": active["id"] if active else None,
                "evidence": [source or active["id"]] if active else [],
                "superseded_approval_evidence": [s for s in history if s != source],
                "note_status": self.notes.get(wid, "pending"),
                "source": active["source_type"] if active else None,
                "disposition": {"strong_number": strong, "status": "hold",
                                "reason": active["reason"], "reopen_condition": active["reopen_condition"]}
                                if state == "hold" else None}


def ordered(c, sql):
    values = defaultdict(list)
    for ident, seq, text in c.execute(sql):
        values[ident].append((seq, text))
    return values


def load(path: Path):
    stable(path)
    with closing(sqlite3.connect(path.resolve().as_uri() + "?mode=ro", uri=True)) as c:
        c.row_factory = sqlite3.Row
        c.execute("PRAGMA query_only=ON")
        c.execute("PRAGMA temp_store=MEMORY")
        c.execute("BEGIN")
        tables = {r[0] for r in c.execute("SELECT name FROM sqlite_master WHERE type='table'")}
        if not TABLES.intersection(tables):
            return None  # 구형 대조 자료
        if not TABLES <= tables or c.execute("PRAGMA foreign_key_check").fetchone():
            raise ValueError("불완전한 승인 구조 또는 참조 오류")
        words = {r[0]: (r[1], r[2]) for r in c.execute("SELECT id,스트롱넘버,비고 FROM WORD_TABLE")}
        numbers = defaultdict(list)
        for wid, (num, _) in words.items():
            if num:
                numbers[strong_key(num)].append(wid)
        live = ordered(c, "SELECT word_id,seq,meaning FROM word_meaning_set ORDER BY seq")
        snaps = ordered(c, "SELECT decision_id,seq,meaning FROM RESEARCH_MEANING_SNAPSHOT ORDER BY seq")
        rel_snaps = {r["decision_id"]: r for r in c.execute("SELECT * FROM RESEARCH_RELATION_SNAPSHOT")}
        edges = {relation_key(r, r["id"]): r for r in c.execute("SELECT * FROM WORD_RELATION")}
        history = defaultdict(list)
        for r in c.execute("""SELECT d.*,s.source_type,s.manifest_name FROM RESEARCH_DECISION d
                            LEFT JOIN RESEARCH_SOURCE s ON s.id=d.source_id ORDER BY d.revision"""):
            history[r["subject_id"]].append(r)
        current = Current(dict.fromkeys(words, "pending"), numbers, dict.fromkeys(edges, "pending"), {}, {}, {})
        for subj in c.execute("SELECT * FROM RESEARCH_SUBJECT"):
            key, kind, wid = subj["subject_key"], subj["subject_type"], subj["word_id"]
            chain = history.pop(subj["id"], [])
            item = effective(chain, subj, snaps, rel_snaps)
            current.previous[key] = [e["manifest_name"] for e in chain
                                     if e["decision_type"] == "approve" and e["manifest_name"]]
            action = item["decision_type"] if item else None
            current.events[key] = item
            status = "hold" if action == "hold" else "pending"
            if kind in ("meaning", "word_note"):
                if (wid not in words or key != f"{kind}:{wid}"
                        or strong_key(words[wid][0]) != strong_key(subj["strong_number"])):
                    raise ValueError("판단 대상 UUID 또는 Strong 불일치")
                if action == "approve":
                    same = (snaps[item["id"]] == live[wid] if kind == "meaning"
                            else item["note_snapshot"] == words[wid][1])
                    status = "approved" if same else "review"
                (current.words if kind == "meaning" else current.notes)[wid] = status
            else:
                if key in edges and action == "approve":
                    same = all(edges[key][k] == rel_snaps[item["id"]][k] for k in FIELDS)
                    status = "approved" if same else "review"
                elif key not in edges and subj["relation_id"] is not None:
                    status = "deleted" if action == "approve_deletion" else "absent"
                elif action == "reject_relation":
                    status = "rejected"
                elif key not in edges and status == "pending":
                    status = "candidate"
                current.relations[key] = status
        if history:
            raise ValueError("대상 없는 판단 이력")
    stable(path)
    return current
