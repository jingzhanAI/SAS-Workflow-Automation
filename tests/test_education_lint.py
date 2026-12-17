"""Offline regression tests for legacy and modular SAS lint coverage."""
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest


class PipelineLintTests(unittest.TestCase):
    def setUp(self):
        temporary = tempfile.TemporaryDirectory()
        self.addCleanup(temporary.cleanup)
        self.root = Path(temporary.name)
        (self.root / 'src').mkdir()
        self.driver = self.root / 'main.sas'
        self.driver.write_text('/* driver */\n%include "src/10_extract.sas";\n')
        self.module = self.root / 'src/10_extract.sas'
        self.module.write_text('/* extract */\ndata work.sample; set sashelp.class; run;')

    def lint(self):
        script = Path(__file__).resolve().parents[1] / 'ci/lint_sas.py'
        return subprocess.run([sys.executable, str(script), str(self.root)],
                              capture_output=True, text=True)

    def test_key_unique(self):
        body = "/* lookup */ data work.hit; set work.lookup key=id / unique; run;"
        self.module.write_text(body)
        self.assertIn("R5", self.lint().stdout)
        self.module.write_text("/* valid */ data work.lookup; set sashelp.class; run;" + body)
        self.assertEqual(self.lint().returncode, 0)

    def test_nested_r6(self):
        self.assertEqual(self.lint().returncode, 0)
        self.module.write_text('/* prohibited */\nproc http; run;')
        result = self.lint()
        self.assertNotEqual(result.returncode, 0)
        self.assertIn('R6', result.stdout)

    def test_module_not_in_driver(self):
        (self.root / 'src/20_load.sas').write_text('/* not included */')
        self.assertNotEqual(self.lint().returncode, 0)

    def test_missing_driver(self):
        self.driver.unlink()
        self.assertNotEqual(self.lint().returncode, 0)

    def test_unresolved_work_dependency(self):
        self.module.write_text('/* missing */\ndata work.x; set work.absent; run;')
        self.assertIn('R5', self.lint().stdout)
