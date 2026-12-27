"""격리 검증용 판본 위치·대응·문단 모델. 앱 DB와 무관하다."""
from dataclasses import asdict, dataclass, field
from hashlib import sha256
import json
from pathlib import Path
import unicodedata


@dataclass(frozen=True)
class Address:
    edition: str
    version: str
    reading: str
    book: str
    chapter: str
    verse: str
    occurrence: int = 1


@dataclass(frozen=True)
class Segment:
    address: Address
    start: int
    end: int
    digest: str

    def overlaps(self, other):
        return self.address == other.address and self.start < other.end and other.start < self.end


@dataclass(frozen=True)
class Row:
    address: Address
    units: tuple[str, ...]
    order: int
    source: str
    aliases: tuple = ()
    original: str = ""
    notes: tuple = ()

    def select(self, start=0, end=None):
        end = len(self.units) if end is None else end
        if not 0 <= start < end <= len(self.units):
            raise ValueError("범위 오류 또는 빈 절")
        for i in (start, end):
            if i < len(self.units) and unicodedata.category(self.units[i][0]).startswith('M'):
                raise ValueError("결합문자 분리")
        content = json.dumps(self.units[start:end], ensure_ascii=False).encode()
        return Segment(self.address, start, end, sha256(content).hexdigest())


@dataclass(frozen=True)
class Link:
    left: Segment
    right: Segment
    evidence: str
    status: str = "확인됨"
    revision: int = 1
    origin: str = "기본"


@dataclass(frozen=True)
class Result:
    status: str
    targets: tuple = ()
    candidates: tuple = ()
    evidence: tuple = ()


class Alignment:
    def __init__(self, rows):
        self.rows = {r.address: r for r in rows}
        if len(self.rows) != len(rows):
            raise ValueError("중복 식별자")
        self.links = []
        self.errors = {}
        self.absent = {}
        self.no_match = {}

    def state(self, address):
        if address.edition in self.errors:
            return self.errors[address.edition]
        if self.absent.get(address, "").strip() and address not in self.rows:
            return "판본상 부재"
        row = self.rows.get(address)
        if row is None:
            return "미확인"
        if row.address != address:
            return "색인 오류"
        return "정상" if row.units else ("각주만 있음" if row.notes else "빈 절")

    def check(self, part):
        state = self.state(part.address)
        if state != "정상":
            return state
        try:
            actual = self.rows[part.address].select(part.start, part.end)
        except ValueError:
            return "색인 오류"
        return "정상" if actual == part else "재검토 필요"

    def add(self, link):
        if (not link.evidence.strip() or link.status not in ("확인됨", "부분 대응", "추정")
                or any(self.check(s) != "정상" for s in (link.left, link.right))):
            raise ValueError("근거 또는 범위 오류")
        if any({e.left, e.right} == {link.left, link.right} and e.origin == link.origin
               and e.revision == link.revision for e in self.links):
            raise ValueError("중복 대응")
        self.links.append(link)

    def ranges(self, parts, edition, reading="본문"):
        results = tuple(self.lookup(s, edition, reading) for s in parts)
        targets = {t for result in results for t in result.targets}
        return results, tuple(sorted(targets, key=lambda t: (self.rows[t.address].order, t.start, t.end)))

    def lookup(self, selection, edition, reading="본문"):
        """양방향으로 같은 구간 쌍을 읽는다. 추정과 개인 제안은 자동 이동하지 않는다."""
        problem = self.check(selection)
        if problem != "정상":
            return Result(problem)
        if edition in self.errors:
            return Result(self.errors[edition])
        hits, pending, evidence, covered = [], [], [], []
        partial = False
        for edge in self.links:
            for src, dst in ((edge.left, edge.right), (edge.right, edge.left)):
                if not selection.overlaps(src) or (dst.address.edition, dst.address.reading) != (edition, reading):
                    continue
                for part in (src, dst):
                    problem = self.check(part)
                    if problem != "정상":
                        return Result(problem)
                evidence.append(edge.evidence)
                if edge.status == "추정" or edge.origin != "기본":
                    pending.append(dst)
                    continue
                # 근거가 더 좁은 경계를 제공하지 않으면 전체를 정밀 강조하지 않는다.
                if selection.start > src.start or selection.end < src.end:
                    pending.append(dst)
                    continue
                hits.append(dst)
                covered.append((src.start, src.end))
                partial |= edge.status == "부분 대응"

        def ordered(parts):
            return tuple(sorted(set(parts), key=lambda s: (self.rows[s.address].order, s.start, s.end)))

        if not hits:
            if pending:
                return Result("후보", candidates=ordered(pending), evidence=tuple(evidence))
            reason = self.no_match.get((selection, edition, reading))
            return Result("대응 없음", evidence=(reason,)) if reason else Result("미확인")
        cursor = selection.start
        for lo, hi in sorted(covered):
            if lo > cursor:
                partial = True
            cursor = max(cursor, hi)
        status = "부분 대응" if partial or cursor < selection.end else "확인됨"
        return Result(status, ordered(hits), ordered(pending), tuple(evidence))


@dataclass
class Viewer:
    model: Alignment
    windows: dict
    sync: bool = True
    history: list = field(default_factory=list)
    highlights: dict = field(default_factory=dict)
    focus: str = ""

    def move(self, part, sync=None):
        if self.model.check(part) != "정상":
            raise ValueError("출발 위치 오류")
        self.history.append((self.windows.copy(), self.sync, self.highlights.copy(), self.focus))
        if sync is not None:
            self.sync = sync
        self.focus = part.address.edition
        self.windows[self.focus] = (part,)
        self.highlights = {}
        if self.sync:
            for target in self.windows:
                if target != self.focus:
                    current = self.windows[target]
                    reading = current[0].address.reading if current else "본문"
                    result = self.model.lookup(part, target, reading)
                    if result.targets:
                        self.windows[target] = result.targets
                        self.highlights[target] = result.targets

    def back(self):
        self.windows, self.sync, self.highlights, self.focus = self.history.pop()


def save_revision(path: Path, marker, parts, reason, model):
    if not parts or not reason or any(model.check(s) != "정상" for s in parts):
        raise ValueError("채택 범위 확인 필요")
    revisions = json.loads(path.read_bytes()) if path.exists() else []
    revisions.append(dict(marker=marker, parts=[asdict(s) for s in parts], reason=reason))
    temp = path.with_suffix(".tmp")
    temp.write_text(json.dumps(revisions, ensure_ascii=False), encoding="utf8")
    temp.replace(path)


def restore_revision(path, model, number=-1):
    rev = json.loads(path.read_bytes())[number]
    parts = tuple(Segment(Address(**p["address"]), p["start"], p["end"], p["digest"])
                  for p in rev["parts"])
    return rev["marker"], parts, tuple(model.check(s) for s in parts)
