#!/usr/bin/env python3
"""Evidence Packet JSON을 사람이 비교하기 쉬운 Markdown Review로 렌더링한다."""

from __future__ import annotations

import argparse
import html
import json
from pathlib import Path
import re
import sys
from typing import Any


SUPPORTED_SCHEMA_VERSION = 1
EXPECTED_TOOL_NAME = "Reshet Biblical Research Evidence Packet Generator"

LOCAL_SOURCE_ORDER = (
    ("korean_revised", "개역개정"),
    ("korean_revised_legacy", "개역한글"),
    ("kjv", "KJV"),
    ("original_language_analysis", "원전분해"),
    ("korean_new_translation", "새번역"),
)
COMPACT_SOURCE_ORDER = LOCAL_SOURCE_ORDER[:4]


class EvidenceReviewError(RuntimeError):
    """지원하는 Evidence Packet 구조가 아니거나 렌더링할 수 없을 때 발생한다."""


def _object(value: object, path: str) -> dict[str, Any]:
    if not isinstance(value, dict):
        raise EvidenceReviewError(f"{path}는 JSON object여야 함")
    return value


def _list(value: object, path: str) -> list[Any]:
    if not isinstance(value, list):
        raise EvidenceReviewError(f"{path}는 JSON array여야 함")
    return value


def _string(value: object, path: str, *, nullable: bool = False) -> str | None:
    if nullable and value is None:
        return None
    if not isinstance(value, str):
        raise EvidenceReviewError(f"{path}는 문자열이어야 함")
    return value


def _integer(value: object, path: str) -> int:
    if type(value) is not int or value < 0:
        raise EvidenceReviewError(f"{path}는 0 이상의 정수여야 함")
    return value


def _boolean(value: object, path: str) -> bool:
    if not isinstance(value, bool):
        raise EvidenceReviewError(f"{path}는 boolean이어야 함")
    return value


def _required(payload: dict[str, Any], key: str, path: str) -> Any:
    if key not in payload:
        raise EvidenceReviewError(f"{path}.{key} 필드가 없음")
    return payload[key]


def _validate_string_list(value: object, path: str) -> list[str]:
    rows = _list(value, path)
    for index, row in enumerate(rows):
        _string(row, f"{path}[{index}]")
    return rows


def _validate_local_reference(value: object, path: str) -> None:
    reference = _object(value, path)
    _string(_required(reference, "status", path), f"{path}.status")
    _string(
        _required(reference, "requested_canonical_verse_key", path),
        f"{path}.requested_canonical_verse_key",
        nullable=True,
    )
    for key in (
        "target_reference_profile",
        "source_base_verse_key",
        "reference_selection_reason",
    ):
        if key in reference:
            _string(reference[key], f"{path}.{key}")
    if "target_lookup_verse_key" in reference:
        _string(
            reference["target_lookup_verse_key"],
            f"{path}.target_lookup_verse_key",
            nullable=True,
        )
    for key in (
        "source_reference_conflict",
        "source_reference_ambiguous",
        "manual_review_required",
        "lookup_performed",
    ):
        if key in reference:
            _boolean(reference[key], f"{path}.{key}")
    records = _list(_required(reference, "records", path), f"{path}.records")
    for record_index, raw_record in enumerate(records):
        record_path = f"{path}.records[{record_index}]"
        record = _object(raw_record, record_path)
        _string(_required(record, "source_verse_key", record_path), f"{record_path}.source_verse_key")
        _string(_required(record, "full_verse", record_path), f"{record_path}.full_verse")
        _validate_string_list(
            _required(record, "matched_translation_tokens", record_path),
            f"{record_path}.matched_translation_tokens",
        )
        if "matched_source_entries" in record:
            entries = _list(
                record["matched_source_entries"],
                f"{record_path}.matched_source_entries",
            )
            for entry_index, raw_entry in enumerate(entries):
                entry_path = f"{record_path}.matched_source_entries[{entry_index}]"
                entry = _object(raw_entry, entry_path)
                for key in (
                    "surface",
                    "lemma",
                    "morphology",
                    "translation",
                    "transliteration",
                ):
                    if key in entry:
                        _string(entry[key], f"{entry_path}.{key}", nullable=True)


