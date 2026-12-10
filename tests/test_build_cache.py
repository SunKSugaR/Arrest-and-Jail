import os
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / 'tools'))
import build_cache


class BuildCacheTest(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory()
        root = Path(self.temp.name).resolve()
        self.saved = build_cache.ROOT, build_cache.TOOL
        build_cache.ROOT = root
        build_cache.TOOL = root / 'missing.dll'
        self.work = root / 'work'
        self.work.mkdir()
        self.source = root / 'source.json'
        self.source.write_text('a', encoding='utf-8')
        self.external = root / 'cli.txt'
        self.external.write_text('x', encoding='utf-8')
        self.state = self.work / 'cache.json'
        self.output = self.work / 'out.bin'
        os.environ.pop('AAJ_REBUILD', None)

    def tearDown(self):
        build_cache._active = False
        build_cache.ROOT, build_cache.TOOL = self.saved
        os.environ.pop('AAJ_REBUILD', None)
        self.temp.cleanup()

    def step(self):
        if build_cache.reuse(self.state, self.work):
            return False
        self.source.read_text(encoding='utf-8')
        subprocess.run([sys.executable, '-c', 'import sys; open(sys.argv[1]).read()', str(self.external)], check=True)
        self.output.write_bytes(b'built')
        build_cache.save(self.state, [self.output])
        return True

    def test_reuses_until_an_input_or_output_changes(self):
        self.assertTrue(self.step())
        self.assertFalse(self.step())
        self.source.write_text('b', encoding='utf-8')
        self.assertTrue(self.step())
        self.assertFalse(self.step())
        self.external.write_text('y', encoding='utf-8')
        self.assertTrue(self.step(), 'a file passed to a subprocess is an input')
        self.output.write_bytes(b'tampered')
        self.assertTrue(self.step())
        self.output.unlink()
        self.assertTrue(self.step())

    def test_failed_run_and_forced_rebuild_never_reuse(self):
        self.assertTrue(self.step())
        self.source.write_text('b', encoding='utf-8')
        self.assertFalse(build_cache.reuse(self.state, self.work))
        build_cache._active = False  # The step raised before save().
        self.assertFalse(self.state.exists())
        self.source.write_text('a', encoding='utf-8')
        self.assertTrue(self.step(), 'restoring the old input must not revive a discarded result')
        os.environ['AAJ_REBUILD'] = '1'
        self.assertTrue(self.step())

    def test_command_line_strings_are_split_not_iterated(self):
        build_cache.reuse(self.state, self.work)
        build_cache._hook('subprocess.Popen', (sys.executable, f'"{sys.executable}" "{self.external}"', None, None))
        build_cache._active = False
        self.assertIn(self.external.resolve(), build_cache._reads)
        self.assertNotIn(Path(self.temp.name).anchor, {str(p) for p in build_cache._external})


if __name__ == '__main__':
    unittest.main()
