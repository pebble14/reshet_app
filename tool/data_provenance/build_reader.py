"""격리 시험용 원문 묶음 생성. 원본·앱 DB에는 쓰지 않는다."""
from collections import Counter
import csv
import gzip
from hashlib import sha256
import json
from pathlib import Path
import re
import sys
from tempfile import TemporaryDirectory
from xml.etree import ElementTree as ET
from zipfile import ZipFile

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE / "edition_trial"))
sys.path.insert(0, str(HERE))
import sources
import reader_analysis as analysis

BUILD = HERE.parents[1] / "build"
DEST = BUILD / "reader_trial_v3" / "scripture"
OT = "Gen Exod Lev Num Deut Josh Judg Ruth 1Sam 2Sam 1Kgs 2Kgs 1Chr 2Chr Ezra Neh Esth Job Ps Prov Eccl Song Isa Jer Lam Ezek Dan Hos Joel Amos Obad Jonah Mic Nah Hab Zeph Hag Zech Mal".split()
RP = "MAT MAR LUK JOH ACT ROM 1CO 2CO GAL EPH PHP COL 1TH 2TH 1TI 2TI TIT PHM HEB JAM 1PE 2PE 1JO 2JO 3JO JUD REV".split()
SBL = "Matt Mark Luke John Acts Rom 1Cor 2Cor Gal Eph Phil Col 1Thess 2Thess 1Tim 2Tim Titus Phlm Heb Jas 1Pet 2Pet 1John 2John 3John Jude Rev".split()


def encode(value):
    return json.dumps(value, ensure_ascii=False, separators=(",", ":")).encode()


def require(ok, what):
    if not ok:
        raise ValueError(what)


MARK = re.compile(r"\\f .*?\\f\*|\\x .*?\\x\*|\|[^\\]*?\\\+?w\*|\\\+?\w+\*|\\\+?\w+ ?", re.S)


def plain(raw):
    offsets, start = [], 0
    for mark in MARK.finditer(raw):
        offsets.extend(range(start, mark.start()))
        start = mark.end()
    offsets.extend(range(start, len(raw)))
    visible = "".join(raw[i] for i in offsets)
    words = list(re.finditer(r"\S+", visible))
    units = [w[0] for w in words]
    refs = [offsets[w.start()] for w in words]
    require("\\" not in visible and "|strong=" not in visible, visible[:50])
    return units, refs