def validate_packet(value: object) -> dict[str, Any]:
    packet = _object(value, "packet")
    schema_version = _required(packet, "schema_version", "packet")
    if schema_version != SUPPORTED_SCHEMA_VERSION:
        raise EvidenceReviewError(
            "지원하지 않는 Evidence Packet schema_version: "
            f"{schema_version!r}; supported={SUPPORTED_SCHEMA_VERSION}"
        )

    tool = _object(_required(packet, "tool", "packet"), "packet.tool")
    tool_name = _string(
        _required(tool, "name", "packet.tool"), "packet.tool.name"
    )
    if tool_name != EXPECTED_TOOL_NAME:
        raise EvidenceReviewError(f"지원하지 않는 Evidence Packet tool: {tool_name!r}")

    target = _object(_required(packet, "target", "packet"), "packet.target")
    for key in ("normalized_strong", "language"):
        _string(_required(target, key, "packet.target"), f"packet.target.{key}")
    for key in ("canonical_headword", "transliteration"):
        _string(
            _required(target, key, "packet.target"),
            f"packet.target.{key}",
            nullable=True,
        )
    projections = _list(
        _required(target, "existing_reshet_projection", "packet.target"),
        "packet.target.existing_reshet_projection",
    )
    for projection_index, raw_projection in enumerate(projections):
        projection_path = f"packet.target.existing_reshet_projection[{projection_index}]"
        projection = _object(raw_projection, projection_path)
        if "word_note" in projection:
            _string(
                projection["word_note"],
                f"{projection_path}.word_note",
                nullable=True,
            )
        expressions = _list(
            _required(projection, "expressions", projection_path),
            f"{projection_path}.expressions",
        )
        meanings = _list(
            _required(projection, "meanings", projection_path),
            f"{projection_path}.meanings",
        )
        for expression_index, raw_expression in enumerate(expressions):
            expression_path = f"{projection_path}.expressions[{expression_index}]"
            expression = _object(raw_expression, expression_path)
            _string(
                _required(expression, "spelling", expression_path),
                f"{expression_path}.spelling",
            )
            if "transliteration" in expression:
                _string(
                    expression["transliteration"],
                    f"{expression_path}.transliteration",
                    nullable=True,
                )
        for meaning_index, raw_meaning in enumerate(meanings):
            meaning_path = f"{projection_path}.meanings[{meaning_index}]"
            meaning = _object(raw_meaning, meaning_path)
            _string(
                _required(meaning, "meaning", meaning_path),
                f"{meaning_path}.meaning",
            )

    completion = _object(
        _required(target, "completion_gate", "packet.target"),
        "packet.target.completion_gate",
    )
    _string(
        _required(completion, "state", "packet.target.completion_gate"),
        "packet.target.completion_gate.state",
    )
    if "interpretation" in completion:
        _string(
            completion["interpretation"],
            "packet.target.completion_gate.interpretation",
        )

    if "source_meanings" in target:
        source_meanings = _list(
            target["source_meanings"], "packet.target.source_meanings"
        )
        for index, raw_meaning in enumerate(source_meanings):
            path = f"packet.target.source_meanings[{index}]"
            meaning = _object(raw_meaning, path)
            _string(_required(meaning, "role", path), f"{path}.role")
            _string(_required(meaning, "text", path), f"{path}.text")

    if "lexical_reference" in packet:
        lexical_reference = _object(
            packet["lexical_reference"], "packet.lexical_reference"
        )
        for key in ("source_id", "scode", "selection_policy"):
            _string(
                _required(lexical_reference, key, "packet.lexical_reference"),
                f"packet.lexical_reference.{key}",
            )
        for key in ("description", "warning"):
            _string(
                _required(lexical_reference, key, "packet.lexical_reference"),
                f"packet.lexical_reference.{key}",
                nullable=True,
            )
        _integer(
            _required(
                lexical_reference, "exact_row_count", "packet.lexical_reference"
            ),
            "packet.lexical_reference.exact_row_count",
        )

    direct_references = _list(
        _required(packet, "direct_references", "packet"),
        "packet.direct_references",
    )
    for index, raw_reference in enumerate(direct_references):
        path = f"packet.direct_references[{index}]"
        reference = _object(raw_reference, path)
        _string(
            _required(reference, "normalized_strong", path),
            f"{path}.normalized_strong",
            nullable=True,
        )
        _string(_required(reference, "raw_reference", path), f"{path}.raw_reference")
        if "warning" in reference:
            _string(reference["warning"], f"{path}.warning", nullable=True)

    strong_window = _object(
        _required(packet, "strong_window", "packet"), "packet.strong_window"
    )
    window_items = _list(
        _required(strong_window, "items", "packet.strong_window"),
        "packet.strong_window.items",
    )
    for index, raw_item in enumerate(window_items):
        path = f"packet.strong_window.items[{index}]"
        item = _object(raw_item, path)
        _string(_required(item, "strong", path), f"{path}.strong")
        _boolean(_required(item, "present", path), f"{path}.present")
        _string(
            _required(item, "headword", path), f"{path}.headword", nullable=True
        )
        _boolean(
            _required(item, "direct_reference_from_target", path),
            f"{path}.direct_reference_from_target",
        )
        source_meanings = _list(
            _required(item, "source_meanings", path), f"{path}.source_meanings"
        )
        for meaning_index, raw_meaning in enumerate(source_meanings):
            meaning_path = f"{path}.source_meanings[{meaning_index}]"
            meaning = _object(raw_meaning, meaning_path)
            _string(
                _required(meaning, "text", meaning_path), f"{meaning_path}.text"
            )

    summary = _object(_required(packet, "summary", "packet"), "packet.summary")
    _integer(
        _required(summary, "canonical_occurrence_count", "packet.summary"),
        "packet.summary.canonical_occurrence_count",
    )
    _integer(
        _required(summary, "canonical_verse_count", "packet.summary"),
        "packet.summary.canonical_verse_count",
    )
    translation_expressions = _object(
        _required(summary, "translation_expressions", "packet.summary"),
        "packet.summary.translation_expressions",
    )
    scope = _object(packet.get("scope", {}), "packet.scope")
    canonical_only = scope.get("canonical_only") is True
    if canonical_only and ("lexical_reference" in packet or translation_expressions
                           or summary.get("local_join") != {}):
        raise EvidenceReviewError("원자료 전용 패킷에 참고 자료 혼입")
    sources = () if canonical_only else LOCAL_SOURCE_ORDER
    for source_id, _ in sources:
        rows = _list(
            _required(
                translation_expressions,
                source_id,
                "packet.summary.translation_expressions",
            ),
            f"packet.summary.translation_expressions.{source_id}",
        )
        for row_index, raw_row in enumerate(rows):
            row_path = (
                f"packet.summary.translation_expressions.{source_id}[{row_index}]"
            )
            row = _object(raw_row, row_path)
            _string(_required(row, "value", row_path), f"{row_path}.value")
            _integer(_required(row, "count", row_path), f"{row_path}.count")

    occurrences = _list(
        _required(packet, "canonical_occurrences", "packet"),
        "packet.canonical_occurrences",
    )
    if len(occurrences) != summary["canonical_occurrence_count"]:
        raise EvidenceReviewError(
            "canonical_occurrences 길이와 summary.canonical_occurrence_count가 다름"
        )
    for occurrence_index, raw_occurrence in enumerate(occurrences):
        occurrence_path = f"packet.canonical_occurrences[{occurrence_index}]"
        occurrence = _object(raw_occurrence, occurrence_path)
        for key in (
            "canonical_verse_key",
            "surface",
            "lemma",
            "morphology",
            "normalized_standard_strong",
        ):
            _string(
                _required(occurrence, key, occurrence_path),
                f"{occurrence_path}.{key}",
                nullable=key == "normalized_standard_strong",
            )
        warnings = _validate_string_list(
            _required(occurrence, "warnings", occurrence_path),
            f"{occurrence_path}.warnings",
        )
        if not isinstance(warnings, list):  # pragma: no cover - helper contract
            raise AssertionError("warnings validation failed")
        if "source_base_verse_key" in occurrence:
            _string(
                occurrence["source_base_verse_key"],
                f"{occurrence_path}.source_base_verse_key",
            )
        if "source_reference_raw" in occurrence:
            _string(
                occurrence["source_reference_raw"],
                f"{occurrence_path}.source_reference_raw",
            )
        if "source_reference_alternates" in occurrence:
            alternates = _list(
                occurrence["source_reference_alternates"],
                f"{occurrence_path}.source_reference_alternates",
            )
            for alternate_index, raw_alternate in enumerate(alternates):
                alternate_path = (
                    f"{occurrence_path}.source_reference_alternates"
                    f"[{alternate_index}]"
                )
                alternate = _object(raw_alternate, alternate_path)
                for key in ("kind", "raw_reference", "parse_status"):
                    _string(
                        _required(alternate, key, alternate_path),
                        f"{alternate_path}.{key}",
                    )
                _string(
                    _required(alternate, "verse_key", alternate_path),
                    f"{alternate_path}.verse_key",
                    nullable=True,
                )
                if "suffix" in alternate:
                    _string(alternate["suffix"], f"{alternate_path}.suffix")
        for key in ("source_reference_conflict", "source_reference_ambiguous"):
            if key in occurrence:
                _boolean(occurrence[key], f"{occurrence_path}.{key}")
        local_references = _object(
            _required(occurrence, "local_references", occurrence_path),
            f"{occurrence_path}.local_references",
        )
        if canonical_only and local_references:
            raise EvidenceReviewError("원자료 전용 용례에 참고 자료 혼입")
        for source_id, _ in sources:
            _validate_local_reference(
                _required(local_references, source_id, f"{occurrence_path}.local_references"),
                f"{occurrence_path}.local_references.{source_id}",
            )

    provenance = _object(
        _required(packet, "provenance", "packet"), "packet.provenance"
    )
    for key in ("strong_sources", "occurrence_sources", "local_reference_sources"):
        _list(_required(provenance, key, "packet.provenance"), f"packet.provenance.{key}")
    if canonical_only and (provenance["local_reference_sources"]
                           or provenance.get("local_sources_argument") is not None):
        raise EvidenceReviewError("원자료 전용 패킷에 참고 경로 혼입")
    work_database = _object(
        _required(provenance, "work_database", "packet.provenance"),
        "packet.provenance.work_database",
    )
    _boolean(
        _required(work_database, "unchanged", "packet.provenance.work_database"),
        "packet.provenance.work_database.unchanged",
    )
    return packet


