"""격리 v3 원문과 원자료에서 재생성하는 오프라인 용례 색인. 사용자 DB는 열지 않는다."""
import gzip
import json
from pathlib import Path
import sqlite3
import re
from tempfile import TemporaryDirectory
import xml.etree.ElementTree as ET

import build_reader as reader
from build_reader import sources, require
import biblical_research_evidence_packet as baseline

ROOT = reader.DEST
NAME = "occurrences.sqlite"
PROFILES = {"TAGNT": {"NA27", "NA28"}, "TAG_SBL": {"SBL"}, "TAG_Byz": {"Byz"}}
SCHEMA = """
PRAGMA foreign_keys=ON;
PRAGMA user_version=1;
CREATE TABLE metadata (key TEXT PRIMARY KEY,value TEXT NOT NULL);
CREATE TABLE source (id INTEGER PRIMARY KEY,path TEXT UNIQUE NOT NULL,sha256 TEXT NOT NULL);
CREATE TABLE occurrence (
 id INTEGER PRIMARY KEY, source INTEGER NOT NULL REFERENCES source,
 ref TEXT NOT NULL, raw_position INTEGER NOT NULL, surface TEXT NOT NULL,
 reading TEXT NOT NULL, simple TEXT, editions TEXT, alternate TEXT,
 UNIQUE(source,ref,raw_position));
CREATE TABLE analysis (
 origin INTEGER NOT NULL REFERENCES occurrence, seq INTEGER NOT NULL,
 raw TEXT NOT NULL, lemma TEXT, morphology TEXT NOT NULL, warning TEXT,
 PRIMARY KEY(origin,seq)) WITHOUT ROWID;
CREATE TABLE location (
 profile TEXT NOT NULL, origin INTEGER NOT NULL REFERENCES occurrence,
 book TEXT NOT NULL, chapter TEXT NOT NULL, verse TEXT NOT NULL, repeat_no INTEGER NOT NULL,
 book_order INTEGER NOT NULL, verse_order INTEGER NOT NULL, token INTEGER,
 alignment TEXT NOT NULL, PRIMARY KEY(profile,origin)) WITHOUT ROWID;
CREATE TABLE hit (
 profile TEXT NOT NULL, strong TEXT NOT NULL, origin INTEGER NOT NULL,
 PRIMARY KEY(profile,strong,origin),
 FOREIGN KEY(profile,origin) REFERENCES location(profile,origin)) WITHOUT ROWID;
"""


def entries(edition, book, data, path):
    # (원자료 참조, 원순번, 화면 위치, 분석 목록, 근거 행)
    if edition == "OSHB":
        verses = ET.parse(path).findall(".//{*}verse")
        for row, node in zip(data, verses, strict=True):
            ref = node.attrib["osisID"]
            require(ref == ".".join([book, *row[:2]]), ref)
            positions = {w: i for i, w in enumerate(node.findall(".//{*}w"), 1)}
            groups, loose = reader.analysis.oshb(node, positions)
            require(len(groups) == len(row[3]), ref)
            for j, (nums, group) in enumerate(zip(groups, row[6], strict=True)):
                for num, a in zip(nums, group, strict=True):
                    yield ref, num, row, j, [a], None
            for num, a in zip(loose, row[7], strict=True):
                yield ref, num, row, None, [a], None
    else:
        for row in data:
            require(len(row[3]) == len(row[6]), book)
            for j, group in enumerate(row[6]):
                if edition == "RP":
                    yield f"{book}.{row[0]}.{row[1]}", j+1, row, j, group, None
                else:
                    ref = row[4][j]
                    num, fields = path[ref]
                    require(reader.analysis.tagnt(fields) == group, ref)
                    yield ref, num, row, j, group, fields


def standard(code):
    return code[0] + code[1:].zfill(4)