class Pack:
    def __init__(self, folder, root, pins):
        self.folder, self.root, self.pins = folder, root, pins
        self.index = {}
        self.count = Counter()
        self.front_notes = []

    def book(self, edition, book, path, rows, member="", parsing=None):
        # 한 행은 원래 장·절, 같은 표지의 순번, 화면 단위, 원자료 단위 참조다.
        repeats = Counter()
        data = []
        for ch, verse, units, refs, *notes in rows:
            require(ch and verse and all(units), (edition, book, ch, verse))
            repeats[ch, verse] += 1
            if len(notes)>1:
                tokens, loose = notes[1:3]
                require(not tokens or len(units)==len(tokens), (edition, book, ch, verse))
                self.count[edition+" analyses"] += sum(map(len,tokens))+len(loose)
            data.append([ch, verse, repeats[ch, verse], units, refs, *notes])
            self.count[edition + " rows"] += 1
            self.count[edition + " units"] += len(units)
        require(data, book)
        source = path.relative_to(self.root).as_posix()
        target = self.folder / f"{edition}_{book}.gz"
        require(not target.exists(), target)
        target.write_bytes(gzip.compress(encode(data), mtime=0))
        require(json.loads(gzip.decompress(target.read_bytes())) == data, target)
        self.index.setdefault(edition, {})[book] = {
            "source": source + member, "version": self.pins[source],
            "hash": sources.digest(target), "rows": len(data),
            "parsing": self.pins[parsing.relative_to(self.root).as_posix()] if parsing else ("tagnt-v3" if edition.startswith("TAG") else "")
        }

    def oshb(self):
        for book in OT:
            path = self.root / "biblical_occurrences/morphhb_wlc/wlc" / (book + ".xml")
            rows = []
            for v in ET.parse(path).iterfind(".//{*}verse"):
                code, ch, verse = v.attrib["osisID"].split(".")
                require(code == book, code)
                units, refs = [], []
                for e in v:
                    if e.tag.endswith("}w"):
                        units.append((e.text or "").replace("/", ""))
                        refs.append(e.get("id", str(len(units))))
                    elif e.tag.endswith("}seg") and e.text:
                        if units:
                            units[-1] += e.text
                        else:
                            units.append(e.text)
                            refs.append("seg")
                rows.append((ch, verse, units, refs, [], *analysis.oshb(v)))
            self.book("OSHB", book, path, rows)

    def tagnt(self):
        # RP와 Byz는 다른 판본이다. 같은 절 전체 철자가 일치할 때만 이동을 뒷받침한다.
        labels = "Mat Mrk Luk Jhn Act Rom 1Co 2Co Gal Eph Php Col 1Th 2Th 1Ti 2Ti Tit Phm Heb Jas 1Pe 2Pe 1Jn 2Jn 3Jn Jud Rev".split()
        profiles = {"TAGNT": ("NA27", "NA28"), "TAG_SBL": ("SBL",), "TAG_Byz": ("Byz",)}
        for path in sorted((self.root / "biblical_occurrences").rglob("TAGNT *.txt"), reverse=True):
            books = {}
            for line in path.read_text(encoding="utf-8-sig").splitlines():
                m = re.match(r"^(\w+)\.(\d+)\.(\d+)(?=[#\[({])", line)
                if not m:
                    continue
                book, ch, verse = m.groups()
                fields = line.split("\t")
                require(len(fields) == 17, "TAGNT 열 수")
                for key, flags in profiles.items():
                    markers = analysis.membership(fields[5], flags)
                    if markers:
                        books.setdefault((key, book), {}).setdefault((ch, verse), []).append(
                            (fields, markers, bool(set(flags) & set(fields[5].split("+")))))
            for (key, book), verses in books.items():
                witness = {}
                if key != "TAGNT":
                    j = labels.index(book)
                    name = "SBL_"+SBL[j] if key == "TAG_SBL" else "RP_"+RP[j]
                    for v in json.loads(gzip.decompress((self.folder/(name+".gz")).read_bytes())):
                        witness[v[0],v[1]] = v[3]
                rows = []
                for (ch, verse), group in verses.items():
                    order, state = analysis.order(group, key, witness.get((ch,verse)))
                    self.count[key+" "+state] += 1
                    old = {n:i for i,n in enumerate(n for n,item in enumerate(group) if item[2])}
                    values = [group[n][0] for n in order]
                    rows.append((ch, verse, [x[1].partition(" (")[0] for x in values],
                                 [x[0] for x in values], [],
                                 [analysis.tagnt(x) for x in values], [],
                                 state, [old.get(n,-1) for n in order]))
                self.book(key, book, path, rows)

    def rp(self):
        base = self.root / "editions_v1/rp/editions/rp2018-2023/csv/accented"
        for view, directory in (("RP","no-variants"), ("RP_var","with-variants")):
            for name in RP + ["PA","ACT24"]:
                path = base / directory / (name+".csv")
                with path.open(encoding="utf-8-sig", newline="") as f:
                    rows = [(r["chapter"],r["verse"],r["text"].split(),[]) for r in csv.DictReader(f)]
                book = {"PA":"JOH", "ACT24":"ACT"}.get(name, name)
                parsing = None
                if view == "RP" and name == book:
                    parsing = base.parent / "strongs/with-parsing" / path.name
                    rows = [(*row, [], a, []) for row,a in
                            zip(rows,analysis.align(parsing,rows,self.count),strict=True)]
                self.book(view if name == book else view+"_"+name, book, path, rows, parsing=parsing)

    def sbl(self):
        path = self.root / "editions_v1/sblgnt-v1.2.zip"
        with ZipFile(path) as z:
            for book in SBL:
                name = next(n for n in z.namelist() if n.endswith("/data/sblgnt/xml/"+book+".xml"))
                rows = []
                prefix = ""
                for e in ET.fromstring(z.read(name)).iter():
                    if e.tag == "verse-number":
                        ch, v = e.attrib["id"].rsplit(" ", 1)[1].split(":")
                        units = []
                        rows.append((ch, v, units, []))
                    elif e.tag == "prefix":
                        prefix += e.text or ""
                        self.count["prefix"] += 1
                    elif e.tag == "w":
                        units.append(prefix + e.text)
                        prefix = ""
                    elif e.tag == "suffix":
                        units[-1] += (e.text or "").rstrip()
                        self.count["suffix"] += 1
                require(not prefix, name)
                self.book("SBL", book, path, rows, "#"+name)

    def usfm(self, edition, filename):
        path = self.root / "editions_v1" / filename
        addresses = []
        with ZipFile(path) as z:
            for name in sorted(z.namelist()):
                if not name.endswith(".usfm"):
                    continue
                text = z.read(name).decode("utf-8-sig")
                book = re.match(r"\\id\s+(\S+)", text)[1]
                if book == "FRT":
                    self.front_notes.extend(re.findall(r"\\f \+ .*?\\ft (.*?)\\f\*",text,re.S))
                rows = []
                for chapter in re.split(r"(?m)^\\c ", text)[1:]:
                    ch = chapter.split()[0]
                    for m in re.finditer(r"(?ms)^\\(v\s+\S+|d) (.*?)(?=^\\(?:v |d )|\Z)", chapter):
                        label, raw = m.groups()
                        v = label.split()[-1]
                        if v != "d":
                            addresses.append([book,ch,v])
                        # 본문에서 각주·참조를 분리한다. 태그 양쪽에 공백을 새로 넣지 않는다.
                        notes = [plain(note)[0] for note in re.findall(r"\\f \+ .*?\\ft (.*?)\\f\*",raw,re.S)]
                        units, refs = plain(raw)
                        self.count["notes"] += len(notes)
                        if notes and not units:
                            self.count["note only"] += 1
                        rows.append((ch, v, units, refs, [" ".join(n) for n in notes]))
                if rows:
                    self.book(edition, book, path, rows, "#"+name)
        order_hash = {
            "WEB": "c3f40f2c4360e6548ddb7e628b0b90ecce5aca2d360e94616b43ae92358bcf0e",
            "LXX": "a90577e5853b6036d50855b85d97af655c97ca3680c85b0eba637c58430f82a6",
        }
        require(sha256(encode(addresses)).hexdigest() == order_hash[edition], edition + " 위치 순서")
        self.count[edition+" verses"] = len(addresses)
        self.count[edition+" suffix"] = sum(not a[2].isdigit() for a in addresses)

    def build(self):
        self.oshb()
        self.rp()
        self.sbl()
        self.tagnt()
        self.usfm("LXX", "grcbrent_usfm.zip")
        self.usfm("WEB", "engwebp_usfm.zip")
        print(self.count)
        print({k:len(v) for k,v in self.index.items()})
        for key, count in {"OSHB rows":23213,"OSHB analyses":306785,
                           "RP aligned":140149,"RP alternatives":27,"RP analyses":140176,"TAGNT units":138029,"TAG_SBL units":137210,
                           "TAG_Byz units":137240,"RP rows":7957,"RP_var rows":7957,
                           "RP_PA rows":12,"RP_ACT24 rows":3,"SBL rows":7927,
                           "SBL units":137554,"prefix":6958,"suffix":137554,
                           "notes":1231,"note only":5,"RP units":140149,"WEB verses":31103,"LXX verses":28597,"LXX suffix":317}.items():
            require(self.count[key] == count, key)
        require(len(self.front_notes)==1,"WEB front matter")
        catalog = self.folder / "catalog.json"
        catalog.write_bytes(encode({"schema":3, "books":self.index, "webFrontNotes":self.front_notes}))
        (self.folder / "catalog.sha256").write_text(sources.digest(catalog), encoding="ascii")


if __name__ == "__main__":
    def offline(event, args):
        if event.startswith(("socket.", "urllib.")):
            raise PermissionError(event)

    sys.addaudithook(offline)
    BUILD.mkdir(exist_ok=True)
    with TemporaryDirectory(dir=BUILD) as temp:
        root, out = Path(temp)/"input", Path(temp)/"output"
        out.mkdir()
        pins = sources.pins()
        sources.isolate(root, pins)
        Pack(out, root, pins).build()
        sources.verify(root, pins)
        sources.verify(sources.CACHE, pins)
        DEST.parent.mkdir(exist_ok=True)
        if DEST.exists():
            # 기존 결과는 덮어쓰지 않는다. 반복 생성 결과가 같은 경우에만 성공한다.
            def inventory(folder):
                return {p.name: sources.digest(p) for p in folder.iterdir() if p.name not in {"occurrences.sqlite","occurrences.sqlite.sha256"}}
            require(inventory(DEST) == inventory(out), "기존 격리 결과와 다름")
        else:
            out.rename(DEST)
        print(DEST)
