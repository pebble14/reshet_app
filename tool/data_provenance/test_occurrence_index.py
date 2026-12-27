"""원자료를 바꾸지 않고 판본 표지, 위치 보류와 표준 번호 경계를 검사한다."""
import unittest

import reader_analysis as reader


def group(*markers):
    return [(["", chr(97+i)], m, False) for i,m in enumerate(markers)]


class OccurrenceTests(unittest.TestCase):
    def test_membership(self):
        flags = ("NA27", "NA28")
        self.assertEqual(reader.membership("NA28»2+NA27+Byz«1", flags), ["»2", ""])
        self.assertEqual(reader.membership("Byz«14.24", ("Byz",)), ["«14.24"])
        with self.assertRaises(ValueError):
            reader.membership("NA27»?", flags)

    def test_compatible_shift(self):
        self.assertEqual(reader.order(group(["»1"], [""]), "TAG_SBL", ["b","a"]),
                         ([1,0], "moved"))
        self.assertEqual(reader.order(group(["",""], ["«1","«1"]), "TAGNT", None),
                         ([1,0], "moved"))

    def test_ambiguous_or_unverified(self):
        for rows, profile in [
            (group(["","»1"], ["",""]), "TAGNT"),
            (group(["»1"], [""]), "TAG_Byz"),
            (group(["«14.24"], [""]), "TAG_Byz"),
            (group(["»3"], [""]), "TAG_SBL"),
            (group(["»1"], [""], ["«1"]), "TAG_SBL"),
        ]:
            self.assertEqual(reader.order(rows, profile, ["a","b"]),
                             (list(range(len(rows))), "source"))

    def test_number_evidence(self):
        for raw, target in [("G0001_A", ["G0001"]), ("G6063", []),
                            ("G0001,G0002", []), ("", [])]:
            row = [""] * 17
            row[3], row[11] = "G0002A=N", raw
            analysis = reader.tagnt(row)[0]
            self.assertEqual((analysis[2],analysis[5],analysis[7]), ("G0002A",target,raw))


if __name__ == "__main__":
    unittest.main()