def validate_relation_context(
    value: object,
    *,
    expected_target: str | None = None,
) -> dict[str, Any]:
    context = _object(value, "relation_context")
    if context.get("schema_version") != 1:
        raise EvidenceReviewError(
            "지원하지 않는 relation context schema_version: "
            f"{context.get('schema_version')!r}"
        )
    target = _object(
        _required(context, "target", "relation_context"),
        "relation_context.target",
    )
    normalized = _string(
        _required(target, "normalized_strong", "relation_context.target"),
        "relation_context.target.normalized_strong",
    )
    if expected_target is not None and normalized != expected_target:
        raise EvidenceReviewError(
            "Evidence Packet과 relation context target 불일치: "
            f"{expected_target} != {normalized}"
        )
    for key in ("status", "preparation"):
        _string(
            _required(target, key, "relation_context.target"),
            f"relation_context.target.{key}",
        )
    disposition = target.get("disposition")
    if disposition is not None:
        disposition_object = _object(
            disposition, "relation_context.target.disposition"
        )
        for key in ("status", "reason", "reopen_condition"):
            _string(
                _required(
                    disposition_object, key, "relation_context.target.disposition"
                ),
                f"relation_context.target.disposition.{key}",
            )

    relations = _list(
        _required(context, "relations", "relation_context"),
        "relation_context.relations",
    )
    for index, raw_relation in enumerate(relations):
        path = f"relation_context.relations[{index}]"
        relation = _object(raw_relation, path)
        for key in (
            "from_strong",
            "to_strong",
            "node_direction",
            "source",
            "source_container",
            "related_strong",
            "related_status",
            "related_preparation",
        ):
            _string(_required(relation, key, path), f"{path}.{key}")
        for key in ("relation_wording", "source_text", "reference_context"):
            _string(
                _required(relation, key, path),
                f"{path}.{key}",
                nullable=True,
            )
        evidence_rows = _list(
            _required(relation, "reference_evidence", path),
            f"{path}.reference_evidence",
        )
        for evidence_index, raw_evidence in enumerate(evidence_rows):
            evidence_path = f"{path}.reference_evidence[{evidence_index}]"
            evidence = _object(raw_evidence, evidence_path)
            _string(
                _required(evidence, "source_container", evidence_path),
                f"{evidence_path}.source_container",
            )
            _string(
                _required(evidence, "reference_context", evidence_path),
                f"{evidence_path}.reference_context",
            )
            _integer(
                _required(evidence, "source_order", evidence_path),
                f"{evidence_path}.source_order",
            )
    return context


