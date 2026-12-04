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
for file in sorted(MOD.rglob('*.lua')):
    lua.execute('assert(loadfile(...))', file.as_posix())
print('LuaJIT 2.1: all mod files parse', flush=True)
lua.execute((ROOT / 'tests/settings_spec.lua').read_text(encoding='utf-8'))
lua.execute((ROOT / 'tests/core_spec.lua').read_text(encoding='utf-8'))
lua.execute((ROOT / 'tests/custody_spec.lua').read_text(encoding='utf-8'))
lua.execute((ROOT / 'tests/police_spec.lua').read_text(encoding='utf-8'))
lua.execute((ROOT / 'tests/arrest_trace_spec.lua').read_text(encoding='utf-8'))
lua.execute((ROOT / 'tests/adapter_spec.lua').read_text(encoding='utf-8'))
lua.execute((ROOT / 'tests/prison_spec.lua').read_text(encoding='utf-8'))
lua.execute((ROOT / 'tests/native_sleep_spec.lua').read_text(encoding='utf-8'))
