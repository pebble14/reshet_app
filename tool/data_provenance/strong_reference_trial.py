"""Strong 참조 모의 집계. 쓰기 대상은 매번 새로 만든 시험 사본뿐이다."""
import argparse
from collections import Counter, defaultdict
from contextlib import closing
import csv
import hashlib
import json
from pathlib import Path
import re
import sqlite3
import subprocess
import tempfile
from uuid import UUID

import build_strong_reader as reader
import semantic_progress_report as progress

ROOT = reader.HERE.parents[1]
WORK = ROOT / "data/reshet_work.db"
CSV = ROOT.parent / "reshet_research_output/semantic_progress/semantic_progress.csv"
TYPE = ("strong_reference", "unspecified", "Strong 원자료 참조",
        "Strong 원자료의 참조를 바탕으로 한 연구 전 탐색용 연결", 2)
APPROVED = "explicit_approved"
RULE = "strong-reference-trial-v1"


def digest(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()


def stable():
    if not WORK.is_file() or list(WORK.parent.glob(WORK.name + "-*")):
        raise ValueError("작업 DB 누락 또는 SQLite 사이드카 존재")


def authority(protected):
    e = progress.evidence
    manifests = e.discover_approved_content_manifests(work_db=WORK)
    paths = [WORK, ROOT / "data/reshet_seed.db", e.DEFAULT_SOURCE_ONLY_MANIFEST,
             e.DEFAULT_SEMANTIC_RESEARCH_DISPOSITIONS, e.DEFAULT_STRONG_MANIFEST,
             Path(__file__), *manifests,
             *(reader.HERE / ".source_cache" / pin[0] for pin in reader.PINS.values())]
    if CSV.exists():
        paths.append(CSV)
    hashes = {p: digest(p) for p in paths}
    gate = e.load_completion_gate_authority(manifests, e.DEFAULT_SOURCE_ONLY_MANIFEST,
                                            work_db=WORK)
    holds = {r["strong_number"]: r for r in e.load_semantic_research_dispositions(
        e.DEFAULT_SEMANTIC_RESEARCH_DISPOSITIONS)}
    projections, anomalies, _ = progress.load_work_database(WORK)
    if anomalies:
        raise ValueError(f"비정규 Strong 번호 {len(anomalies)}건")
    states = {}
    for code, rows in projections.items():
        if len(rows) != 1:
            states[code] = "ambiguous"
            continue
        check = e.completion_gate_state_from_authority(code, rows, gate)
        status = progress.research_batch.semantic_status_from_authority(
            code, check, holds.get(code))
        if check["state"] not in (APPROVED, "unclassified", "legacy_hanja_candidate"):
            status = "unresolved"
        if code in gate.approved_by_strong and status != APPROVED:
            status = "approval_mismatch"
        states[code] = status
    if protected - states.keys():
        raise ValueError("보호 번호 확인 필요")
    comparison = Counter()
    if CSV in hashes:
        with CSV.open(encoding="utf-8-sig", newline="") as f:
            for row in csv.DictReader(f):
                comparison[row["semantic_status"] + " -> " +
                           states.get(row["strong"], "missing")] += 1
    for code in protected:
        states[code] = "protected"
    return states, hashes, comparison, len(manifests)


# @는 구조화된 참조 한 개다. 첫 구절이 명확할 때만 방향을 제안한다.
QUAL = r"(?:(?:probably|perhaps|apparently|possibly) )?"
FORM = r"(?:feminine|plural|dual|masculine|(?:feminine )?(?:passive |active )?participle)"
FROM = (r"(?:\(aramaic\),? )?" + QUAL +
        r"(?:(?:(?:patronymically|patrial|patronymic|feminine|a denominative|"
        r"by reduplication|intensive|contracted|\(shortened\)) )?from|"
        + FORM + r" of) ")
ORIGIN = QUAL + r"of (?:hebrew|chaldee) origin \(" + QUAL
ELEMENT = r"(?:(?:the )?" + FORM + r" of |a plural from )?@"


def directions(section, template):
    s = " ".join(template.lower().split())
    if section == "strongs_derivation":
        m = re.fullmatch(ORIGIN + r"(@(?: and @)*)\)[;,.]?", s)
        return set(range(m[1].count("@"))) if m else set()
    if section != "source" or re.search(r";\s*or [^;@]*\bfrom @", s):
        return set()
    result = set()
    offset = 0
    depth = 0
    for clause in s.split(";"):
        clause = clause.strip().rstrip(",.")
        start = offset
        offset += clause.count("@")
        before = depth
        depth += clause.count("(") - clause.count(")")
        if before or depth or not clause or re.search(r"\b(?:or|either)\b", clause):
            continue
        # 독립 절의 denominative from과 괄호로 묶인 from을 함께 인식한다.
        denom = re.search(r"\bdenominative(?:ly)? \(?from @\)?(?=$|[ ,])", clause)
        if denom and not re.search(r"\b(?:compare|see|not)\b", clause[:denom.start()]):
            result.add(start + clause[:denom.start()].count("@"))
            continue
        m = re.match(FROM + "(" + ELEMENT + "(?: and " + ELEMENT + ")*)", clause)
        if not m:
            continue
        tail = clause[m.end():]
        if tail and not re.fullmatch(
                r",? (?:\(compare [^()]+\)|\(see [^()]+\)|compare .+|"
                r"(?:in|through|with|as|by|and) .+|\([^@()]+\))", tail):
            continue
        result.update(range(start, start + m[1].count("@")))
    return result


def references():
    assets = reader.build()
    if assets != {p.name: p.read_bytes().replace(b"\r\n", b"\n")
                  for p in reader.OUT.glob("*.json")}:
        raise ValueError("앱 원자료 자산 불일치")
    for prefix, pin in reader.PINS.items():
        data = (reader.HERE / ".source_cache" / pin[0]).read_bytes()
        if hashlib.sha256(data).hexdigest() != pin[-1]:
            raise ValueError(pin[0])
        for entry in reader.ET.fromstring(data).findall(".//{*}entry"):
            raw = entry.attrib["id"][1:] if prefix == "H" else entry.attrib["strongs"]
            owner = f"{prefix}{int(raw):04}"
            for index, node in enumerate(entry, 1):
                section = node.tag.split("}")[-1]
                parts = list(reader.pieces(node))
                refs = [p for p in parts if isinstance(p, list)]
                if not any(p[1].startswith("H") for p in refs):
                    continue
                body = "".join(p if isinstance(p, str) else p[0] for p in parts)
                template = "".join(p if isinstance(p, str) else "@" for p in parts)
                arrows = directions(section, template)
                for i, (display, code) in enumerate(refs):
                    if code.startswith("H"):
                        yield dict(owner=owner, target=f"H{int(code[1:]):04}",
                                   section=section, child=index, occurrence=i+1,
                                   display=display, body=body, arrow=i in arrows)


def plan(db, refs, states):
    words = defaultdict(list)
    for uid, code, lang, tag in db.execute(
            'SELECT id,"스트롱넘버","언어",language_tag FROM WORD_TABLE'):
        if code:
            words[code].append((uid, tag or lang))
    existing = set(db.execute("SELECT word_id_1,word_id_2 FROM WORD_RELATION"))
    connected = {uid for pair in existing for uid in pair}
    isolated = {rows[0][0]: rows[0][1] for k, rows in words.items()
                if k.startswith("H") and len(rows) == 1 and states.get(k) == "unapproved"
                and rows[0][0] not in connected}
    groups = defaultdict(list)
    rejected = []
    counts = Counter()
    for ref in refs:
        a, b = ref["owner"], ref["target"]
        kind = a[0] + b[0]
        counts[kind] += 1
        reason = None
        if kind == "GG":
            continue
        if a == b:
            reason = "self"
        elif not words[a] or not words[b]:
            reason = "missing"
        elif len(words[a]) != 1 or len(words[b]) != 1:
            reason = "ambiguous"
        else:
            x, y = words[a][0][0], words[b][0][0]
            pair = tuple(sorted((x, y)))
            if x == y or not all(valid_uuid(u) for u in pair):
                reason = "uuid"
            elif pair in existing:
                reason = "existing"
            elif any(states.get(k) not in ("unapproved", APPROVED) for k in (a, b)):
                reason = "protected_or_unknown"
            elif kind in ("HH", "GH"):
                groups[kind, pair].append(dict(ref, owner_id=x, target_id=y,
                    owner_status=states[a], target_status=states[b]))
                continue
            else:
                raise ValueError(kind)
        rejected.append(dict(ref, reason=reason, owner_status=states.get(a),
                             target_status=states.get(b)))
    hh, gh = [], []
    for (kind, pair), evidence in sorted(groups.items()):
        usable = [r for r in evidence if r["owner_status"] == "unapproved"]
        if kind == "HH" and not usable:
            rejected.extend(dict(r, reason="approved_owner") for r in evidence)
            continue
        # G–H는 승인된 G도 검토 대상으로만 보고한다.
        proposal = merge(pair, evidence, usable if kind == "HH" else evidence)
        (hh if kind == "HH" else gh).append(proposal)
    newly = {u for item in hh for u in item["pair"] if u in isolated}
    summary = dict(raw=counts, excluded=Counter(r["owner"][0]+"H."+r["reason"]
                                               for r in rejected),
                   conflict_check_only=sum(r["owner_status"] == APPROVED
                                           for p in hh for r in p["refs"]),
                   unusual_display=[(r["owner"], r["target"], r["display"])
                                    for p in hh+gh for r in p["refs"]
                                    if r["display"].lstrip("0") != r["target"][1:].lstrip("0")],
                   hh=len(hh), gh_review=len(gh),
                   gh_approved=sum(r["refs"][0]["owner_status"] == APPROVED for r in gh),
                   directions=Counter(p["direction_code"] for p in hh),
                   conflicts=sum(p["conflict"] for p in hh),
                   isolated=len(isolated), connected=len(newly),
                   languages=Counter(isolated[u] for u in newly))
    return dict(summary=summary, hh=hh, gh_review=gh, excluded=rejected)


def valid_uuid(uid):
    try:
        parsed = UUID(uid)
        return parsed.version == 4 and str(parsed) == uid
    except (ValueError, TypeError, AttributeError):
        return False


def merge(pair, evidence, usable):
    origins = {r["target_id"] for r in usable if r["arrow"]}
    conflict = bool(origins) and len({r["target_id"] for r in evidence if r["arrow"]}) > 1
    direction = "unknown"
    if origins and not conflict:
        direction = "w1_to_w2" if pair[0] in origins else "w2_to_w1"
    sources = dict.fromkeys(f"Strong {r['owner']} ({r['target']} 참조)" for r in usable)
    bodies = dict.fromkeys((r["owner"], r["body"]) for r in usable)
    description = (next(iter(bodies))[1] if len(bodies) == 1 else
                   "\n\n".join(f"[{k}] {body}" for k, body in bodies))
    return dict(pair=pair, refs=evidence, direction_code=direction, conflict=conflict,
                source="\n".join(sources), description=description)


def insert_trial(db, items, *, check_start=None, check_end=None):
    ids = []
    db.execute("PRAGMA foreign_keys=ON")
    with db:
        db.execute("BEGIN IMMEDIATE")
        if check_start is not None:
            check_start()
        current = db.execute("SELECT * FROM RELATION_TYPE WHERE code=?", TYPE[:1]).fetchone()
        if not current:
            db.execute("INSERT INTO RELATION_TYPE VALUES(?,?,?,?,?)", TYPE)
        elif tuple(current) != TYPE:
            raise ValueError("관계 유형 불일치")
        for item in items:
            a, b = item["pair"]
            codes = dict(db.execute(
                'SELECT id,"스트롱넘버" FROM WORD_TABLE WHERE id IN (?,?)', (a, b)))
            if (a >= b or len(codes) != 2 or
                    not all(re.fullmatch(r"H[0-9]{4}", k or "") for k in codes.values()) or
                    not item["refs"] or any(
                        {r["owner_id"], r["target_id"]} != {a, b} or
                        codes[r["owner_id"]] != r["owner"] or codes[r["target_id"]] != r["target"]
                        for r in item["refs"])):
                raise ValueError("H–H 대응 실패")
            if db.execute("SELECT 1 FROM WORD_RELATION WHERE word_id_1=? AND word_id_2=?",
                          (a, b)).fetchone():
                raise ValueError("기존 관계 또는 배치 내 중복")
            cursor = db.execute("""
                INSERT INTO WORD_RELATION
                  (word_id_1,word_id_2,category_code,relation_type,status_code,
                   direction_code,source,description,note,relation_group_id)
                VALUES (?,?,'unspecified','strong_reference','unknown',?,?,?,NULL,NULL)
                """, (a, b, item["direction_code"], item["source"], item["description"]))
            ids.append(cursor.lastrowid)
        if db.execute("PRAGMA foreign_key_check").fetchone():
            raise ValueError("외래키 위반")
        if db.execute("PRAGMA integrity_check").fetchall() != [("ok",)]:
            raise ValueError("무결성 오류")
        if check_end is not None:
            check_end(ids)
    return ids


def verify(original, db, ids, items):
    tables = [r[0] for r in original.execute("SELECT name FROM sqlite_master WHERE type='table'")]
    added = set(ids)
    if len(added) != len(items):
        raise ValueError("추가 ID 불일치")
    for table in tables:
        sql = 'SELECT * FROM "' + table.replace('"', '""') + '"'
        before = Counter(original.execute(sql))
        after = Counter(db.execute(sql))
        if table == "WORD_RELATION":
            after = Counter({r: n for r, n in after.items() if r[0] not in added})
        elif table == "RELATION_TYPE" and TYPE not in before:
            del after[TYPE]
        elif table == "sqlite_sequence":
            for counts in (before, after):
                for row in list(counts):
                    if row[0] == "WORD_RELATION":
                        del counts[row]
        if before != after:
            raise ValueError(f"기존 행 변경 {table}")
    rows = []
    for rid, item in zip(ids, items, strict=True):
        cursor = db.execute("SELECT * FROM WORD_RELATION WHERE id=?", (rid,))
        row = dict(zip((f[0] for f in cursor.description), cursor.fetchone(), strict=True))
        if ([row["word_id_1"], row["word_id_2"], row["category_code"], row["relation_type"],
             row["status_code"], row["direction_code"], row["source"], row["description"],
             row["note"], row["relation_group_id"]] !=
                [*item["pair"], TYPE[1], TYPE[0], "unknown", item["direction_code"],
                 item["source"], item["description"], None, None]):
            raise ValueError(f"추가 행 불일치 {rid}")
        rows.append(row)
    return rows


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--trial", action="store_true", help="새 격리 DB 사본에만 시험 삽입")
    parser.add_argument("--limit", type=int, help="소량 사본 시험 건수")
    parser.add_argument("--protect", action="append", default=[], help="진행 중·반영 대기 번호 (반복 가능)")
    args = parser.parse_args()
    if args.limit is not None and (not args.trial or args.limit <= 0):
        parser.error("--limit은 양의 정수이며 --trial 전용입니다.")
    stable()
    states, hashes, comparison, count = authority(set(args.protect))
    refs = list(references())
    stable()
    with closing(sqlite3.connect(WORK.as_uri()+"?mode=ro&immutable=1", uri=True)) as source:
        source.execute("PRAGMA query_only=ON")
        if source.execute("PRAGMA foreign_key_check").fetchone():
            raise ValueError("원본 외래키 위반")
        report = plan(source, refs, states)
        report.update(rule=RULE, pins=reader.PINS, manifests=count,
                      base_commit=subprocess.check_output(["git", "rev-parse", "HEAD"],
                                                          cwd=ROOT, text=True).strip(),
                      hashes={p.name: v for p, v in hashes.items()}, states=states,
                      csv_comparison=comparison, protected=args.protect,
                      research_protection_verified=False, trial_only=True)
        print(count, Counter(states.values()), comparison)
        print(json.dumps(report["summary"], ensure_ascii=False))
        stable()
        progress._assert_inputs_unchanged(hashes)
        if not args.trial:
            return
        root = ROOT / ".dart_tool" / "strong_reference_trials"
        if root.resolve() != root:
            raise ValueError("격리 경로 확인 필요")
        root.mkdir(parents=True, exist_ok=True)
        out = Path(tempfile.mkdtemp(prefix="trial-", dir=root))
        target = out / "reshet_work.db"
        print(out)
        with target.open("xb") as f:
            f.write(WORK.read_bytes())
        if digest(target) != hashes[WORK]:
            raise ValueError("사본 해시 불일치")
        items = report["hh"][:args.limit]
        with closing(sqlite3.connect(target)) as db:
            ids = insert_trial(db, items)
            report["inserted"] = verify(source, db, ids, items)
            repeat = plan(db, refs, states)
            if repeat["hh"] != report["hh"][len(items):] or repeat["gh_review"] != report["gh_review"]:
                raise ValueError("재산출 불일치")
            report["remaining"] = repeat["summary"]
        stable()
        progress._assert_inputs_unchanged(hashes)
        report["trial_sha256"] = digest(target)
        with (out / "report.json").open("x", encoding="utf-8") as f:
            json.dump(report, f, ensure_ascii=False, indent=1)
        print("검증 통과", len(ids), "남은 H–H", repeat["summary"]["hh"], digest(target))


if __name__ == "__main__":
    main()