def load_packet(path: Path) -> dict[str, Any]:
    try:
        raw = path.read_text(encoding="utf-8")
    except (OSError, UnicodeError) as error:
        raise EvidenceReviewError(f"Evidence Packet을 읽을 수 없음: {path}: {error}") from error
    try:
        value = json.loads(raw)
    except json.JSONDecodeError as error:
        raise EvidenceReviewError(f"Evidence Packet JSON parsing 실패: {error}") from error
    return validate_packet(value)


def load_relation_context(path: Path) -> dict[str, Any]:
    try:
        raw = path.read_text(encoding="utf-8")
    except (OSError, UnicodeError) as error:
        raise EvidenceReviewError(
            f"relation context를 읽을 수 없음: {path}: {error}"
        ) from error
    try:
        value = json.loads(raw)
    except json.JSONDecodeError as error:
        raise EvidenceReviewError(
            f"relation context JSON parsing 실패: {error}"
        ) from error
    return validate_relation_context(value)


def _single_line_text(value: object, *, empty: str = "—") -> str:
    if value is None:
        return empty
    text = " ".join(str(value).split())
    if not text:
        return empty
    return text


def _inline(value: object, *, empty: str = "—") -> str:
    text = _single_line_text(value, empty=empty)
    return (
        text.replace("\\", "\\\\")
        .replace("&", "&amp;")
        .replace("<", "&lt;")
        .replace(">", "&gt;")
        .replace("|", "\\|")
        .replace("`", "\\`")
    )


def _html_inline(value: object, *, empty: str = "—") -> str:
    return (
        _single_line_text(value, empty=empty)
        .replace("&", "&amp;")
        .replace("<", "&lt;")
        .replace(">", "&gt;")
    )


def _short_gloss(value: object, limit: int = 80) -> str:
    text = _inline(value)
    if len(text) <= limit:
        return text
    return text[: limit - 1].rstrip() + "…"


def _joined(values: list[object]) -> str:
    rendered = [_inline(value) for value in values if value is not None and str(value)]
    return " / ".join(rendered) if rendered else "—"


def _reference_only_plain_text(value: object) -> str:
    if value is None:
        return "—"
    text = re.sub(r"(?i)<br\s*/?>", "\n", str(value))
    text = re.sub(r"(?i)</?(?:font|num)\b[^>]*>", "", text)
    text = html.unescape(text)
    lines = [" ".join(line.split()) for line in text.splitlines()]
    return "\n".join(line for line in lines if line) or "—"


def _reshet_expressions(target: dict[str, Any]) -> list[str]:
    values: list[str] = []
    for projection in target["existing_reshet_projection"]:
        for expression in projection["expressions"]:
            spelling = expression["spelling"]
            transliteration = expression.get("transliteration")
            if transliteration:
                values.append(f"{spelling} ({transliteration})")
            else:
                values.append(spelling)
    return values


