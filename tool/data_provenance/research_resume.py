"""읽기 전용 재개 점검. 오래된 진행표나 보고서를 수정하거나 실행하지 않는다."""
import argparse
from collections import Counter
from hashlib import file_digest
import json
from pathlib import Path
import re

from research_environment import CONFIG, local, resolve, stable
from research_approval_state import load, strong_key


def digest(path):
    with path.open("rb") as stream:
        return file_digest(stream, "sha256").hexdigest()


def report_basis(record):
    fingerprints = record.get("source_fingerprints", {})
    value = (record.get("work_db_sha256") or record.get("db") or
             fingerprints.get("work_database", {}).get("sha256") or record.get("work"))
    return value if isinstance(value, str) and re.fullmatch("[a-fA-F0-9]{64}", value) else None


def report_targets(record):
    """보고서에 명시된 양 끝만 연결한다. 단어 승인과 관계 승인을 구별한다."""
    words, pairs, unresolved = {}, [], []
    targets = record.get("targets") or record.get("seeds")
    groups = record.get("groups")

    def word(value):
        if isinstance(value, str) and re.fullmatch(r"[GH]0*[1-9]\d*", value.strip(), re.I):
            return strong_key(value)

    def add(item, group=None):
        key = word(item)
        if key:
            words[key] = None
            return
        if isinstance(item, list) and len(item) == 3 and isinstance(item[0], str):
            label, left, right = item[0], word(item[1]), word(item[2])
            if re.fullmatch(r"GH\d+", label) and left and right and left != right:
                pairs.append({"group": group, "id": label, "left": left, "right": right})
                words[left] = words[right] = None
                return
        unresolved.append(item)

    if isinstance(targets, list) and targets:
        for item in targets:
            add(item)
    elif not targets and isinstance(groups, dict):
        for group, items in groups.items():
            if isinstance(items, list) and items:
                for item in items:
                    add(item, group)
            else:
                unresolved.append(group)
    else:
        unresolved.append(targets)
    seen = {}
    for pair in pairs:
        key = pair["id"]
        ends = (pair["left"], pair["right"])
        if seen.setdefault(key, ends) != ends:
            unresolved.append(key)
    return list(words), pairs, unresolved


def audit(config, previous, reports, held=None):
    db, paths, _ = resolve(config)
    before = digest(db)
    state = load(db)
    if state is None:
        raise ValueError("판단 자료 없음")
    prior = json.loads(previous.read_text(encoding="utf-8-sig"))
    from semantic_progress_report import collect_progress_snapshot
    snapshot, _ = collect_progress_snapshot(work_db=db, cache_dir=paths["cache"])
    if snapshot["work_database"]["sha256_after"] != before:
        raise ValueError("진행표 수집 중 DB 변경")
    inputs = snapshot["source_fingerprints"]
    previous_inputs = prior["source_fingerprints"]
    blocked = set()
    if held:
        records = json.loads(held.read_text(encoding="utf-8-sig"))["files"]
        blocked = {r["path"].removeprefix("research_output/") for r in records
                   if r["status"] == "보류" and r["path"].startswith("research_output/")}
    changes = []
    for row in prior["rows"]:
        current = state.gate(row["strong"])
        was = row["semantic_status"]
        new = current["state"]
        if new in ("unclassified", "missing"):
            new = "unapproved"
        old_event = row.get("completion_gate", {}).get("decision_id")
        if was != new or ("decision_id" in row.get("completion_gate", {})
                          and old_event != current.get("decision_id")):
            changes.append([row["strong"], was, new, old_event, current.get("decision_id")])
    prior_events = prior.get("effective_decisions", {})
    prior_relations = prior.get("current_relations", {})
    prior_notes = prior.get("current_notes", {})
    def diff(old, new):
        return [[k, old.get(k), new.get(k)] for k in sorted(old.keys() | new.keys())
                if old.get(k) != new.get(k)]
    review = []
    reports = local(reports or paths["reports"])
    if not reports.is_dir():
        raise ValueError("보고서 위치를 확인하세요")
    for path in sorted(reports.rglob("00_research_state.json")):
        rel = path.relative_to(reports).as_posix()
        if rel in blocked:
            review.append({"path": rel, "check": "보류"})
            continue
        local(path)
        record = json.loads(path.read_text(encoding="utf-8-sig"))
        basis = report_basis(record)
        targets, pairs, unresolved = report_targets(record)
        statuses = {s: state.gate(s)["state"] for s in targets}
        complete = (bool(targets) and not unresolved
                    and not {"missing", "ambiguous"}.intersection(statuses.values()))
        held_count = sum(p.startswith(path.parent.relative_to(reports).as_posix() + "/")
                         for p in blocked)
        review.append({
            "path": rel, "sha256": digest(path), "revision": record.get("revision"),
            "recorded": record.get("status") or record.get("stopped_reason"),
            "basis": basis, "check": "입력 및 개정 대조 필요" if basis == before and complete and not held_count else "자동 재개 금지",
            "target_status": statuses, "relation_targets": pairs,
            "unresolved_targets": unresolved, "targets_identified": complete,
            "held_in_directory": held_count,
        })
    stable(db)
    if digest(db) != before:
        raise ValueError("대조 중 DB 변경")
    return {
        "work_db_sha256": before, "previous_sha256": digest(previous),
        "previous_db": prior["work_database"]["sha256_after"],
        "previous_inputs": prior["source_fingerprints"],
        "current_inputs": inputs,
        "changed_inputs": sorted(k for k in previous_inputs.keys() | inputs.keys()
                                 if previous_inputs.get(k) != inputs.get(k)),
        "changes": changes,
        "decisions": diff(prior_events, {k: v["id"] if v else None for k, v in state.events.items()})
                     if "effective_decisions" in prior else None,
        "relations": diff(prior_relations, state.relations) if "current_relations" in prior else None,
        "notes": diff(prior_notes, state.notes) if "current_notes" in prior else None,
        "reports": review, "counts": dict(Counter(r["check"] for r in review)),
        "notice": "null은 과거 비교 기준 없음. 보고서 개정·대상·보류 링크를 대조하기 전 자동 재개 금지.",
    }


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--environment", type=Path, default=CONFIG)
    parser.add_argument("--previous", type=Path, required=True)
    parser.add_argument("--reports", type=Path)
    parser.add_argument("--transfer-manifest", type=Path)
    args = parser.parse_args()
    print(json.dumps(audit(args.environment, args.previous, args.reports, args.transfer_manifest),
                     ensure_ascii=False, indent=2))