def populate(db, root, pins, catalog):
    db.executescript(SCHEMA)
    db.executemany("INSERT INTO metadata VALUES (?,?)", [
        ("catalog_sha256", sources.digest(ROOT/"catalog.json")),
        ("profile", "oshb_wlc_osis_v1 + tagnt_tsv_na27_28_v1"),
        ("generator", "occurrences-v1"), ("reader_schema", "3")])
    paths = {p: i for i, p in enumerate(sorted(pins), 1)}
    db.executemany("INSERT INTO source VALUES (?,?,?)", [(i,p,pins[p]) for p,i in paths.items()])
    # 원참조별 TAGNT 행은 한 번만 저장하고 판본 소속으로 연결한다.
    tag = {}
    seen = {}
    expected = {}
    for p in pins:
        if not p.startswith("biblical_occurrences/") or not p.endswith(".txt"):
            continue
        for n, line in enumerate((root/p).read_text(encoding="utf-8-sig").splitlines(), 1):
            if baseline.TAGNT_ROUGH_ROW_RE.match(line):
                fields = line.split("\t")
                ref = fields[0]
                require(ref not in tag, ref)
                tag[ref] = n, fields
                expected[ref] = {k for k, flags in PROFILES.items()
                                 if flags.intersection(re.findall(r"[A-Za-z]+\d*", fields[5]))}
    for profile in ("OSHB", *PROFILES, "RP"):
        for order, (book, meta) in enumerate(catalog[profile].items()):
            source = meta["source"]
            require(meta["version"] == pins[source], source)
            data = json.loads(gzip.decompress((ROOT/f"{profile}_{book}.gz").read_bytes()))
            indices = {id(row):i for i,row in enumerate(data)}
            args = tag if profile in PROFILES else root/source
            for ref, num, row, j, group, fields in entries(profile, book, data, args):
                if fields:
                    expected[ref].remove(profile)
                    address = ref.split("#")[0]
                    require(re.match(r"^(\w+)[.](\d+)[.](\d+)",address).groups() ==
                            (book,row[0],row[1]), "TAGNT 원주소")
                    require(group[0][5] == ([baseline._normalize_tagnt_simple_strong(fields[11])]
                            if baseline._normalize_tagnt_simple_strong(fields[11]) else []),ref)
                if fields and ref in seen:
                    origin = seen[ref]
                else:
                    item = group[0]
                    origin = db.execute("INSERT INTO occurrence VALUES(NULL,?,?,?,?,?,?,?,?)",
                        (paths[source],ref,num,item[1],item[0],fields[11] if fields else None,
                         fields[5] if fields else None,fields[12] if fields else None)).lastrowid
                    if fields:
                        seen[ref] = origin
                    for seq, a in enumerate(group):
                        db.execute("INSERT INTO analysis VALUES(?,?,?,?,?,?)",
                                   (origin,seq,a[2],a[3],a[4],"|".join(a[6])))
                status = row[8] if fields else ("verse" if j is None else "exact")
                db.execute("INSERT INTO location VALUES(?,?,?,?,?,?,?,?,?,?)",
                           (profile,origin,book,*row[:3],order,indices[id(row)],j,status))
                # 복수 형태 분석은 모두 유지하고 같은 번호·원행은 한 번만 센다.
                for code in sorted({standard(k) for a in group for k in a[5]}):
                    db.execute("INSERT INTO hit VALUES(?,?,?)", (profile,code,origin))
    require(not any(expected.values()), "TAGNT 소속 누락")
    db.execute("CREATE INDEX form ON analysis(morphology,origin)")
    db.execute("CREATE INDEX address ON location(profile,book,verse_order,token)")
    db.commit()