def _reshet_meanings(target: dict[str, Any]) -> list[str]:
    return [
        meaning["meaning"]
        for projection in target["existing_reshet_projection"]
        for meaning in projection["meanings"]
    ]


def _reshet_notes(target: dict[str, Any]) -> list[str]:
    return [
        str(projection["word_note"])
        for projection in target["existing_reshet_projection"]
        if projection.get("word_note") is not None
    ]


def _direct_reference_label(reference: dict[str, Any]) -> str:
    normalized = reference["normalized_strong"]
    if normalized is not None:
        return str(normalized)
    warning = reference.get("warning")
    suffix = f" [{warning}]" if warning else ""
    return f"raw:{reference['raw_reference']}{suffix}"


def _first_source_gloss(item: dict[str, Any]) -> str:
    for meaning in item["source_meanings"]:
        text = meaning["text"]
        if text:
            return _short_gloss(text)
    return "—"


def _compact_reference(reference: dict[str, Any], source_id: str) -> str:
    if reference["status"] == "manual_review_required":
        return "manual_review_required"
    if reference["status"] == "unmatched":
        return "unmatched"
    values: list[str] = []
    for record in reference["records"]:
        if source_id == "original_language_analysis":
            entries = record.get("matched_source_entries", [])
            entry_values = [
                entry.get("translation")
                for entry in entries
                if entry.get("translation")
            ]
            if entry_values:
                values.extend(entry_values)
                continue
        values.extend(record["matched_translation_tokens"])
    return _joined(values)


def _source_reference_alternate_label(alternate: dict[str, Any]) -> str:
    kind = str(alternate["kind"])
    raw_reference = str(alternate["raw_reference"])
    verse_key = alternate.get("verse_key")
    parse_status = str(alternate["parse_status"])
    if isinstance(verse_key, str):
        return f"{kind}: {verse_key} (raw {raw_reference})"
    return f"{kind}: {raw_reference} [{parse_status}]"


def _verified_strong_sources(provenance: dict[str, Any]) -> bool:
    sources = provenance["strong_sources"]
    return bool(sources) and all(source.get("hash_verified") is True for source in sources)


def _verified_occurrence_sources(provenance: dict[str, Any]) -> bool:
    sources = provenance["occurrence_sources"]
    files = [raw_file for source in sources for raw_file in source.get("files", [])]
    return bool(files) and all(raw_file.get("hash_verified") is True for raw_file in files)


def _verified_local_sources(provenance: dict[str, Any]) -> bool:
    sources = provenance["local_reference_sources"]
    return bool(sources) and all(source.get("hash_verified") is True for source in sources)


def _yes_no(value: bool) -> str:
    return "yes" if value else "no"


def _render_target(lines: list[str], packet: dict[str, Any]) -> None:
    target = packet["target"]
    summary = packet["summary"]
    completion = target["completion_gate"]
    strong = _inline(target["normalized_strong"])
    headword = _inline(target["canonical_headword"])
    lines.extend(
        [
            f"# {strong} {headword}".rstrip(),
            "",
            f"- 음역: {_inline(target['transliteration'])}",
            f"- 언어: {_inline(target['language'])}",
            "- 성경 출현: "
            f"{summary['canonical_occurrence_count']}회 / "
            f"{summary['canonical_verse_count']}절",
            f"- 현재 Reshet 표현: {_joined(_reshet_expressions(target))}",
            f"- 현재 Reshet 의미: {_joined(_reshet_meanings(target))}",
            f"- 현재 Reshet 비고: {_joined(_reshet_notes(target))}",
            f"- 완료 상태: `{_inline(completion['state'])}`",
        ]
    )
    if completion.get("interpretation"):
        lines.append(f"- 완료 상태 해석: {_inline(completion['interpretation'])}")
    direct = [_direct_reference_label(row) for row in packet["direct_references"]]
    lines.append(f"- 직접 참조: {_joined(direct)}")


def _render_lexical_evidence(lines: list[str], packet: dict[str, Any]) -> None:
    target = packet["target"]
    meanings = target.get("source_meanings", [])
    lines.extend(
        [
            "",
            "## Lexical source 근거",
            "",
            "### Canonical Strong source",
            "",
            f"- source disposition: `{_inline(target.get('source_disposition'))}`",
        ]
    )
    if meanings:
        lines.extend(["", "| source role | 원문 |", "|---|---|"])
        for meaning in meanings:
            lines.append(
                f"| {_inline(meaning.get('role'))} | {_inline(meaning.get('text'))} |"
            )
    else:
        lines.extend(["", "표시할 canonical source meaning/usage가 없음."])

    lexical_reference = packet.get("lexical_reference")
    lines.extend(
        [
            "",
            "### Reference-only lexical 자료",
            "",
            "> 이 자료는 human reference이며 canonical semantic evidence로 승격하지 않는다.",
        ]
    )
    if isinstance(lexical_reference, dict):
        description = _reference_only_plain_text(
            lexical_reference.get("description")
        )
        lines.extend(
            [
                f"- 상태: `reference-only`",
                f"- source: `{_inline(lexical_reference.get('source_id'))}`",
                f"- scode: `{_inline(lexical_reference.get('scode'))}`",
                "- 설명: exact row의 표시용 markup만 정리한 derivative",
                f"- warning: {_inline(lexical_reference.get('warning'))}",
                f"- 선택 정책: {_inline(lexical_reference.get('selection_policy'))}",
                "",
                "<details>",
                "<summary>reference-only 설명 펼치기</summary>",
                "",
                f"<pre>{html.escape(description)}</pre>",
                "",
                "</details>",
            ]
        )
    else:
        lines.append("Packet에 reference-only lexical 자료가 없음.")


