"""고정된 파일만 임시 폴더로 복사해 실제 인수 사례를 읽는다."""
import csv
from collections import Counter
from hashlib import sha256
import json
from pathlib import Path
import re
import shutil
from xml.etree import ElementTree as ET
from zipfile import ZipFile
from model import Address, Row

HOME = Path(__file__).resolve().parents[1]
CACHE = HOME / ".source_cache"


def digest(path):
    return sha256(path.read_bytes()).hexdigest()


def pins():
    m = HOME / "manifests"
    files = json.loads((m / "offline_biblical_editions.json").read_bytes())
    result = {"editions_v1/" + k: v for k, v in files["sha256"].items()}
    for src in json.loads((m / "biblical_occurrence_sources.json").read_bytes())["sources"]:
        for f in src["files"]:
            result[f"biblical_occurrences/{src['id']}/{f['path']}"] = f["sha256"]
    return result


def verify(root, expected):
    for name, h in expected.items():
        path = root / name
        if not path.is_file():
            raise FileNotFoundError(name)
        if digest(path) != h:
            raise ValueError("해시 불일치 " + name)


def isolate(folder, expected):
    verify(CACHE, expected)
    for name in expected:
        dst = folder / name
        dst.parent.mkdir(parents=True, exist_ok=True)
        shutil.copyfile(CACHE / name, dst)
    verify(folder, expected)


def load(folder):
    rows, stats = {}, Counter()
    versions, occurrences = {}, Counter()

    def put(code, book, chapter, verse, units, path, reading="본문", aliases=(), member="", raw="", notes=()):
        version = versions.setdefault(path, "") or digest(path)
        versions[path] = version
        key = (code, book, chapter, verse, reading)
        occurrences[key] += 1
        n = occurrences[key]
        if n > 1:
            key += (n,)
        address = Address(code, version + "/1", reading, book, chapter, verse, n)
        rows[key] = Row(address, tuple(units), len(rows), path.relative_to(folder).as_posix()+member,
                        tuple(aliases), raw, notes)

    base = folder / "biblical_occurrences"
    for book, chapters in {"Ps": {"42", "104"}, "Deut": {"23"}, "Joel": {"2", "3"},
                           "Jer": {"45", "46", "49"}}.items():
        path = base / "morphhb_wlc/wlc" / (book + ".xml")
        for v in ET.parse(path).iterfind(".//{*}verse"):
            _, ch, verse = v.attrib["osisID"].split(".")
            if ch in chapters:
                put("OSHB", book, ch, verse, [w.text for w in v.findall("{*}w") if w.text],
                    path, aliases=[e.text for e in v if (e.text or "").startswith("KJV:")],
                    raw=ET.tostring(v, encoding="unicode"))

    path = next(base.rglob("*Act-Rev*.txt"))
    tag = {}
    for line in path.read_text(encoding="utf-8-sig").splitlines():
        match = re.match(r"^(2Co\.13\.(?:12|13)|1Pe\.1\.22)(?=[#\[({])", line)
        if match:
            fields = line.split("\t")
            for profile in ("SBL", "Byz"):
                if profile in fields[5].split("+"):
                    tag.setdefault((match[1], profile), []).append((fields[1].split()[0], fields[0]))
    for (address, profile), entries in tag.items():
        put("TAGNT", *address.split("."), [w for w, _ in entries], path, profile,
            [ref for _, ref in entries])

    ed = folder / "editions_v1"
    rp = ed / "rp/editions/rp2018-2023/csv"
    for view in ("accented/no-variants", "accented/with-variants", "strongs/with-parsing"):
        for path in sorted((rp / view).glob("*.csv")):
            book = path.stem
            with path.open(encoding="utf-8-sig", newline="") as f:
                for item in csv.DictReader(f):
                    text = item["text"]
                    stats[view] += 1
                    if view.startswith("strongs"):
                        counts = re.findall(r"(?:\s+\d+\s+\{[^}]+\})+", text)
                        stats["double"] += sum(g.count("{") == 2 for g in counts)
                    if book not in ("2CO", "1PE", "ACT", "LUK", "ACT24", "PA", "JOH"):
                        continue
                    native = {"ACT24": "ACT", "PA": "JOH"}.get(book, book)
                    reading = book if book != native else "본문"
                    if view != "accented/no-variants":
                        reading += "/" + view
                    put("RP", native, item["chapter"], item["verse"], text.split(), path, reading, raw=text)

    path = ed / "sblgnt-v1.2.zip"
    with ZipFile(path) as z:
        for name in sorted(z.namelist()):
            if "/data/sblgnt/xml/" not in name or not name.endswith(".xml") or name.endswith("/sblgnt.xml"):
                continue
            t = ET.fromstring(z.read(name))
            verses, fragments = {}, {}
            for e in t.iter():
                if e.tag == "verse-number":
                    ref = e.attrib["id"]
                    if ref in verses:
                        raise ValueError(ref)
                    verses[ref] = []
                    fragments[ref] = []
                elif e.tag in ("prefix", "suffix"):
                    fragments[ref].append(e.text or "")
                elif e.tag == "w":
                    fragments[ref].append(e.text)
                    verses[ref].append(e.text)
                    stats["SBL words"] += 1
            app = ET.fromstring(z.read(name.replace("/sblgnt/", "/sblgntapp/")))
            anchor = None
            for e in app:
                if e.tag == "verse":
                    if e.text not in verses:
                        raise ValueError(e.text)
                    anchor = e.text
                    stats["SBL references"] += 1
                elif e.tag == "note":
                    if not anchor or not verses[anchor]:
                        raise ValueError("주석의 본문 위치 오류")
                    stats["notes"] += 1
            for addr, words in verses.items():
                ch, v = addr.rsplit(" ", 1)[1].split(":")
                put("SBL", Path(name).stem, ch, v, words, path, member="#" + name, raw="".join(fragments[addr]))

    for code, filename in (("WEB", "engwebp"), ("LXX", "grcbrent")):
        path = ed / (filename + "_usfm.zip")
        with ZipFile(path) as z:
            for name in sorted(z.namelist()):
                if not name.endswith(".usfm"):
                    continue
                s = z.read(name).decode("utf-8-sig")
                book = re.match(r"\\id\s+(\S+)", s)[1]
                if code == "WEB":
                    if s.count("\\+w ") != s.count("\\+w*"):
                        raise ValueError("중첩 표지 오류 " + book)
                    stats["nested"] += s.count("\\+w ")
                for chapter in re.split(r"(?m)^\\c ", s)[1:]:
                    ch = chapter.split()[0]
                    for m in re.finditer(r"(?ms)^\\(v\s+\S+|d) (.*?)(?=^\\(?:v |d )|\Z)", chapter):
                        label, text = m.groups()
                        v = label.split()[-1]
                        if v != "d":
                            stats[code] += 1
                            if code == "LXX":
                                stats["suffix"] += int(not v.isdigit())
                        if book not in ("PSA", "JOL", "DEU", "JER", "LUK", "ACT", "ROM", "2CO", "1PE"):
                            continue
                        notes = tuple(re.findall(r"\\f .*?\\f\*", text, flags=re.S))
                        body = re.sub(r"\\f .*?\\f\*|\\x .*?\\x\*|\\(?:p|q\d+|m|b|nb)\b", "", text, flags=re.S)
                        put(code, book, ch, v, text if body.strip() else "", path,
                            member="#" + name, raw=text, notes=notes)
    return rows, stats
