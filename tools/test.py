"""Run LuaJIT syntax and behavioural checks without a Cyberpunk installation."""
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / '.tools'))
try:
    from lupa.luajit21 import LuaRuntime
except ImportError:
    raise SystemExit('Install dev runtime: python -m pip install --target .tools -r requirements-dev.txt')

MOD = ROOT / 'bin/x64/plugins/cyber_engine_tweaks/mods/arrest_and_jail'
lua = LuaRuntime(unpack_returned_tuples=True)
lua.globals().MOD_PATH = MOD.as_posix()
lua.execute('package.path = MOD_PATH .. "/?.lua;" .. package.path')
from localization import validate_runtime
from localization import onscreen_rows
sys.path.insert(0, str(ROOT/'tests'))
from localization_contract import fnv, merge
ui_catalog = validate_runtime()
native_indexes = {language: merge(onscreen_rows(language)) for language in ('en-us', 'zh-cn')}
lua.globals().AAJ_NATIVE_LOOKUP = lambda key, language: native_indexes[language].get(fnv(key, 64), key)
lua.globals().AAJ_UI_TEXT = lua.table_from({e['key']: lua.table_from({'en-us': e['en-us'], 'zh-cn': e['zh-cn']}) for e in ui_catalog})
lua.execute("AAJ_TEST_LANGUAGE='zh-cn'; GetLocalizedTextByKey=function(key) return AAJ_NATIVE_LOOKUP(key,AAJ_TEST_LANGUAGE) end")
lua.execute((ROOT / 'tests/localization_spec.lua').read_text(encoding='utf-8'))

for file in sorted(MOD.rglob('*.lua')):
    lua.execute('assert(loadfile(...))', file.as_posix())
print('LuaJIT 2.1: all mod files parse', flush=True)
lua.execute((ROOT / 'tests/settings_spec.lua').read_text(encoding='utf-8'))
from snapshot_contract import load_snapshot_methods
for script in ('SentenceSnapshot', 'ArrestTransfer', 'OwnedSleep', 'SentenceClock', 'SentenceCheckout', 'Confinement', 'FacilityDevices', 'SentenceRestrictions'):
    load_snapshot_methods(lua, (ROOT / f'r6/scripts/ArrestAndJail/{script}.reds').read_text(encoding='utf-8'))
lua.execute('''
IsDefined=function(v) return v~=nil end
NotEquals=function(a,b) return a~=b end
GameInstance={GetQuestsSystem=function(game) return game.quests end}
GameTime={GetSeconds=function(value) return value end}
Max,MaxF,FloorF=math.max,math.max,math.floor
AAJHandcuffEquipment={RecordsReady=function() return true end,HasWardrobeSlot=function() return false end}
ArrayPush=table.insert
ArraySize=function(items) return #items end
ArrayClear=function(items) for i=#items,1,-1 do items[i]=nil end end
''')
lua.execute((ROOT / 'tests/handcuff_actions_spec.lua').read_text(encoding='utf-8'))
lua.execute((ROOT / 'tests/restrictions_spec.lua').read_text(encoding='utf-8'))
lua.execute((ROOT / 'tests/core_spec.lua').read_text(encoding='utf-8'))
lua.execute((ROOT / 'tests/custody_spec.lua').read_text(encoding='utf-8'))
lua.execute((ROOT / 'tests/police_spec.lua').read_text(encoding='utf-8'))
lua.execute((ROOT / 'tests/arrest_trace_spec.lua').read_text(encoding='utf-8'))
lua.execute((ROOT / 'tests/adapter_spec.lua').read_text(encoding='utf-8'))
lua.execute((ROOT / 'tests/prison_spec.lua').read_text(encoding='utf-8'))
lua.execute((ROOT / 'tests/native_sleep_spec.lua').read_text(encoding='utf-8'))