def _render_relation_context(
    lines: list[str], relation_context: dict[str, Any]
) -> None:
    target = relation_context["target"]
    disposition = target.get("disposition")
    lines.extend(
        [
            "",
            "## Lexical relation context",
            "",
            "> 아래 문구는 canonical source의 research discovery evidence다. semantic relation type이나 DB assertion으로 자동 변환하지 않는다.",
            "",
            f"- cluster 상태: `{_inline(target['status'])}`",
            f"- preparation 상태: `{_inline(target['preparation'])}`",
            f"- disposition: `{_inline(disposition.get('status') if isinstance(disposition, dict) else None)}`",
        ]
    )
    if isinstance(disposition, dict):
        lines.extend(
            [
                f"- hold 사유: {_inline(disposition.get('reason'))}",
                f"- reopen 조건: {_inline(disposition.get('reopen_condition'))}",
            ]
        )
    lines.extend(
        [
            "",
            "| 방향 | canonical edge | source/container | compact wording | reference context | related 상태 |",
            "|---|---|---|---|---|---|",
        ]
    )
    relations = relation_context["relations"]
    if not relations:
        lines.append("| — | — | — | — | relation evidence 없음 | — |")
        return
    for relation in relations:
        evidence_rows = relation["reference_evidence"] or [
            {
                "source_container": relation["source_container"],
                "reference_context": relation["reference_context"],
                "source_order": 0,
            }
        ]
        for occurrence in evidence_rows:
            source_label = (
                f"{relation['source']} / {occurrence['source_container']} "
                f"#{occurrence['source_order']}"
            )
            related = (
                f"{relation['related_strong']}: {relation['related_status']} / "
                f"{relation['related_preparation']}"
            )
            lines.append(
                "| "
                f"{_inline(relation['node_direction'])} | "
                f"{_inline(relation['from_strong'])} → {_inline(relation['to_strong'])} | "
                f"{_inline(source_label)} | "
                f"{_inline(relation['relation_wording'])} | "
                f"{_inline(occurrence['reference_context'])} | "
                f"{_inline(related)} |"
            )


def _render_strong_window(lines: list[str], packet: dict[str, Any]) -> None:
    lines.extend(
        [
            "",
            "## Strong ±10",
            "",
            "> 번호 인접성은 relation을 의미하지 않는다. source gloss는 표 읽기를 위해 짧게 표시한다.",
            "",
            "| Strong | 표제어 | 간단 source gloss | direct |",
            "|---|---|---|---|",
        ]
    )
    for item in packet["strong_window"]["items"]:
        lines.append(
            "| "
            f"{_inline(item['strong'])} | "
            f"{_inline(item['headword'])} | "
            f"{_first_source_gloss(item)} | "
            f"{'✓' if item['direct_reference_from_target'] else '—'} |"
        )


def _render_translation_frequencies(lines: list[str], packet: dict[str, Any]) -> None:
    expressions = packet["summary"]["translation_expressions"]
    lines.extend(
        [
            "",
            "## 번역 표현 빈도",
            "",
            "> packet의 raw matched expression을 그대로 집계한 값이다. 형태를 합치거나 meaning 빈도로 해석하지 않는다.",
        ]
    )
    for source_id, label in LOCAL_SOURCE_ORDER:
        lines.extend(["", f"### {label}", ""])
        if source_id == "korean_new_translation":
            lines.append("자동 target 표현 집계 N/A — verse-level reference only")
            continue
        rows = expressions[source_id]
        if not rows:
            lines.append("집계된 target 표현 없음.")
            continue
        lines.extend(["| 표현 | 횟수 |", "|---|---:|"])
        for row in rows:
            lines.append(f"| {_inline(row['value'])} | {row['count']} |")


def _render_occurrence_table(lines: list[str], packet: dict[str, Any]) -> None:
    lines.extend(
        [
            "",
            "## Occurrence 비교표",
            "",
            "| source verse | 원어형 | 형태 | 개역개정 | 개역한글 | KJV | 원전분해 |",
            "|---|---|---|---|---|---|---|",
        ]
    )
    for occurrence in packet["canonical_occurrences"]:
        references = occurrence["local_references"]
        values = [
            _compact_reference(references[source_id], source_id)
            for source_id, _ in COMPACT_SOURCE_ORDER
        ]
        lines.append(
            "| "
            f"[[#{_inline(occurrence['canonical_verse_key'])}]] | "
            f"{_inline(occurrence['surface'])} | "
            f"{_inline(occurrence['morphology'])} | "
            + " | ".join(values)
            + " |"
        )


