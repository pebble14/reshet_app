"""원자료 전용 조회. 임시 DB와 가상 원문만 사용한다."""
from contextlib import redirect_stderr
from copy import deepcopy
import io
import json
from types import SimpleNamespace
import unittest
from unittest.mock import patch

import biblical_research_evidence_packet as ev
import biblical_research_evidence_review as review
import research_environment as env
import semantic_research_batch as batch
import test_research_environment as fixtures


class CanonicalTest(unittest.TestCase):
    def setUp(self):
        self.fixture = f = fixtures.EnvironmentTest()
        f.setUp()
        self.addCleanup(f.doCleanups)
        self.out = f.base / "Reports" / "trial"
        self.cli = ["H100", "--canonical-only", "--environment", str(f.cfg)]

    def test_binding(self):
        for tool, kind, options in [(ev, "packet", []),
                                     (batch, "batch", ["--output-dir", str(self.out)])]:
            args = tool.build_parser().parse_args(self.cli + options)
            env.bind(args, kind)
            self.assertTrue(args.offline)
            self.assertEqual(args.work_db, self.fixture.db)
            self.assertIsNone(args.local_sources)

    def test_explicit_choice(self):
        with redirect_stderr(io.StringIO()):
            for args in (["H100"], self.cli + ["--local-sources", "other"]):
                with self.assertRaises(SystemExit):
                    ev.build_parser().parse_args(args)

    def test_no_override(self):
        for flag in ["--work-db", "--strong-manifest", "--occurrence-manifest",
                     "--local-manifest", "--cache-dir"]:
            args = ev.build_parser().parse_args(self.cli + [flag, str(self.out)])
            with self.assertRaises(ValueError):
                env.bind(args, "packet")
        args = batch.build_parser().parse_args(self.cli + ["--output-dir", str(self.fixture.port)])
        with self.assertRaises(ValueError):
            env.bind(args, "batch")

    def test_active_journal_and_unverified_local(self):
        args = ev.build_parser().parse_args(self.cli)
        journal = self.fixture.db.with_name("reshet_work.db-journal")
        journal.touch()
        with self.assertRaises(ValueError):
            env.bind(args, "packet")
        journal.unlink()
        args = ev.build_parser().parse_args(["H100", "--environment", str(self.fixture.cfg),
                                             "--local-sources", str(self.fixture.base)])
        with self.assertRaises(ValueError):
            env.bind(args, "packet")

    def test_separate_manifest_identity(self):
        self.sources()
        batch.run_batch(["H100"], local_sources=None, work_db=self.fixture.db, output_dir=self.out)
        old = (self.out / "00_research_state.json").read_bytes()
        # 비교 대상은 참고 자료 검사를 이미 마친 가상 실행이다.
        self.enterContext(patch.object(ev, "validate_local_sources", return_value=({}, [], [])))
        with self.assertRaises(batch.SemanticResearchBatchError):
            batch.run_batch(["H100"], local_sources=self.fixture.base, work_db=self.fixture.db,
                            output_dir=self.out, allow_fetch=False, resume=True)
        self.assertEqual((self.out / "00_research_state.json").read_bytes(), old)

    def sources(self):
        f = self.fixture
        self.before = ev.sha256_file(f.db)
        manifest = f.base / "fixture.json"
        manifest.write_text("{}", encoding="utf8")
        src = f.base / "virtual.xml"
        src.write_text('<lexicon><entry id="H0100"><source>a primitive root;</source></entry></lexicon>')
        entry = SimpleNamespace(forms=(), source_language_code="H", disposition="ready")
        spec = SimpleNamespace(id="virtual", parser_contract="oshb_wlc_osis_v1")
        occ = dict(canonical_verse_key="TEST.1.1", surface="시험", lemma="가상",
                   morphology="N", normalized_standard_strong="H0100", warnings=[])
        self.enterContext(patch.object(batch.approvals, "load", return_value=None))
        for name, value in {
            "load_strong_sources": ({"H0100": entry}, {"H": src}, [
                dict(language="H", id="virtual", file_path=src.name, commit="test", sha256=ev.sha256_file(src))]),
            "ensure_occurrence_sources": ({}, [spec], {"virtual": [src]}, [{"id": "virtual"}]),
            "parse_oshb_occurrences": ([occ], {}),
            "discover_approved_content_manifests": [manifest],
            "load_semantic_research_dispositions": [],
            "load_reshet_projection": ([], dict(sha256_after=self.before, unchanged=True)),
            "completion_gate_state": dict(state="source_only", evidence=[]),
        }.items():
            # 실제 로더처럼 호출마다 새 출처 목록을 만든다. 패킷의 파서 통계를 공유하지 않는다.
            self.enterContext(patch.object(ev, name, side_effect=lambda *a, v=value, **kw: deepcopy(v)))
        for name in ("validate_local_sources", "load_lexical_reference", "attach_local_references"):
            self.enterContext(patch.object(ev, name, side_effect=AssertionError(name)))

    def test_packet_and_review(self):
        self.sources()
        packet = ev.build_evidence_packet("H100", local_sources=None, work_db=self.fixture.db)
        self.assertEqual(packet["summary"]["canonical_occurrence_count"], 1)
        self.assertNotIn("lexical_reference", packet)
        self.assertFalse(ev.load_strong_sources.call_args.kwargs["allow_fetch"])
        self.assertIn("원자료 전용", review.render_review(packet))
        self.assertIn("시험", review.render_review(packet))
        packet["canonical_occurrences"][0]["local_references"]["other"] = {}
        with self.assertRaises(review.EvidenceReviewError):
            review.validate_packet(packet)

    def test_batch_and_resume(self):
        self.sources()
        options = dict(local_sources=None, work_db=self.fixture.db, output_dir=self.out)
        state = batch.run_batch(["H100"], **options)
        self.assertEqual(state["nodes"][0]["preparation"]["state"], "ready", state["nodes"])
        packet = json.loads(next(self.out.glob("*_evidence_packet.json")).read_bytes())
        self.assertTrue(packet["scope"]["canonical_only"])
        self.assertIn("원자료 전용", (self.out / "00_review_queue.md").read_text(encoding="utf8"))
        self.assertIn("원자료 전용", next(self.out.glob("*_review.md")).read_text(encoding="utf8"))
        batch.run_batch(["H100"], resume=True, **options)
        self.assertEqual(ev.sha256_file(self.fixture.db), self.before)
        self.assertFalse(state["source_fingerprints"]["local_reference_sources"])
