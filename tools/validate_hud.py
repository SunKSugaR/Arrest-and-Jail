"""Compile AAJ native-device prototype offline; never write into the game."""
import argparse
import hashlib
import json
import subprocess
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
parser = argparse.ArgumentParser(description=__doc__)
parser.add_argument('--game', type=Path, default=Path('D:/SteamLibrary/steamapps/common/Cyberpunk 2077'))
parser.add_argument('--compiler', type=Path, default=ROOT/'.tools/redscript-cli-0.5.31.exe')
args = parser.parse_args()
source = ROOT/'r6/scripts/ArrestAndJail'
bundle = args.game/'r6/cache/final.redscripts'
codeware = args.game/'red4ext/plugins/Codeware/Scripts'
tweakxl = args.game/'red4ext/plugins/TweakXL/Scripts'
output = ROOT/'build/native-devices/AAJ-validation.redscripts'
output.parent.mkdir(parents=True, exist_ok=True)
report = output.parent/'validation.json'
report.unlink(missing_ok=True)
if not args.compiler.is_file() or not bundle.is_file():
    raise SystemExit('Need both CLI versions, Codeware sources and installed vanilla final.redscripts (read-only baseline).')
baseline_hash = hashlib.sha256(bundle.read_bytes()).hexdigest()
baseline = output.parent/'vanilla-uncompressed.redscripts'
empty = output.parent/'empty'
empty.mkdir(exist_ok=True)
subprocess.run([str(ROOT/'.tools/redscript-cli-1.0.4.exe'), 'compile', '-s', str(empty),
                '-b', str(bundle), '-o', str(baseline)], check=True, capture_output=True)
output.unlink(missing_ok=True)  # v0.5 CLI can return zero even on a compile error.
subprocess.run([str(args.compiler), 'compile', '-s', str(codeware), '-s', str(tweakxl), '-s', str(source), '-b', str(baseline), '-o', str(output)], check=True)
if not output.is_file() or output.stat().st_size == 0:
    raise SystemExit('Compiler did not produce a bundle; see diagnostics above.')
mod_settings = args.game/'red4ext/plugins/mod_settings'
with_settings = output.parent/'AAJ-with-mod-settings.redscripts'
with_settings.unlink(missing_ok=True)
subprocess.run([str(args.compiler), 'compile', '-s', str(codeware), '-s', str(tweakxl), '-s', str(mod_settings),
                '-s', str(source), '-b', str(baseline), '-o', str(with_settings)], check=True)
assert with_settings.is_file() and with_settings.stat().st_size>0, 'Mod Settings compilation failed'
assert hashlib.sha256(bundle.read_bytes()).hexdigest() == baseline_hash
report.write_text(json.dumps({
    'status': 'passed', 'kind': 'offline compilation against vanilla bundle plus installed Codeware sources',
    'baseline_sha256': baseline_hash,
    'sources': {p.relative_to(ROOT).as_posix(): hashlib.sha256(p.read_bytes()).hexdigest()
                for p in sorted(source.rglob('*.reds'))},
    'runtime_verified': False,
    'optional_mod_settings': 'compiled both absent and with installed Mod Settings sources',
}, indent=2), encoding='utf-8')
print(report)