def _verse_cell(value: object) -> str:
    return re.sub(r"([*\[\]_~])", r"\\\1", _inline(value))


def _render_source_rows(
    lines: list[str], source_id: str, label: str, reference: dict[str, Any]
) -> None:
    status = _inline(reference["status"])
    if not reference["records"]:
        lines.append(f"| {label} | — | — | — | {status} |")
        return
    for record in reference["records"]:
        if source_id == "korean_new_translation":
            expression = "N/A — 구절 단위 참고"
        else:
            tokens = record["matched_translation_tokens"]
            expression = " / ".join(map(_verse_cell, tokens)) or "—"
        lines.append(
            f"| {label} | {_inline(record['source_verse_key'])} | "
            f"{_verse_cell(record['full_verse'])} | {expression} | {status} |"
        )


def _render_source_lookup(
    lines: list[str], label: str, reference: dict[str, Any]
) -> None:
    lookup_key = reference.get(
        "target_lookup_verse_key", reference["requested_canonical_verse_key"]
    )
    selection_reason = reference.get(
        "reference_selection_reason", "legacy_canonical_key"
    )
    reference_profile = reference.get("target_reference_profile", "unspecified")
    manual_review = reference.get(
        "manual_review_required",
        reference["status"] == "manual_review_required",
    )
    lookup = _html_inline(lookup_key, empty="N/A — 자동 lookup 생략")
    lines.append(
        f"<li><strong>{_html_inline(label)}</strong> · "
        f"프로필: <code>{_html_inline(reference_profile)}</code> · "
        f"선택한 lookup reference: <code>{lookup}</code> · "
        f"선택 근거: <code>{_html_inline(selection_reason)}</code> · "
        f"manual review: {_yes_no(manual_review)}</li>"
    )


def _render_source_entries(
    lines: list[str], label: str, reference: dict[str, Any]
) -> None:
    for record in reference["records"]:
        entries = record.get("matched_source_entries", [])
        for index, entry in enumerate(entries, 1):
            parts = [
                f"표면형={_html_inline(entry.get('surface'))}",
                f"lemma={_html_inline(entry.get('lemma'))}",
                f"음역={_html_inline(entry.get('transliteration'))}",
                f"형태={_html_inline(entry.get('morphology'))}",
                f"번역={_html_inline(entry.get('translation'))}",
            ]
            lines.append(
                f"<li>{_html_inline(label)} {_html_inline(record['source_verse_key'])} "
                f"대응 항목 {index} · " + " · ".join(parts) + "</li>"
            )


def _source_reference_groups(
    occurrences: list[dict[str, Any]], source_id: str
) -> list[tuple[dict[str, Any], list[int]]]:
    groups: list[tuple[dict[str, Any], list[int]]] = []
    for index, occurrence in enumerate(occurrences, 1):
        reference = occurrence["local_references"][source_id]
        for previous, indexes in groups:
            if reference == previous:
                indexes.append(index)
                break
        else:
            groups.append((reference, [index]))
    return groups


def _render_verse_tokens(
    lines: list[str], verse: str, occurrences: list[dict[str, Any]]
) -> None:
    for index, occurrence in enumerate(occurrences, 1):
        lines.append(
            f"- 원어형 {index} · {_inline(occurrence['surface'])} · "
            f"lemma {_inline(occurrence['lemma'])} · "
            f"형태 {_inline(occurrence['morphology'])} · "
            f"{_inline(occurrence['normalized_standard_strong'])}"
        )
        base = occurrence.get("source_base_verse_key", verse)
        raw = occurrence.get("source_reference_raw")
        raw_label = f" (raw {_inline(raw)})" if raw else ""
        lines.append(f"  - 원자료 장절 · {_inline(base)}{raw_label}")
        alternates = [
            _source_reference_alternate_label(alternate)
            for alternate in occurrence.get("source_reference_alternates", [])
        ]
        if alternates:
            lines.append(f"  - source-provided alternates: {_joined(alternates)}")
        if occurrence["warnings"]:
            lines.append(f"  - 경고 · {_joined(occurrence['warnings'])}")


def _render_occurrence_details(lines: list[str], packet: dict[str, Any]) -> None:
    lines.extend(["", "## Occurrence 상세", ""])
    verses: dict[str, list[dict[str, Any]]] = {}
    for occurrence in packet["canonical_occurrences"]:
        verses.setdefault(occurrence["canonical_verse_key"], []).append(occurrence)
    if not verses:
        lines.append("표시할 정본 구절이 없다.")
        return

    canonical_only = packet.get("scope", {}).get("canonical_only")
    if not canonical_only:
        lines.append("비교표의 장절 링크를 누르면 구절별 판본 대조표로 이동한다.")
    for verse, occurrences in verses.items():
        lines.extend(["", f"### {_inline(verse)}", ""])
        _render_verse_tokens(lines, verse, occurrences)
        if canonical_only:
            continue
        lines.extend(
            [
                "",
                "| 자료 | 판본 장절 | 본문 | 대응 표현 | 대조 상태 |",
                "|---|---|---|---|---|",
            ]
        )
        lookup_details: list[str] = []
        for source_id, label in LOCAL_SOURCE_ORDER:
            groups = _source_reference_groups(occurrences, source_id)
            for reference, indexes in groups:
                row_label = label
                if len(groups) > 1:
                    numbers = ", ".join(map(str, indexes))
                    row_label = f"{label} (원어형 {numbers})"
                _render_source_rows(lines, source_id, row_label, reference)
                _render_source_lookup(lookup_details, row_label, reference)
                if source_id == "original_language_analysis":
                    _render_source_entries(lookup_details, row_label, reference)
        lines.extend(
            [
                "",
                "<details>",
                "<summary>판본 대조 근거</summary>",
                "<ul>",
                *lookup_details,
                "</ul>",
                "</details>",
            ]
        )


