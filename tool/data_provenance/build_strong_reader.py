"""Reproduce the offline reading assets from the two pinned XML files."""
import argparse
from collections import defaultdict
import hashlib
import json
from pathlib import Path
import re
import xml.etree.ElementTree as ET

HERE = Path(__file__).resolve().parent
OUT = HERE.parents[1] / "assets/strong_v1"
PINS = {
    "H": ("HebrewStrong.xml", "21c9add13bc727d3a951361778e97e3ff7afd1ce",
          "CC BY 4.0", "a628f4f89f8bdaf2483fd3faf1abc8653cc6717758dfc9f24beb7571d9bdd0c4"),
    "G": ("strongsgreek.xml", "dd6758b82f46b620804a8ea677d715844679eea1",
          "CC0 1.0", "91474213b208a4e487d35f85c10e5c90737acc69082dad15dec5431406003545"),
}


def pieces(node):
    tag = node.tag.split("}")[-1]
    if tag == "strongsref":
        prefix = {"GREEK": "G", "HEBREW": "H"}[node.attrib["language"]]
        raw = node.attrib["strongs"]
        yield [raw, prefix + str(int(raw))]
    elif tag == "w" and "src" in node.attrib:
        if len(node) or not node.text or not re.fullmatch(r"H\d+", node.attrib["src"]):
            raise ValueError(ET.tostring(node))
        yield [node.text, node.attrib["src"]]
    elif tag == "greek":
        yield node.attrib["unicode"]
    elif tag == "pronunciation":
        yield node.attrib["strongs"]
    else:
        if tag not in {"entry", "w", "def", "usage", "meaning", "note", "source",
                       "strongs", "latin", "kjv_def", "strongs_derivation", "strongs_def"}:
            raise ValueError(tag)
        if node.text:
            yield node.text
        for child in node:
            yield from pieces(child)
            if child.tail:
                yield child.tail


def render(node):
    runs = []
    for piece in pieces(node):
        if isinstance(piece, str):
            if runs and isinstance(runs[-1], str):
                runs[-1] += piece
            else:
                runs.append(piece)
        else:
            runs.append(piece)
    # Remove only the XML indentation at entry boundaries.
    if isinstance(runs[0], str):
        runs[0] = runs[0].lstrip(" \n\t")
    if isinstance(runs[-1], str):
        runs[-1] = runs[-1].rstrip(" \n\t")
    return runs


def build():
    sources = json.loads((HERE / "manifests/strong_sources.json").read_bytes())["sources"]
    shards = defaultdict(dict)
    for prefix, pin in PINS.items():
        source, = [s for s in sources if s["language"] == prefix]
        data = (HERE / ".source_cache" / pin[0]).read_bytes()
        if (tuple(source[k] for k in ("file_path", "commit", "license", "sha256")) != pin
                or hashlib.sha256(data).hexdigest() != pin[-1]):
            raise ValueError(f"{prefix}: source pin mismatch")
        entries = ET.fromstring(data).findall(".//{*}entry")
        for entry in entries:
            number = int(entry.attrib["id"][1:] if prefix == "H" else entry.attrib["strongs"])
            shard = shards[f"{prefix}{number // 500}.json"]
            key = f"{prefix}{number}"
            if key in shard:
                raise ValueError(key)
            shard[key] = render(entry)
        print(prefix, len(entries), "entries")
    return {name: (json.dumps(rows, ensure_ascii=False, indent=1) + "\n").encode()
            for name, rows in shards.items()}


if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    parser.add_argument("--check", action="store_true")
    check = parser.parse_args().check
    assets = build()
    if check:
        if {p.name: p.read_bytes().replace(b"\r\n", b"\n") for p in OUT.glob("*.json")} != assets:
            raise SystemExit("Strong asset mismatch")
    else:
        OUT.mkdir(parents=True, exist_ok=True)
        for name, data in assets.items():
            (OUT / name).write_bytes(data)
