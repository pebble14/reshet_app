"""격리된 가상 자료만 사용한다."""
import argparse
import json
from pathlib import Path
import sqlite3
import tempfile
import unittest
from unittest.mock import patch

import research_environment as env
import research_approval_state as approval
import research_resume as resume
import semantic_progress_report as progress


class EnvironmentTest(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.base = Path(tmp.name).resolve()
        self.port = self.base / "Portable"
        self.db = self.port / "user_data/reshet_work.db"
        self.db.parent.mkdir(parents=True)
        self.cfg = self.base / "Config/research_environment.json"
        self.cfg.parent.mkdir()
        self.settings = dict(version=1, role="development", portable="Portable",
                             work_db="Portable/user_data/reshet_work.db",
                             cache="cache", reports="Reports", progress="Progress")
        self.write()
        (self.base / "cache").mkdir()
        (self.base / ".development-copy").touch()
        (self.port / "study.exe").touch()
        (self.port / "reshet.portable").touch()
        c = sqlite3.connect(self.db)
        for name in approval.TABLES | {"WORD_TABLE", "WORD_RELATION", "word_meaning_set", "CHANGE_HISTORY"}:
            c.execute(f'CREATE TABLE "{name}" (id TEXT)')
        c.commit()
        c.close()

    def write(self, **changes):
        self.cfg.write_text(json.dumps({**self.settings, **changes}), encoding="utf8")

    def test_all_entry_points_agree(self):
        (self.base / "verified").mkdir()
        self.write(verified_local_sources="verified")
        for kind in ("packet", "batch", "progress"):
            args = argparse.Namespace(work_db=None, cache_dir=None, environment=self.cfg,
                                      output_dir=None if kind == "progress" else self.base/"Reports/a",
                                      local_sources=self.base/"verified")
            env.bind(args, kind)
            self.assertEqual(args.work_db, self.db)
            self.assertEqual(args.cache_dir, self.base / "cache")

    def test_no_fallback_or_creation(self):
        self.db.unlink()
        with self.assertRaises(ValueError):
            env.resolve(self.cfg)
        self.assertFalse(self.db.exists())
        self.cfg.unlink()
        with self.assertRaises(FileNotFoundError):
            env.resolve(self.cfg)

    def test_marker(self):
        for f in (self.base / ".development-copy", self.port / "reshet.portable",
                  self.port / "study.exe"):
            f.unlink()
            with self.assertRaises(ValueError):
                env.resolve(self.cfg)
            f.touch()

    def test_role_version_and_locations(self):
        for changes in (dict(role="research"), dict(version=5), dict(work_db="data/reshet_seed.db"),
                        dict(progress="Portable/user_data"), dict(reports="../Reports")):
            self.write(**changes)
            with self.assertRaises(ValueError):
                env.resolve(self.cfg)
        self.write()
        with self.assertRaises(ValueError):
            env.resolve(self.cfg, self.base/"wrong.db")

    def test_alias_and_wal(self):
        alias = self.base / "copy.db"
        alias.hardlink_to(self.db)
        with self.assertRaises(ValueError):
            env.resolve(self.cfg)
        alias.unlink()
        for suffix in ("-wal", "-shm", "-journal"):
            side = Path(str(self.db) + suffix)
            side.touch()
            with self.assertRaises(ValueError):
                env.resolve(self.cfg)
            side.unlink()

    def test_schema(self):
        c = sqlite3.connect(self.db)
        c.execute("pragma user_version=99")
        with self.assertRaises(ValueError):
            env.resolve(self.cfg)
        c.execute("pragma user_version=0")
        c.execute("drop table RESEARCH_SOURCE")
        c.close()
        with self.assertRaises(ValueError):
            env.resolve(self.cfg)
        with self.assertRaises(ValueError):
            approval.load(self.db)

    def test_held_source_not_selected(self):
        with self.assertRaises(ValueError):
            env.bind(argparse.Namespace(environment=self.cfg, work_db=None,
                                        cache_dir=None, local_sources=self.base), "packet")

    def test_duplicate_and_missing(self):
        state = approval.Current({}, {"H0001": ["a", "b"]}, {}, {}, {}, {})
        self.assertEqual(state.gate("h1")["state"], "ambiguous")
        self.assertEqual(state.gate("G2")["state"], "missing")

    def test_invalid_undo(self):
        event = dict(decision_type="undo", id="1", source_type="direct", revision=1,
                     previous_decision_id=None, operation_json='{"word_id":"a","undo_target":"x"}')
        with self.assertRaisesRegex(ValueError, "취소"):
            approval.effective([event], dict(subject_type="meaning", word_id="a"), {}, {})

    def test_relation_resume(self):
        pair = ["GH01", "G1", "H2"]
        for data in ({"targets": [pair]}, {"groups": {"A": [pair]}}):
            words, pairs, unknown = resume.report_targets(data)
            self.assertEqual(words, ["G0001", "H0002"])
            self.assertEqual(pairs[0]["id"], "GH01")
            self.assertEqual(pairs[0]["group"], "A" if "groups" in data else None)
            self.assertFalse(unknown)

    def test_no_inferred_endpoints(self):
        self.assertEqual(resume.report_targets({"targets": ["GH14"], "direct": ["G1", "H2"]}),
                         ([], [], ["GH14"]))
        self.assertTrue(resume.report_targets({"targets": [
            ["GH01", "G1", "H2"], ["GH01", "G1", "H3"]]})[2])
        self.assertTrue(resume.report_targets({"groups": {"A": []}})[2])

    def test_resume_fingerprint(self):
        self.assertIsNone(resume.report_basis({"work": "missing"}))
        for data in ({"db": "a"*64}, {"work_db_sha256": "a"*64},
                     {"source_fingerprints":{"work_database":{"sha256": "a"*64}}}):
            self.assertEqual(resume.report_basis(data), "a"*64)

    def test_failed_refresh_restores_previous_outputs(self):
        names = [progress.JSON_FILENAME, progress.CSV_FILENAME, progress.MARKDOWN_FILENAME]
        for name in names:
            (self.base/name).write_bytes(b"previous")
        replace = progress._atomic_replace

        def write(path, content):
            if path.name == names[2]:
                raise OSError("fixture")
            replace(path, content)

        with patch.object(progress, "collect_progress_snapshot", return_value=({}, {})), \
             patch.object(progress, "render_csv", return_value=b"new"), \
             patch.object(progress, "render_markdown", return_value=b"new"), \
             patch.object(progress, "_atomic_replace", side_effect=write):
            with self.assertRaises(OSError):
                progress.generate_progress_report(self.base)
        for name in names:
            self.assertEqual((self.base/name).read_bytes(), b"previous")
