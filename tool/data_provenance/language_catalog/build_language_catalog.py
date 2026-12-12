"""Generate the Reshet offline language catalog from its pinned sources."""
import argparse
import json
from pathlib import Path
import re

SOURCE = Path(__file__).resolve().parent
ASSET = SOURCE.parents[2] / "assets" / "lexical_languages.json"


def build_catalog():
    registry = (SOURCE / "language-subtag-registry.txt").read_text(encoding="utf-8")
    date = registry.splitlines()[0].removeprefix("File-Date: ")
    if not re.fullmatch(r"\d{4}-\d{2}-\d{2}", date):
        raise ValueError("IANA File-Date가 유효하지 않습니다.")
    korean = json.loads((SOURCE / "cldr-ko-languages.json").read_bytes())
    names = korean["main"]["ko"]["localeDisplayNames"]["languages"]
    overrides = json.loads((SOURCE / "reshet-ko-names.json").read_bytes())
    entries = {}
    for record in registry.split("%%"):
        fields = {}
        for line in re.sub(r"\n[ \t]+", " ", record).splitlines():
            key, separator, value = line.partition(": ")
            if separator:
                fields.setdefault(key, []).append(value)
        if fields.get("Type") != ["language"]:
            continue
        code, = fields["Subtag"]
        if code in entries:
            raise ValueError(f"IANA 언어 코드 중복: {code}")
        entry = {"code": code, "iana_names": fields["Description"]}
        override = overrides.get(code, {})
        if name := override.get("name_ko", names.get(code)):
            entry["name_ko"] = name
        if aliases := override.get("search_aliases"):
            entry["search_aliases"] = aliases
        for source, target in (("Scope", "scope"), ("Deprecated", "deprecated"),
                               ("Preferred-Value", "preferred_code")):
            if source in fields:
                entry[target], = fields[source]
        entries[code] = entry
    if missing := set(overrides) - set(entries):
        raise ValueError(f"등록부에 없는 한국어명 코드: {sorted(missing)}")
    return {"registry_date": date, "languages": [entries[code] for code in sorted(entries)]}


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--check", action="store_true")
    args = parser.parse_args()
    generated = (json.dumps(build_catalog(), ensure_ascii=False, separators=(",", ":")) + "\n").encode("utf-8")
    if args.check:
        if not ASSET.is_file() or ASSET.read_bytes().replace(b"\r\n", b"\n") != generated:
            raise SystemExit("앱 언어 목록을 다시 생성해야 합니다.")
    else:
        ASSET.parent.mkdir(exist_ok=True)
        ASSET.write_bytes(generated)


if __name__ == "__main__":
    main()
