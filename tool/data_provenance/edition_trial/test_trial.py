"""python -I -S -B tool/data_provenance/edition_trial/test_trial.py -v"""
from dataclasses import replace
import subprocess
from pathlib import Path
import sys
import tempfile
import unicodedata
import unittest


def offline(event, args):
    if event.startswith(("socket.", "urllib.")):
        raise PermissionError(event)


if __name__ == "__main__":
    sys.addaudithook(offline)
here = Path(__file__).resolve().parent
sys.path[:0] = [str(here), str(here.parent)]
from model import Alignment, Link, Row, Viewer, restore_revision, save_revision
import sources
import biblical_research_evidence_packet as packet


def letters(words):
    # 비교에만 사용한다. 저장 위치는 항상 원자료 단위다.
    return [ "".join(c for c in unicodedata.normalize("NFD", w.lower()) if c.isalpha())
             for w in words ]


class Trial(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        root = here.parents[2] / "build"
        root.mkdir(exist_ok=True)
        temp = tempfile.TemporaryDirectory(dir=root)
        cls.addClassCleanup(temp.cleanup)
        cls.folder = Path(temp.name)
        expected = sources.pins()
        cls.addClassCleanup(sources.verify, sources.CACHE, expected)
        sources.isolate(cls.folder, expected)
        cls.addClassCleanup(sources.verify, cls.folder, expected)
        cls.rows, cls.stats = sources.load(cls.folder)

    def setUp(self):
        self.m = Alignment(list(self.rows.values()))

    def r(self, code, ref, reading="본문"):
        return self.rows[code, *ref.split("."), reading]

    def pair(self, a, b, evidence):
        self.m.add(Link(a, b, evidence))
        for src, dst in ((a, b), (b, a)):
            result = self.m.lookup(src, dst.address.edition, dst.address.reading)
            self.assertEqual((result.status, result.targets, result.evidence),
                             ("확인됨", (dst,), (evidence,)))

    def test_counts(self):
        self.assertEqual(len(sources.pins()), 190)
        self.assertEqual(self.stats, {
            "accented/no-variants": 7972, "accented/with-variants": 7972,
            "strongs/with-parsing": 7957, "double": 27, "nested": 38122,
            "WEB": 31103, "LXX": 28597, "suffix": 317, "SBL words": 137554,
            "notes": 6934, "SBL references": 4468})
        self.assertEqual({k[0] for k in self.rows}, {"OSHB", "LXX", "WEB", "SBL", "RP", "TAGNT"})

    def test_positions(self):
        titles = [v for k,v in self.rows.items() if k[:4] == ("WEB","PSA","119","d")]
        self.assertEqual([v.address.occurrence for v in titles], list(range(1,23)))
        self.assertEqual(self.r("LXX", "PSA.115.4a").address.verse, "4a")
        self.assertIn(". ", self.r("SBL","2Cor.13.12").original)
        v = self.r("WEB","PSA.42.1")
        self.assertIn("\\+wh ", v.original)
        i = next(i for i,c in enumerate(v.units) if unicodedata.combining(c))
        with self.assertRaises(ValueError):
            v.select(0,i)
        with self.assertRaises(ValueError):
            Alignment([v,v])

    def test_psalm_shift(self):
        for n, heb, gr in [(29,"תַּסְתִּ֥יר","Ἀποστρέψαντος"), (30,"תְּשַׁלַּ֣ח","Ἐξαποστελεῖς")]:
            a,b = self.r("OSHB",f"Ps.104.{n}"), self.r("LXX",f"PSA.103.{n}")
            self.assertEqual(a.units[0], heb)
            self.assertTrue(b.original.startswith(gr))
            self.pair(a.select(), b.select(), heb + "/" + gr)
        self.assertEqual(self.m.lookup(self.r("OSHB","Ps.104.28").select(),"LXX").status,"미확인")

    def test_psalm_title(self):
        for n,v,gr,en in [(1,"d","Εἰς","sons of Korah"),(2,"1","Ὃν τρόπον","deer pants")]:
            a = self.r("OSHB",f"Ps.42.{n}")
            b,c = self.r("LXX",f"PSA.41.{n}"), self.r("WEB","PSA.42."+v)
            self.assertTrue(b.original.startswith(gr))
            self.assertIn(en,c.original)
            self.pair(a.select(), b.select(), gr)
            self.pair(a.select(), c.select(), en)
            self.assertFalse(self.m.lookup(b.select(),"WEB").targets)
        self.assertEqual(a.aliases,("KJV:Ps.42.1",))

    def test_boundary(self):
        for src,dst,alias,cue in [
            ("Joel.3.1","JOL.2.28","Joel.2.28","afterward"),
            ("Joel.3.2","JOL.2.29","Joel.2.29","handmaids"),
            ("Deut.23.25","DEU.23.24","Deut.23.24","vineyard"),
            ("Deut.23.26","DEU.23.25","Deut.23.25","grain")]:
            a,b = self.r("OSHB",src),self.r("WEB",dst)
            self.assertEqual(a.aliases,("KJV:"+alias,))
            self.assertIn(cue,b.original)
            self.pair(a.select(), b.select(), alias+"/"+cue)
        self.assertFalse(self.m.lookup(self.r("WEB","DEU.24.1").select(),"OSHB").targets)

    def test_jeremiah(self):
        a,b = [],[]
        for src,dst,heb,gr in [("45.1","51.31","ברוך","Βαροὺχ"),
                               ("46.2","26.2","פרעה","ΦΑΡΑΩ"),
                               ("49.35","25.15","עילם","Αἰλὰμ")]:
            x,y = self.r("OSHB","Jer."+src), self.r("LXX","JER."+dst)
            self.assertIn(heb, letters(x.units))
            self.assertIn(gr,y.original)
            a.append(x.select())
            b.append(y.select())
            self.pair(a[-1],b[-1],heb+"/"+gr)
        self.assertEqual(self.m.ranges(a,"LXX")[1],tuple(reversed(b)))
        self.assertEqual(self.m.ranges(b,"OSHB")[1],tuple(a))
        missing = replace(b[1].address,verse="1")
        self.assertEqual(self.m.state(missing),"미확인")
        self.assertEqual(min(int(k[3]) for k in self.rows if k[:3]==("LXX","JER","26") and k[3].isdigit()),2)
        self.m.absent[missing] = "Brenton JER 26 첫 주소 2"
        self.assertEqual(self.m.state(missing),"판본상 부재")
        heading = self.r("OSHB","Jer.46.1").select()
        self.assertEqual(self.m.lookup(heading,"LXX").status,"미확인")

    def test_jeremiah_gap(self):
        # 양쪽 경계 사이에 독립 구간이 있는지만 검사한다.
        left, mid, right = [self.r("OSHB",f"Jer.46.{n}") for n in (25,26,27)]
        first, last = [self.r("LXX",f"JER.26.{n}") for n in (25,27)]
        self.assertEqual(last.order,first.order+1)
        self.assertIn("Ἀμμὼν",first.original)
        self.assertIn("Ἰακὼβ",last.original)
        self.assertIn("אמון",letters(left.units))
        self.assertIn("יעקב",letters(right.units))
        self.assertIn("Nebuchadnezzar",self.r("WEB","JER.46.26").original)
        self.pair(left.select(),first.select(),"암몬 단락의 절 위치")
        self.pair(right.select(),last.select(),"야곱 단락의 절 위치")
        self.m.no_match[mid.select(),"LXX","본문"] = "Brenton 26:25 끝과 27 시작 사이에 독립 구간 없음"
        states,targets = self.m.ranges([x.select() for x in (left,mid,right)],"LXX")
        self.assertEqual([r.status for r in states],["확인됨","대응 없음","확인됨"])
        self.assertEqual(targets,(first.select(),last.select()))

    def test_split_and_merge(self):
        s,t = self.r("SBL","2Cor.13.12"), self.r("TAGNT","2Co.13.12","SBL")
        self.assertEqual(letters(s.units),letters(t.units))
        parts = []
        for start,n,cue in [(0,12,"Greet"),(5,13,"saints greet")]:
            p,w = self.r("RP",f"2CO.13.{n}"),self.r("WEB",f"2CO.13.{n}")
            self.assertIn(cue,w.original)
            self.assertEqual(letters(p.units),letters(s.units[start:start+5]))
            parts.append(p.select())
            self.pair(s.select(start,start+5),p.select(),cue)
            self.pair(t.select(start,start+5),w.select(),cue)
        self.assertEqual(self.m.lookup(s.select(),"RP").targets,tuple(parts))
        self.assertEqual(self.m.ranges(parts,"SBL")[1],(s.select(0,5),s.select(5,10)))
        self.assertEqual(self.m.lookup(s.select(6,8),"RP").candidates,(parts[1],))
        self.assertEqual(self.m.lookup(s.select(6,8),"RP").targets,())
        view = Viewer(self.m,{"SBL":(s.select(5,10),),"RP":(parts[1],)})
        view.move(s.select())
        self.assertEqual(view.windows["RP"],tuple(parts))
        view.back()
        self.assertEqual(view.windows,{"SBL":(s.select(5,10),),"RP":(parts[1],)})
        s,t = self.r("SBL","2Cor.13.13"),self.r("TAGNT","2Co.13.13","SBL")
        p,w = self.r("RP","2CO.13.14"),self.r("WEB","2CO.13.14")
        self.assertEqual(letters(s.units),letters(t.units))
        self.assertEqual(letters(s.units),letters(p.units[:20]))
        self.assertEqual(letters(p.units),letters(self.r("TAGNT","2Co.13.13","Byz").units))
        self.assertTrue(w.original.strip().endswith("Amen."))
        self.pair(s.select(),p.select(0,20),"축도 20")
        self.pair(p.select(),w.select(),"축도와 Amen")
        self.assertEqual(self.m.lookup(p.select(),"SBL").status,"부분 대응")

    def test_alternates(self):
        parse = packet._parse_tagnt_reference
        reverse = {}
        for n, expected in [(12,[None]*5+["13.13"]*5),(13,["13.14"]*20)]:
            raw = self.r("TAGNT",f"2Co.13.{n}","SBL").aliases
            for ref in raw:
                parsed = parse(ref)
                for key in parsed["source_reference_alternates"]:
                    reverse.setdefault(key["raw_reference"],[]).append((n,parsed["token_position"]))
            self.assertEqual([parse(x)["versification_alternates"]["kjv"] for x in raw],expected)
            self.assertEqual([parse(x)["token_position"] for x in raw],list(range(1,len(raw)+1)))
        self.assertEqual(reverse,{"[13.13]":[(12,i) for i in range(6,11)],
                                  "[13.14]":[(13,i) for i in range(1,21)]})
        amb = parse("2Co.13.12[13.13][13.14](13.11){13.10}#06=NKO")
        self.assertTrue(amb["source_reference_ambiguous"])
        self.assertEqual(amb["versification_alternates"],{"kjv":None,"na":"13.11","other":"13.10"})
        with self.assertRaises(packet.SourceSchemaError):
            parse("2Co.13.12[?]#06=NKO")

    def test_partial(self):
        p,s = self.r("RP","1PE.1.22"), self.r("SBL","1Pet.1.22")
        for profile,row in [("SBL",s),("Byz",p)]:
            t = self.r("TAGNT","1Pe.1.22",profile)
            ids = [packet._parse_tagnt_reference(x)["token_position"] for x in t.aliases]
            self.assertEqual(ids,[i for i in range(1,21) if profile=="Byz" or i not in (10,11,16)])
            self.assertEqual(letters(row.units),letters(t.units))
            self.pair(row.select(),t.select(),profile)
        for i,j,k in [(0,9,0),(11,15,9),(16,20,13)]:
            self.assertEqual(letters(p.units[i:j]),letters(s.units[k:k+j-i]))
            self.pair(p.select(i,j),s.select(k,k+j-i),"TAGNT 출현 번호")
        self.assertEqual(self.m.lookup(p.select(),"SBL").status,"부분 대응")
        self.assertEqual(self.m.lookup(s.select(),"RP").targets,(p.select(0,9),p.select(11,15),p.select(16,20)))
        for gap in [p.select(9,11),p.select(15,16)]:
            self.assertFalse(self.m.lookup(gap,"SBL").targets)

    def test_empty_and_readings(self):
        empty = {"ACT.8.37","ACT.15.34","ACT.24.7","LUK.17.36"}
        self.assertEqual({".".join(k[1:4]) for k,v in self.rows.items()
                          if k[0]=="RP" and k[4]=="본문" and not v.units},empty)
        for ref in empty:
            p,w = self.r("RP",ref),self.r("WEB",ref)
            self.assertEqual(self.m.state(p.address),"빈 절")
            self.assertEqual(self.m.state(w.address),"각주만 있음")
            with self.assertRaises(ValueError):
                p.select()
        expected = ["JOH.7.53"]+[f"JOH.8.{n}" for n in range(1,12)]+[f"ACT.24.{n}" for n in (6,7,8)]
        self.assertCountEqual([".".join(k[1:4]) for k in self.rows
                               if k[0]=="RP" and k[4] in ("ACT24","PA")],expected)
        for ref in expected:
            alt = self.r("RP",ref,"PA" if ref.startswith("JOH") else "ACT24")
            self.assertNotEqual(self.r("RP",ref).address,alt.address)
            home = self.r("RP","JOH.7.52" if ref.startswith("JOH") else "ACT.24.6").select()
            view = Viewer(self.m,{"RP":(home,)})
            view.move(alt.select())
            view.back()
            self.assertEqual(view.windows["RP"],(home,))

    def test_web_notes(self):
        refs = {"ACT.8.37","ACT.15.34","ACT.24.7","LUK.17.36","ROM.16.25"}
        self.assertEqual({".".join(k[1:4]) for k,v in self.rows.items()
                          if k[0]=="WEB" and not v.units}, refs)
        for ref in refs:
            row = self.r("WEB",ref)
            self.assertEqual(self.m.state(row.address),"각주만 있음")
            self.assertEqual(len(row.notes),1)
            self.assertIn("\\ft ",row.notes[0])
            with self.assertRaises(ValueError):
                row.select()

    def test_navigation(self):
        a,b,c = [self.r("OSHB","Joel."+n).select() for n in ("2.27","3.1","3.2")]
        w,x = [self.r("WEB","JOL.2."+n).select() for n in ("28","29")]
        self.pair(b,w,"2.28")
        self.pair(c,x,"2.29")
        view = Viewer(self.m,{"OSHB":(a,b),"WEB":(x,)})
        view.move(b)
        self.assertEqual(view.highlights,{"WEB":(w,)})
        view.move(a)
        self.assertEqual((view.windows["WEB"],view.highlights),((w,),{}))
        view.move(x,False)
        self.assertEqual(view.windows["OSHB"],(a,))
        view.move(x,True)
        self.assertEqual(view.highlights,{"OSHB":(c,)})
        for _ in range(4):
            view.back()
        self.assertEqual(view.windows,{"OSHB":(a,b),"WEB":(x,)})

    def test_candidates(self):
        a = self.r("OSHB","Ps.42.1").select()
        b,c = [self.r("WEB","PSA.42."+v).select() for v in ("d","1")]
        self.m.add(Link(a,b,"가상 후보",status="추정"))
        self.m.add(Link(a,c,"수정 제안",origin="개인",revision=2))
        res = self.m.lookup(a,"WEB")
        self.assertEqual((res.targets,res.candidates,res.evidence),((),(b,c),("가상 후보","수정 제안")))
        with self.assertRaises(ValueError):
            self.m.add(Link(a,c," "))

    def test_faults(self):
        a = self.r("OSHB","Joel.3.1").select()
        b = self.r("WEB","JOL.2.28").select()
        c = self.r("WEB","JOL.2.29")
        self.pair(a,b,"장 경계")
        probe = self.folder/"fault"
        for error,exc in [("파일 미설치",FileNotFoundError),("해시 불일치",ValueError)]:
            with self.assertRaises(exc):
                sources.verify(self.folder,{"fault":b.address.version.split("/")[0]})
            self.m.errors["WEB"] = error
            self.assertEqual(self.m.lookup(a,"WEB").status,error)
            self.assertEqual(self.m.check(a),"정상")
            probe.write_bytes(b"invalid")
        self.m.errors.clear()
        self.m.rows[b.address] = c
        self.assertEqual(self.m.lookup(a,"WEB").status,"색인 오류")

    def test_preserve_references(self):
        path = self.folder/"refs.json"
        rows = [self.r("LXX","PSA.115.4a"),self.r("WEB","PSA.42.1"),
                self.r("RP","2CO.13.13"),self.r("SBL","2Cor.13.12"),
                self.r("OSHB","Ps.42.2"),self.r("TAGNT","2Co.13.12","SBL")]
        parts = tuple(r.select() for r in rows)
        save_revision(path,{"id":"R1"},parts,"원문 위치 보존",self.m)
        loaded = restore_revision(path,self.m)[1]
        self.assertEqual(loaded,parts)
        for old,part in zip(rows,loaded):
            row = self.m.rows[part.address]
            self.assertEqual((row.original,row.aliases,row.order),(old.original,old.aliases,old.order))

    def test_reopen(self):
        path = self.folder/"trial.json"
        marker = {"id":"P1","sentences":[[0,1],[2],[3]],"question":"Q1"}
        a = self.r("OSHB","Joel.3.1")
        parts = (self.r("OSHB","Joel.2.27").select(2),a.select(0,3),a.select(3),
                 self.r("OSHB","Joel.3.3").select())
        save_revision(path,marker,parts,"첫 표식",self.m)
        before = path.read_bytes()
        subprocess.run([sys.executable,"-I","-S","-B",str(Path(__file__).resolve()),
                        "--reopen",str(self.folder)],check=True)
        view = Viewer(self.m,{"OSHB":parts})
        view.move(self.r("WEB","JOL.2.28").select())
        fresh = Alignment(list(sources.load(self.folder)[0].values()))
        self.assertEqual(restore_revision(path,fresh),(marker,parts,("정상",)*4))
        fresh.errors["OSHB"] = "파일 미설치"
        self.assertEqual(restore_revision(path,fresh),(marker,parts,("파일 미설치",)*4))
        fresh.errors.clear()
        fresh.rows[a.address] = replace(a,units=("!",)+a.units[1:])
        self.assertEqual(restore_revision(path,fresh)[2],("정상","재검토 필요","정상","정상"))
        del fresh.rows[a.address]
        new = replace(a.address,version="v2")
        fresh.rows[new] = replace(a,address=new)
        self.assertEqual(restore_revision(path,fresh)[2],("정상","미확인","미확인","정상"))
        self.assertEqual(path.read_bytes(),before)
        other = (self.r("RP","ACT.24.7","ACT24").select(),)
        save_revision(path,{"id":"P1","sentences":[[0]]},other,"시험용 교체",self.m)
        self.assertEqual(restore_revision(path,self.m)[1],other)
        self.assertEqual(restore_revision(path,self.m,0),(marker,parts,("정상",)*4))


if __name__ == "__main__":
    if sys.argv[1:2] == ["--reopen"]:
        folder = Path(sys.argv[2])
        sources.verify(folder,sources.pins())
        rows,_ = sources.load(folder)
        model = Alignment(list(rows.values()))
        marker,parts,states = restore_revision(folder/"trial.json",model)
        one = rows["OSHB","Joel","3","1","본문"]
        expected = (rows["OSHB","Joel","2","27","본문"].select(2),one.select(0,3),
                    one.select(3),rows["OSHB","Joel","3","3","본문"].select())
        if (parts != expected or states != ("정상",)*4 or
                marker != {"id":"P1","sentences":[[0,1],[2],[3]],"question":"Q1"}):
            raise ValueError("재실행 복구 실패")
    else:
        unittest.main(failfast=True)
