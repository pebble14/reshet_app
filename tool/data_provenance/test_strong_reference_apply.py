"""③-A의 실패 시 차단 조건. 실제 작업 DB를 열지 않는다."""
from contextlib import redirect_stderr
import io
from pathlib import Path
import sqlite3
import tempfile
import unittest
from unittest.mock import patch

import strong_reference_apply as app


class ApplyGuardTest(unittest.TestCase):
    def setUp(self):
        folder = tempfile.TemporaryDirectory()
        self.addCleanup(folder.cleanup)
        self.root = Path(folder.name).resolve()
        self.target = self.root / "copy.db"
        self.target.write_bytes(b"fixture")
        self.sha = app.trial.digest(self.target)

    def test_wrong_hash_and_sidecars(self):
        app.stable(self.target, self.sha)
        with self.assertRaises(ValueError):
            app.stable(self.target, app.SOURCE)
        for suffix in ("-wal", "-shm", "-journal"):
            sidecar = self.root / ("copy.db"+suffix)
            sidecar.touch()
            with self.assertRaises(ValueError):
                app.stable(self.target, self.sha)
            sidecar.unlink()

    def test_same_size_different_pairs(self):
        with self.assertRaisesRegex(ValueError, "목록"):
            app.check_pairs([{"pair": ["x", "y"]}]*5676)

    def test_candidate_file_and_recalculation(self):
        batch = self.root / "batch"
        batch.mkdir()
        app.save(batch / "candidates.json", {"from": 1})
        with patch.object(app, "BATCHES", self.root):
            for digest, result in [(self.sha, {"from": 1}),
                                   (app.sha(app.encode({"from": 1})), {"from": 2})]:
                with self.assertRaisesRegex(ValueError, "후보 파일"):
                    app.load_bundle(batch, digest, result)

    def test_wrong_rehearsal(self):
        sub = self.root / "rehearsal-test"
        sub.mkdir()
        app.save(sub / "verified.json", {"candidates_sha256": self.sha})
        self.assertFalse(app.verified_rehearsal(self.root, self.sha))

    def test_default_read_only(self):
        with patch("sys.argv", ["tool"]), patch.object(app, "preview", return_value=(
                {"summary": {}}, [], {})), patch.object(app, "compare_trial"), \
                patch.object(app, "stable"), patch.object(app, "transact") as write, \
                patch.object(app, "prepare") as prepare:
            app.main()
            write.assert_not_called()
            prepare.assert_not_called()

    def test_apply_needs_both_confirmations(self):
        for options in (["--apply"], ["--apply", "--confirm-work-sha256", app.SOURCE],
                        ["--prepare", "--apply"], ["--rehearse", "--apply"]):
            with patch("sys.argv", ["tool", *options]), redirect_stderr(io.StringIO()), \
                    patch.object(app, "preview") as preview, self.assertRaises(SystemExit):
                app.main()
            preview.assert_not_called()

    def test_insert_boundary_rolls_back(self):
        db = sqlite3.connect(":memory:")
        self.addCleanup(db.close)
        db.execute("CREATE TABLE RELATION_TYPE(code, category_code, label, description, sort_order)")
        def fail(*args):
            raise ValueError("중단")
        for hook in ("check_start", "check_end"):
            with self.assertRaisesRegex(ValueError, "중단"):
                app.trial.insert_trial(db, [], **{hook: fail})
            self.assertFalse(db.in_transaction)
            self.assertEqual(db.execute("SELECT * FROM RELATION_TYPE").fetchall(), [])


if __name__ == "__main__":
    unittest.main()
