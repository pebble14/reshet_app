"""실제 2-3 시험본을 읽기 전용으로 대조한다. 실행법은 RESEARCH_APPROVAL_IMPORT.md 참고."""

import json
import os
from pathlib import Path
import sqlite3
import unittest

import research_approval_import as migration


class ImportGuardTest(unittest.TestCase):
    def test_existing_output_rejected_before_reading_input(self):
        with self.assertRaisesRegex(ValueError, "새 시험 폴더"):
            migration.import_copy(Path("unused"), Path.cwd())

    def test_cannot_create_trial_under_input(self):
        with self.assertRaisesRegex(ValueError, "외부"):
            migration.import_copy(Path.cwd(), Path.cwd() / "invalid-trial")

    def test_meaning_identity_ignores_surrogate_ids_only(self):
        a = [{"id": 1, "seq": 1, "meaning": "생명"}]
        project = migration.meaning
        self.assertEqual(project(a), project([{**a[0], "id": 2}]))
        self.assertNotEqual(project(a), project([{**a[0], "seq": 2}]))
        self.assertNotEqual(project(a), project([{**a[0], "meaning": "생명 "}]))


@unittest.skipUnless(os.getenv("RESHET_TRIAL_DIR"), "격리 시험본 경로 필요")
class HandoverTest(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        trial = Path(os.environ["RESHET_TRIAL_DIR"]).resolve()
        package = Path(os.environ["RESHET_HANDOVER"]).resolve()
        cls.report = json.loads((package / "research_progress/semantic_progress.json").read_bytes())
        source = package / "database/reshet_work.db"
        cls.path = trial / "research_trial.db"
        if migration.sha(source) != migration.DB_SHA:
            raise ValueError("인수본 불일치")
        cls.db = sqlite3.connect(cls.path.as_uri() + "?mode=ro&immutable=1", uri=True)
        cls.addClassCleanup(cls.db.close)
        cls.db.execute("PRAGMA query_only=ON")
        cls.db.execute("ATTACH DATABASE ? AS original", (source.as_uri() + "?mode=ro&immutable=1",))

    def query(self, sql):
        return self.db.execute(sql).fetchall()

    def test_old_schema_and_data(self):
        self.assertEqual(self.query("PRAGMA integrity_check"), [("ok",)])
        self.assertFalse(self.query("PRAGMA foreign_key_check"))
        self.assertFalse(self.query("SELECT * FROM original.sqlite_master EXCEPT "
                                    "SELECT * FROM main.sqlite_master"))
        tables = "SELECT name FROM {}.sqlite_master WHERE type='table'"
        original = self.query(tables.format("original"))
        self.assertEqual(set(self.query(tables.format("main"))) - set(original),
                         {(name,) for name in migration.TABLES})
        for name, in original:
            for a, b in (("main", "original"), ("original", "main")):
                self.assertFalse(self.query(f'SELECT rowid,* FROM {a}."{name}" EXCEPT '
                                            f'SELECT rowid,* FROM {b}."{name}" LIMIT 1'), name)

    def test_approved_set_and_order(self):
        expected = {r["strong"]: r["current_meanings"] for r in self.report["rows"]
                    if r["semantic_status"] == "explicit_approved"}
        actual = {}
        for strong, value in self.query("""
            SELECT s.strong_number, m.meaning FROM RESEARCH_SUBJECT s
            JOIN RESEARCH_DECISION d ON s.id=d.subject_id
            JOIN RESEARCH_MEANING_SNAPSHOT m ON m.decision_id=d.id
            WHERE d.revision=(SELECT max(revision) FROM RESEARCH_DECISION
                              WHERE subject_id=s.id) AND d.decision_type='approve'
            ORDER BY s.strong_number,m.seq
        """):
            actual.setdefault(strong, []).append(value)
        self.assertEqual(actual, expected)
        self.assertEqual(len(actual), 1510)
        self.assertEqual(sum(map(len, actual.values())), 1839)
        self.assertEqual(actual["H2416"], ["살아 있는", "생명(生命)", "생물(生物)", "짐승", "무리"])
        self.assertTrue(actual.keys().isdisjoint({"H5315", "G5590", "H7307", "G4151"}))

    def test_history_links_and_revisions(self):
        self.assertEqual(self.query("""
            SELECT count(*),count(DISTINCT h.id) FROM RESEARCH_DECISION d
            LEFT JOIN CHANGE_HISTORY h ON h.id=d.history_id AND h.group_id=d.change_group_id
                 AND h.undone_at IS NULL
        """), [(4451, 4306)])
        self.assertFalse(self.query("""
            SELECT d.id FROM RESEARCH_DECISION d LEFT JOIN RESEARCH_DECISION p
            ON p.id=d.previous_decision_id AND p.subject_id=d.subject_id
            WHERE d.revision != coalesce(p.revision,0)+1
        """))
        self.assertEqual(self.query("""
            SELECT count(*) FROM RESEARCH_DECISION d JOIN RESEARCH_DECISION p
            ON p.id=d.previous_decision_id JOIN RESEARCH_SUBJECT s ON s.id=d.subject_id
            WHERE s.subject_type='meaning' AND d.decision_type='approve'
            AND p.decision_type='approve'
        """), [(26,)])
        self.assertEqual(self.query("""
            SELECT count(*) FROM RESEARCH_DECISION d JOIN RESEARCH_DECISION p
            ON p.id=d.previous_decision_id
            WHERE d.decision_type='approve' AND p.decision_type='release_hold'
        """), [(10,)])
        self.assertEqual(self.query("""
            SELECT count(*) FROM RESEARCH_DECISION
            WHERE operation='meaning_approvals' AND history_id IS NULL
        """), [(124,)])

    def test_relations_and_deletion(self):
        self.assertEqual(self.query("""
            SELECT count(DISTINCT relation_id),count(*) FROM RESEARCH_RELATION_SNAPSHOT
            WHERE relation_exists=1
        """), [(1460, 1463)])
        self.assertEqual(self.query("""
            SELECT count(*) FROM RESEARCH_RELATION_SNAPSHOT r
            LEFT JOIN WORD_RELATION w ON w.id=r.relation_id
            WHERE r.relation_exists=0 AND w.id IS NULL
        """), [(19,)])
        self.assertEqual(self.query("""
            SELECT r.relation_id,r.direction_code FROM RESEARCH_RELATION_SNAPSHOT r
            WHERE r.relation_id IN (5480,5483,14537,14538,14539)
            AND r.relation_type='literal_translation' ORDER BY r.relation_id
        """), [(5480, "w2_to_w1"), (5483, "w1_to_w2"), (14537, "w1_to_w2"),
               (14538, "w2_to_w1"), (14539, "w2_to_w1")])
        self.assertEqual(self.query("""
            SELECT r.status_code FROM RESEARCH_RELATION_SNAPSHOT r
            JOIN RESEARCH_DECISION d ON d.id=r.decision_id
            WHERE r.relation_id=14525 ORDER BY d.revision
        """), [("inferred",), ("hypothesized",)])

    def test_source_fingerprints(self):
        sources = self.report["source_fingerprints"]["approved_content_manifests"]
        self.assertEqual(dict(self.query("""
            SELECT manifest_name, manifest_sha256 FROM RESEARCH_SOURCE WHERE source_type='batch'
        """)), {x["path"]: x["sha256"] for x in sources})
        self.assertEqual(self.query("""
            SELECT count(*) FROM RESEARCH_SOURCE WHERE source_type='hold_ledger'
        """), [(13,)])
        self.assertFalse(self.query("SELECT id FROM RESEARCH_DECISION WHERE decided_at IS NOT NULL"))


if __name__ == "__main__":
    unittest.main()
