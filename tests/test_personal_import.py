import json
from pathlib import Path
import sys
import tempfile
import unittest

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / 'tools/ArrestAndJail'))
import import_legacy as importer


class UpgradeTests(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.game = Path(tmp.name)
        self.folder = self.game / importer.LEGACY
        self.folder.mkdir(parents=True)

    def write(self, name, obj):
        path = self.folder / name
        path.write_text(json.dumps(obj), encoding='utf-8-sig')
        return path

    def test_all_files_rounding_and_repeat_import(self):
        point = dict(x=-1.2345, y=1.2345, z=0, yaw=-180)
        self.write('settings.json', dict(custodyEnabled=False, finePerStar=0, secondsPerStar=17, officerDistance=9.5))
        self.write('prison.json', dict(selectedFacility=2, origin=point, severeOrigin=point,
                                       previewReturn=point, activeFacility=dict(id=2, origin=point)))
        self.write('locations.json', dict(jail=point, release=point, futureKey='keep'))
        before = {p: p.read_bytes() for p in self.folder.iterdir()}
        output = importer.convert(self.game)
        data = output.read_text()
        for name in ('jail', 'release', 'activeOrigin', 'previewReturn', 'origin', 'severeOrigin'):
            self.assertIn(f'AAJPersonal.{name}_x:\n  $type: Int32\n  $value: -1235\n', data)
            self.assertIn(f'AAJPersonal.{name}_y:\n  $type: Int32\n  $value: 1235\n', data)
        self.assertIn('AAJPersonal.custodyEnabled:\n  $type: Bool\n  $value: false\n', data)
        self.assertIn('AAJPersonal.finePerStar:\n  $type: Int32\n  $value: 0\n', data)
        self.assertIn('AAJPersonal.officerDistance:\n  $type: Float\n  $value: 9.5\n', data)
        self.assertEqual(importer.convert(self.game).read_text(), data)
        self.assertEqual(before, {p: p.read_bytes() for p in self.folder.iterdir()})

    def test_missing_files_empty_tables_and_mismatched_active(self):
        self.write('prison.json', dict(activeFacility=dict(id=2, origin={})))
        self.write('settings.json', [])
        self.assertEqual(importer.convert(self.game).read_text(), 'AAJPersonal.selected:\n  $type: Int32\n  $value: 1\n')

    def test_installing_menu_after_import_keeps_existing_values_and_other_sections(self):
        self.write('settings.json', dict(finePerStar=375, custodyEnabled=False, officerDistance=9.5))
        yaml = importer.convert(self.game)
        previous = yaml.read_bytes()
        plugin = self.game / 'red4ext/plugins/mod_settings'
        plugin.mkdir(parents=True)
        (plugin / 'mod_settings.dll').touch()
        ini = plugin / 'user.ini'
        before = b'\xef\xbb\xbf[First]\r\n# note\r\n[AAJGameplaySettings]\r\nfinePerStar = 700\r\nsurrenderKey = IK_K\r\n[Last]\r\nvalue = text'
        ini.write_bytes(before)
        importer.convert(self.game)
        merged = before.replace(b'[Last]', b'custodyEnabled = false\r\nofficerDistance = 9.5\r\n[Last]')
        self.assertEqual(ini.read_bytes(), merged)
        self.assertEqual(yaml.read_bytes(), previous)
        importer.convert(self.game)
        self.assertEqual(ini.read_bytes(), merged)

    def test_fresh_settings_menu_gets_imported_values_and_keeps_later_edits(self):
        self.write('settings.json', dict(finePerStar=375, severeArrestEnabled=True))
        plugin = self.game / 'red4ext/plugins/mod_settings'
        plugin.mkdir(parents=True)
        (plugin / 'mod_settings.dll').touch()
        importer.convert(self.game)
        ini = plugin / 'user.ini'
        self.assertEqual(ini.read_text(), '[AAJGameplaySettings]\nsevereArrestEnabled = true\nfinePerStar = 375\n')
        changed = ini.read_bytes().replace(b'375', b'450')
        ini.write_bytes(changed)
        importer.convert(self.game)
        self.assertEqual(ini.read_bytes(), changed)

    def test_malformed_input_and_local_edits_survive(self):
        self.write('settings.json', dict(secondsPerStar=21))
        out = importer.convert(self.game)
        out.write_bytes(b'personal edits')
        for name, data in [('locations.json', '{'), ('locations.json', '{"jail": {"x":1}}'),
                           ('settings.json', '{"secondsPerStar":true}'),
                           ('settings.json', '{"finePerStar":2.5}'),
                           ('settings.json', '{"officerDistance":NaN}'), ('settings.json', '{}')]:
            with self.subTest(name=name, data=data):
                path = self.folder / name
                path.write_text(data)
                with self.assertRaises(ValueError):
                    importer.convert(self.game)
                self.assertEqual(out.read_bytes(), b'personal edits')
                self.assertEqual(path.read_text(), data)
                path.unlink()
