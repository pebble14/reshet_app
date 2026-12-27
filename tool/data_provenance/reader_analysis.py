"""판본별 위치에 속하는 분석만 읽는다. 의미와 어휘 연결을 생성하지 않는다."""
import csv
import re
import unicodedata
from collections import Counter
from pathlib import Path
import sys

sys.path.insert(0, str(Path(__file__).resolve().parent))
from biblical_research_evidence_packet import parse_oshb_lemma, _normalize_tagnt_simple_strong


def hebrew(word, reading):
    lemma = word.get("lemma", "")
    parsed = parse_oshb_lemma(lemma)
    return [reading, word.text or "", lemma, "", word.get("morph", ""),
            parsed["standard_strongs"], parsed["warnings"]]


def oshb(verse, positions=None):
    def value(word, label):
        return hebrew(word, label) if positions is None else positions[word]
    # 낭독형의 독립 위치를 유지한다. 여럿이거나 경계가 불분명하면 절 단위로만 표시한다.
    tokens, loose = [], []
    children = list(verse)
    for i, element in enumerate(children):
        if element.tag.endswith("}w"):
            label = "기록형" if element.get("type") == "x-ketiv" else "본문"
            tokens.append([value(element, label)])
        elif element.get("type") == "variant":
            readings = [value(w, "낭독형") for w in
                        element.findall('{*}rdg[@type="x-qere"]/{*}w')]
            if (i and children[i-1].get("type") == "x-ketiv" and len(readings) == 1
                    and (i < 2 or children[i-2].get("type") != "x-ketiv")):
                tokens[-1].extend(readings)
            else:
                loose.extend(readings)
    return tokens, loose


def membership(raw, flags):
    result = []
    for value in raw.split("+"):
        match = re.fullmatch(r"([A-Za-z]+\d*)([«»]\d+(?:\.\d+)?)?", value)
        if match and match[1] in flags:
            result.append(match[2] or "")
        elif value.startswith(flags):
            raise ValueError("지원하지 않는 판본 표지 " + value)
    return result


def order(group, key, witness):
    """고유한 도착 위치만 배정한다. 충돌·다른 절·불일치는 절 전체를 원순서로 둔다."""
    original = list(range(len(group)))
    if not any(any(item[1]) for item in group):
        return original, "base"
    pending = (original, "source")
    slots = {}
    moved = set()
    for n, (_, markers, _) in enumerate(group):
        if len(set(markers)) != 1 or (key == "TAGNT" and len(markers) != 2):
            return pending
        marker = markers[0]
        if not marker:
            continue
        if "." in marker:
            return pending
        dest = n + (1 if marker[0] == "»" else -1) * int(marker[1:])
        if not 0 <= dest < len(group) or dest in slots:
            return pending
        slots[dest] = n
        moved.add(n)
    rest = iter(i for i in original if i not in moved)
    result = [slots[i] if i in slots else next(rest) for i in original]
    if key != "TAGNT":
        spellings = [normal(group[i][0][1].partition(" (")[0]) for i in result]
        if not witness or not all(spellings) or spellings != list(map(normal, witness)):
            return pending
    return result, "moved"


def tagnt(fields):
    raw, _, code = fields[3].partition("=")
    strong = _normalize_tagnt_simple_strong(fields[11])
    return [["TAGNT",fields[1].partition(" (")[0],raw,fields[4].partition("=")[0],
             code,[strong] if strong else [],[] if strong else ["표준 번호 미확정"], fields[11], fields[5]]]


def normal(form):
    # 원문은 그대로 두고 동일 위치의 철자만 대조한다.
    return "".join(x for x in unicodedata.normalize("NFD", form.lower())
                   if x.isalpha()).replace("ς", "σ")


def align(path, rows, stats: Counter):
    with path.open(encoding="utf-8-sig", newline="") as stream:
        for entry, (ch, verse, words, _) in zip(csv.DictReader(stream), rows, strict=True):
            if (entry["chapter"],entry["verse"]) != (ch, verse):
                raise ValueError(f"RP 주소 불일치 {path.stem} {ch}:{verse}")
            raw = entry["text"]
            pairs = re.findall(r"(\S+)((?:\s+\d+\s+\{[^}]+\})+)",raw)
            if " ".join(a+b for a,b in pairs).split() != raw.split():
                raise ValueError(f"RP 분석 경계 오류 {path.stem} {ch}:{verse}")
            if ([normal(a) for a,_ in pairs] != [normal(w) for w in words]
                    or any(not normal(w) for w in words)):
                stats["RP unaligned"] += len(words)
                yield []
                continue
            result = []
            for surface, parses in pairs:
                entries = [["RP",surface,num,"",code,["G"+str(int(num))],[]]
                           for num,code in re.findall(r"(\d+)\s+\{([^}]+)\}",parses)]
                stats["RP aligned"] += 1
                stats["RP alternatives"] += len(entries)-1
                result.append(entries)
            yield result
