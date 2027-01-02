"""개인 환경과 개발 사본의 경계를 검사한다. DB와 경로를 만들지 않는다."""
from __future__ import annotations

from contextlib import closing
import json
import os
from pathlib import Path
import sqlite3

CONFIG = Path.home() / "Reshet/Config/research_environment.json"
REPO = Path(__file__).resolve().parents[2]


def local(path: Path) -> Path:
    path = path.absolute()
    if path.drive.startswith("\\\\") or ".." in path.parts:
        raise ValueError("로컬 정규 경로 필요")
    if os.name == "nt":
        import ctypes
        if ctypes.windll.kernel32.GetDriveTypeW(path.anchor) != 3:
            raise ValueError("고정 로컬 디스크 필요")
    for part in (path, *path.parents):
        if part.is_symlink() or getattr(part, "is_junction", lambda: False)():
            raise ValueError("링크 경로 거부")
    return path.resolve()


def stable(path: Path) -> None:
    if not path.is_file() or path.stat().st_nlink != 1:
        raise ValueError("DB 누락 또는 파일 별칭")
    if any(Path(str(path) + s).exists() for s in ("-wal", "-journal", "-shm")):
        raise ValueError("앱을 정상 종료한 후 다시 확인하세요")


def resolve(config: Path, requested: Path | None = None):
    config = local(config)
    cfg = json.loads(config.read_text(encoding="utf-8-sig"))
    required = {"role", "version", "portable", "work_db", "reports", "cache", "progress"}
    if not isinstance(cfg, dict) or not required <= cfg.keys():
        raise ValueError("필수 환경 설정 누락")
    for key in required - {"version"}:
        if not isinstance(cfg[key], str) or not cfg[key].strip():
            raise ValueError("잘못된 설정 항목 " + key)
    role = cfg.get("role")
    if cfg.get("version") != 1 or role not in ("research", "development"):
        raise ValueError("환경 버전 또는 역할 오류")
    base = config.parent.parent
    if config != base / "Config/research_environment.json" or base.is_relative_to(REPO):
        raise ValueError("저장소 밖의 독립 환경 필요")
    if (role == "research") != (config == CONFIG.resolve()):
        raise ValueError("개인 환경과 개발 사본 구분 필요")
    if role == "development" and not (base / ".development-copy").is_file():
        raise ValueError("명시적으로 준비한 격리 사본 필요")

    def locate(name):
        return local(base / cfg[name])

    portable = locate("portable")
    db = locate("work_db")
    if portable != base / "Portable" or db != portable / "user_data/reshet_work.db":
        raise ValueError("포터블 경로와 DB 불일치")
    for filename in ("study.exe", "reshet.portable"):
        if not local(portable / filename).is_file():
            raise ValueError("포터블 실행본 또는 표식 누락")
    if requested is not None and local(requested) != db:
        raise ValueError("--work-db와 환경 설정 불일치")
    stable(db)
    if role == "development" and base.is_relative_to(CONFIG.parent.parent.resolve()):
        raise ValueError("개인 환경 안에 개발 사본을 둘 수 없습니다")
    paths = {k: locate(k) for k in ("cache", "reports", "progress")}
    for k in ("reports", "progress"):
        p = paths[k]
        if p.is_relative_to(REPO) or p.is_relative_to(portable) or (
            role == "development" and not p.is_relative_to(base)
        ):
            raise ValueError("보고서 출력 위치 오류")
    if not paths["cache"].is_dir():
        raise ValueError("원자료 캐시 누락")
    with closing(sqlite3.connect(db.as_uri() + "?mode=ro", uri=True)) as c:
        c.execute("pragma query_only=on")
        if c.execute("pragma user_version").fetchone()[0] != 0:
            raise ValueError("미지원 DB 버전")
        tables = {r[0] for r in c.execute("select name from sqlite_master where type='table'")}
        if not {"WORD_TABLE", "WORD_RELATION", "word_meaning_set", "CHANGE_HISTORY",
                "RESEARCH_SUBJECT", "RESEARCH_DECISION", "RESEARCH_SOURCE",
                "RESEARCH_MEANING_SNAPSHOT", "RESEARCH_RELATION_SNAPSHOT"} <= tables:
            raise ValueError("판단 DB 구조 확인 필요. 구형 자료는 대조용으로만 사용하세요")
    return db, paths, cfg


def bind(args, kind):
    db, paths, cfg = resolve(args.environment, args.work_db)
    args.work_db = db
    if args.cache_dir and local(args.cache_dir) != paths["cache"]:
        raise ValueError("캐시 설정 불일치")
    args.cache_dir = paths["cache"]
    if kind == "progress":
        if args.output_dir and local(args.output_dir) != paths["progress"]:
            raise ValueError("진행표 경로 불일치")
        args.output_dir = paths["progress"]
    else:
        if getattr(args, "canonical_only", False):
            import biblical_research_evidence_packet as evidence
            if args.local_sources is not None:
                raise ValueError("원자료 전용 모드에 참고 경로 지정 불가")
            for key in ("strong_manifest", "occurrence_manifest", "local_manifest",
                        "source_only_manifest", "dispositions_manifest"):
                if hasattr(args, key):
                    name = ("DEFAULT_SEMANTIC_RESEARCH_DISPOSITIONS" if key == "dispositions_manifest"
                            else "DEFAULT_" + key.upper())
                    if getattr(args, key) != getattr(evidence, name):
                        raise ValueError("원자료 전용 모드는 공식 명세만 사용합니다")
            args.offline = True
        else:
            allowed = cfg.get("verified_local_sources")
            if not allowed or local(args.local_sources) != local(args.environment.resolve().parent.parent / allowed):
                raise ValueError("이용 조건이 확인된 참고자료 설정 필요. 보류 자료 자동 사용 금지")
        if kind == "batch" and not local(args.output_dir).is_relative_to(paths["reports"]):
            raise ValueError("연구 보고서 경로 불일치")
