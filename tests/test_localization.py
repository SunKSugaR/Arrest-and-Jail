"""Check contracts between runtime references, bilingual text and compiled-resource input."""
import json
from pathlib import Path
import re
import sys
import unittest

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT/'tools'))
import localization
from localization_contract import fnv, merge


class LocalizationTests(unittest.TestCase):
    def test_runtime_keys_have_both_languages_and_generated_fallback(self):
        entries = localization.validate_runtime()
        keys = {entry['key'] for entry in entries}
        mod = ROOT/'bin/x64/plugins/cyber_engine_tweaks/mods/arrest_and_jail'
        references = set()
        for path in [*mod.rglob('*.lua'), *(ROOT/'r6/scripts/ArrestAndJail').glob('*.reds'),
                     ROOT/'resources/journal/updates.json']:
            if path == localization.LUA_SOURCE:
                continue
            for line in path.read_text(encoding='utf-8').splitlines():
                if line.lstrip().startswith(('--', '//')):
                    continue
                references.update(re.findall(r'AAJ-UI-\d{3}', line))
                self.assertFalse(re.search(r'[\u3400-\u9fff]', line), f'Unlocalized runtime text: {path}')
        self.assertEqual(references, keys)

    def test_named_key_resolution_and_numeric_item_compatibility(self):
        self.assertEqual(fnv('hello', 32), 0x4f9f2cab)
        self.assertEqual(fnv('hello', 64), 0xa430d84680aabd0b)
        items = json.loads((ROOT/'resources/handcuffs/text.json').read_text(encoding='utf-8'))
        for language in ('en-us', 'zh-cn'):
            rows = localization.onscreen_rows(language)
            index = merge(rows)
            for entry in localization.ui_entries():
                for bits in (32, 64):
                    self.assertEqual(index[fnv(entry['key'], bits)], entry[language])
            for entry in items:
                self.assertEqual(index[entry['id']], entry[language])
        # Reproduce 0.9.16: giving named UI text an unrelated numeric key
        # leaves CName lookup unresolved even though the text resource exists.
        broken = dict(rows[-1], primaryKey='812400910264')
        self.assertNotIn(fnv(broken['secondaryKey'], 64), merge([broken]))
        chinese = merge(localization.onscreen_rows('zh-cn'))
        merge(localization.onscreen_rows('en-us'), chinese, fallback=True)
        for entry in localization.ui_entries():
            self.assertEqual(chinese[fnv(entry['key'], 64)], entry['zh-cn'])

    def test_language_routes_use_archivexl_english_fallback(self):
        config = (ROOT/'archive/pc/mod/arrest_and_jail_native_lab.archive.xl').read_text(encoding='utf-8')
        onscreens = config.split('  onscreens:', 1)[1].split('\nquest:', 1)[0]
        routes = dict(re.findall(r'    ([a-z]{2}-[a-z]{2}):\s+\- aaj\\restraints\\([a-z-]+)\.json', onscreens))
        self.assertEqual(routes['zh-cn'], 'zh-cn')
        self.assertEqual(routes['zh-tw'], 'zh-cn')
        self.assertEqual(routes['en-us'], 'en-us')
        self.assertEqual(list(routes), ['en-us', 'zh-cn', 'zh-tw'])


if __name__ == '__main__':
    unittest.main()
