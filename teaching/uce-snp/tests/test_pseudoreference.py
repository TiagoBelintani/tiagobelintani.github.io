import pathlib
import subprocess
import sys
import tempfile
import unittest

ROOT = pathlib.Path(__file__).resolve().parents[1]
SCRIPT = ROOT / "scripts" / "build_pseudoreference.py"

class TestPseudoreference(unittest.TestCase):
    def test_demo(self):
        with tempfile.TemporaryDirectory() as tmp:
            ref = pathlib.Path(tmp)/"ref.fasta"
            report = pathlib.Path(tmp)/"report.tsv"
            proc = subprocess.run([sys.executable,str(SCRIPT),"--alignments",str(ROOT/"example_data/uce_alignments"),"--output",str(ref),"--report",str(report)],capture_output=True,text=True)
            self.assertEqual(proc.returncode,0,proc.stderr)
            self.assertEqual(ref.read_text().count(">"),2)
            self.assertTrue(all("-" not in line and "." not in line for line in ref.read_text().splitlines() if not line.startswith(">")))
            self.assertIn("SELECTED",report.read_text())
            self.assertIn("sample_B",report.read_text())
    def test_bad_threshold(self):
        with tempfile.TemporaryDirectory() as tmp:
            proc = subprocess.run([sys.executable,str(SCRIPT),"--alignments",str(ROOT/"example_data/uce_alignments"),"--output",str(pathlib.Path(tmp)/"ref"),"--report",str(pathlib.Path(tmp)/"r"),"--max-ambiguous","2"],capture_output=True,text=True)
            self.assertNotEqual(proc.returncode,0)

if __name__ == "__main__": unittest.main()
