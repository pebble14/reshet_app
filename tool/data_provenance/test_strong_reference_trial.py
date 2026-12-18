"""Strong 참조 시험 도구의 방향·보호·트랜잭션 계약."""
import sqlite3
import unittest
from uuid import UUID

import strong_reference_trial as trial


class DirectionTest(unittest.TestCase):
    def test_scope(self):
        cases = {
            "from @ and @;": {0, 1},
            "from @ (compare @);": {0},
            "probably from @;": {0},
            "perhaps from @;": {0},
            "feminine of @;": {0},
            "plural of @;": {0},
            "from @ or @;": set(),
            "from @; or else from @;": set(),
            "from the same as @;": set(),
            "(Aramaic) corresponding to @;": set(),
            "a primitive root; (compare @); also as denominative from @;": {1},
            "from @ (compare @;": set(),
        }
        for text, expected in cases.items():
            with self.subTest(text=text):
                self.assertEqual(trial.directions("source", text), expected)
        for name in ("meaning", "usage", "strongs_def"):
            self.assertFalse(trial.directions(name, "from @;"))
        self.assertEqual(trial.directions("strongs_derivation", "of Hebrew origin (@);"), {0})
        self.assertFalse(trial.directions("strongs_derivation", "of Hebrew origin (compare @);"))


A, B, G = "H0001", "H0002", "G0001"


def ref(a=A, b=B, arrow=True):
    return dict(owner=a, target=b, arrow=arrow, display="1" if b == A else "2",
                body=("from " if arrow else "compare ") + b + ";")


class TrialTest(unittest.TestCase):
    def setUp(self):
        self.db = sqlite3.connect(":memory:")
        self.addCleanup(self.db.close)
        self.db.executescript("""
            CREATE TABLE WORD_TABLE(id TEXT PRIMARY KEY, 스트롱넘버, 언어, language_tag);
            CREATE TABLE RELATION_TYPE(code PRIMARY KEY, category_code,label,description,sort_order);
            CREATE TABLE WORD_RELATION(id INTEGER PRIMARY KEY,word_id_1,word_id_2,
                category_code,relation_type,status_code,direction_code,source,
                description,note,relation_group_id);
        """)
        self.states = {key: "unapproved" for key in [A, B, G]}
        for i, key in enumerate(self.states):
            self.word(i, key)
        self.db.commit()

    def word(self, i, key):
        self.db.execute("INSERT INTO WORD_TABLE VALUES(?,?,?,NULL)",
                        (str(UUID(int=i, version=4)), key, "heb"))

    def plan(self, *refs):
        return trial.plan(self.db, refs, self.states)

    def test_reciprocal_and_conflict(self):
        p = self.plan(ref(), ref(), ref(B, A, False))["hh"]
        self.assertEqual(len(p), 1)
        self.assertEqual(p[0]["direction_code"], "w2_to_w1")
        self.assertEqual(len(p[0]["refs"]), 3)
        self.assertEqual(len(p[0]["description"].splitlines()), 3)
        clash, = self.plan(ref(), ref(B, A))["hh"]
        self.assertTrue(clash["conflict"])
        self.assertEqual(clash["direction_code"], "unknown")

    def test_approval_can_only_cancel(self):
        self.states[A] = trial.APPROVED
        self.assertFalse(self.plan(ref())["hh"])
        for arrow in (True, False):
            item, = self.plan(ref(), ref(B, A, arrow))["hh"]
            self.assertEqual(item["direction_code"], "unknown")
            self.assertEqual(item["conflict"], arrow)
            self.assertEqual(item["source"], "Strong H0002 (H0001 참조)")
        self.assertEqual(self.plan(ref(B, A))["hh"][0]["direction_code"], "w1_to_w2")

    def test_protection_and_ambiguity(self):
        for state in ("hold", "protected", "approval_mismatch", "unresolved"):
            self.states[A] = state
            self.assertFalse(self.plan(ref(), ref(B, A))["hh"])
        self.word(3, B)
        found = self.plan(ref(A, A), ref(A, "H9999"), ref())
        self.assertEqual([r["reason"] for r in found["excluded"]],
                         ["self", "missing", "ambiguous"])

    def test_review_only_and_rollback(self):
        self.states[G] = trial.APPROVED
        plan = self.plan(ref(), ref(G, A), ref(G, "G0002"))
        self.assertEqual(len(plan["gh_review"]), 1)
        self.assertEqual(plan["summary"]["gh_approved"], 1)
        for batch in [plan["hh"]+plan["gh_review"], plan["hh"]*2]:
            with self.assertRaises(ValueError):
                trial.insert_trial(self.db, batch)
            for table in ("WORD_RELATION", "RELATION_TYPE"):
                self.assertEqual(self.db.execute("SELECT count(*) FROM "+table).fetchone(), (0,))

    def test_repeat_and_existing(self):
        plan = self.plan(ref())
        self.assertEqual(plan["summary"]["connected"], 2)
        trial.insert_trial(self.db, plan["hh"])
        self.assertFalse(self.plan(ref())["hh"])
        self.db.execute("UPDATE WORD_RELATION SET relation_type='related'")
        self.assertFalse(self.plan(ref(B, A))["hh"])


if __name__ == "__main__":
    unittest.main()