def verify(path, root, pins):
    actual = {}
    with sqlite3.connect(path.resolve().as_uri()+"?mode=ro", uri=True) as db:
        db.execute("PRAGMA query_only=ON")
        require(db.execute("PRAGMA integrity_check").fetchall()==[("ok",)],"무결성")
        require(not db.execute("PRAGMA foreign_key_check").fetchall(),"외래키")
        for sql, goal in [
            ("SELECT count(*) FROM location WHERE profile='OSHB' AND token IS NULL", 64),
            ("SELECT count(*) FROM hit JOIN location USING(profile,origin) WHERE token IS NULL", 61),
            ("SELECT count(*) FROM location WHERE profile='RP'", 140149),
            ("SELECT count(*) FROM hit WHERE profile='RP'", 140150),
            ("SELECT count(*) FROM analysis JOIN location USING(origin) WHERE profile='RP'",140176),
            ("SELECT count(*) FROM (SELECT origin FROM hit WHERE profile='RP' GROUP BY origin HAVING count(*)>1)",1),
            ("SELECT count(*) FROM (SELECT book,chapter,verse FROM location JOIN hit USING(profile,origin) WHERE profile='OSHB' AND strong='H5315' GROUP BY book,chapter,verse HAVING count(*)>1)",62),
            ("SELECT count(*) FROM (SELECT book,verse_order,token,strong FROM location JOIN hit USING(profile,origin) WHERE profile='OSHB' AND token IS NOT NULL GROUP BY book,verse_order,token,strong HAVING count(*)>1)",1005),
        ]:
            require(db.execute(sql).fetchone()[0]==goal,sql)
        for profile in ("OSHB", "TAGNT", "RP", "TAG_Byz", "TAG_SBL"):
            counts = dict(db.execute("SELECT strong,count(*) FROM hit WHERE profile=? GROUP BY strong",(profile,)))
            print(profile,len(counts),sum(counts.values()),flush=True)
            if profile in ("OSHB","TAGNT"):
                require(not actual.keys() & counts.keys(),"번호 중복")
                actual.update(counts)
        for code, goal in zip("H2416 H5315 H7307 G5590 G4151 G2222".split(),
                              [(503,450),(757,683),(378,348),(103,93),(379,344),(135,127)]):
            n = db.execute("""SELECT count(*) FROM (
                SELECT DISTINCT book,chapter,verse FROM hit JOIN location USING(profile,origin)
                WHERE profile IN ('OSHB','TAGNT') AND strong=?)""",(code,)).fetchone()[0]
            require((actual.get(code),n)==goal,code)
            print(code,actual[code],n)
    db.close()
    expected = {}
    for ext, fn in [(".xml",baseline.count_oshb_canonical_occurrences),
                    (".txt",baseline.count_tagnt_canonical_occurrences)]:
        paths = [root/k for k in pins if k.startswith("biblical_occurrences/") and k.endswith(ext)]
        counts,_ = fn(paths)
        expected.update(counts)
    delta = [k for k in expected.keys() | actual.keys() if expected.get(k)!=actual.get(k)]
    print("전수 대조",len(actual),sum(actual.values()),"불일치",len(delta))
    require(not delta and len(expected)==13952 and sum(expected.values())==437416,"기준 불일치")


def main():
    # 임의의 출력 경로나 작업 DB를 받지 않는다.
    pins = sources.pins()
    manifest = ROOT/"catalog.json"
    require(sources.digest(manifest)==(ROOT/"catalog.sha256").read_text().strip(),"목록 해시")
    catalog = json.loads(manifest.read_bytes())
    require(catalog["schema"]==3,"v3 필요")
    for ed, books in catalog["books"].items():
        for book, meta in books.items():
            require(sources.digest(ROOT/f"{ed}_{book}.gz")==meta["hash"],book)
    with TemporaryDirectory(dir=reader.BUILD) as tmp:
        root = Path(tmp)/"input"
        sources.isolate(root,pins)
        path = Path(tmp)/NAME
        db = sqlite3.connect(path)
        try:
            populate(db,root,pins,catalog["books"])
        finally:
            db.close()
        verify(path,root,pins)
        sources.verify(root,pins)
        digest = sources.digest(path)
        output = ROOT/NAME
        checksum = ROOT/(NAME+".sha256")
        if output.exists() or checksum.exists():
            require(output.exists() and sources.digest(output)==digest and
                    checksum.read_text().strip()==digest,"기존 격리 색인과 다름")
        else:
            path.rename(output)
            checksum.write_text(digest,encoding="ascii")
        print(digest)


if __name__ == "__main__":
    main()