def _render_provenance(lines: list[str], packet: dict[str, Any]) -> None:
    provenance = packet["provenance"]
    work_database = provenance["work_database"]
    work_unchanged = work_database["unchanged"] is True
    if "sha256_before" in work_database and "sha256_after" in work_database:
        work_unchanged = work_unchanged and (
            work_database["sha256_before"] == work_database["sha256_after"]
        )
    lines.extend(
        [
            "",
            "## Provenance",
            "",
            f"- Evidence Packet schema: `{packet['schema_version']}`",
            "- Strong source verified: "
            f"{_yes_no(_verified_strong_sources(provenance))}",
            "- Occurrence source verified: "
            f"{_yes_no(_verified_occurrence_sources(provenance))}",
            "- Local reference source hashes verified: "
            + ("해당 없음" if packet.get("scope", {}).get("canonical_only")
               else _yes_no(_verified_local_sources(provenance))),
            f"- Work DB unchanged: {_yes_no(work_unchanged)}",
            "",
            "> 이 Review는 사람이 읽기 위한 파생 view다. 전체 machine-readable evidence와 정확한 provenance는 입력 JSON을 참조한다.",
        ]
    )


def render_review(
    value: object,
    relation_context: object | None = None,
) -> str:
    packet = validate_packet(value)
    validated_relation_context = (
        validate_relation_context(
            relation_context,
            expected_target=packet["target"]["normalized_strong"],
        )
        if relation_context is not None
        else None
    )
    lines: list[str] = []
    _render_target(lines, packet)
    _render_lexical_evidence(lines, packet)
    if validated_relation_context is not None:
        _render_relation_context(lines, validated_relation_context)
    _render_strong_window(lines, packet)
    if packet.get("scope", {}).get("canonical_only"):
        lines.insert(1, "\n> 원자료 전용 · 로컬 사전, 번역 대조, 원전분해 및 번역 표현 집계를 제외했습니다. 사람이 근거를 검토해야 합니다.")
    else:
        _render_translation_frequencies(lines, packet)
        _render_occurrence_table(lines, packet)
    _render_occurrence_details(lines, packet)
    _render_provenance(lines, packet)
    return "\n".join(lines) + "\n"


def serialize_review(
    value: object,
    relation_context: object | None = None,
) -> bytes:
    return render_review(value, relation_context).encode("utf-8")


def write_review_file(
    evidence_packet_path: Path, output_path: Path, output: bytes
) -> None:
    if evidence_packet_path.resolve() == output_path.resolve():
        raise EvidenceReviewError(
            "Evidence Packet 입력 파일과 Review 출력 파일은 달라야 함"
        )
    try:
        output_path.write_bytes(output)
    except OSError as error:
        raise EvidenceReviewError(
            f"Markdown Review 파일을 쓸 수 없음: {output_path}: {error}"
        ) from error


def build_parser() -> argparse.ArgumentParser:
    parser = argparse.ArgumentParser(
        description="Evidence Packet JSON을 결정적인 Markdown Review로 렌더링합니다."
    )
    parser.add_argument("evidence_packet", type=Path, help="Evidence Packet JSON 경로")
    parser.add_argument(
        "--output",
        type=Path,
        help="PowerShell 변환을 거치지 않고 UTF-8 Markdown을 직접 기록할 경로",
    )
    parser.add_argument(
        "--relation-context",
        type=Path,
        help="선택형 node-centered lexical relation JSON 경로",
    )
    return parser


def main(argv: list[str] | None = None) -> int:
    args = build_parser().parse_args(argv)
    try:
        packet = load_packet(args.evidence_packet)
        relation_context = (
            load_relation_context(args.relation_context)
            if args.relation_context is not None
            else None
        )
        output = serialize_review(packet, relation_context)
    except EvidenceReviewError as error:
        sys.stderr.reconfigure(encoding="utf-8", errors="strict", newline="\n")
        print(f"오류: {error}", file=sys.stderr)
        return 2
    if args.output is None:
        sys.stdout.buffer.write(output)
    else:
        try:
            write_review_file(args.evidence_packet, args.output, output)
        except EvidenceReviewError as error:
            sys.stderr.reconfigure(encoding="utf-8", errors="strict", newline="\n")
            print(f"오류: {error}", file=sys.stderr)
            return 2
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
