"""Install an AAJ runtime package; never write Vortex links.

With the game closed every file is replaced directly. With the game running
and RedHotTools installed, scripts and Lua are replaced in place and changed
archives are staged in archive/pc/hot, which RedHotTools swaps into
archive/pc/mod. Anything that cannot be replaced while the game runs falls
back to waiting for the game to exit and then installing normally."""
import argparse
import csv
import datetime
import hashlib
import io
import json
import os
from pathlib import Path, PurePosixPath
import subprocess
import tempfile
import time
from zipfile import ZipFile

from release import CODE_LICENSE, DEFAULT_GAME, IMPORT_TOOL, ITEM_TWEAK, ROOT, RUNTIME_PACKAGE

MOD = 'bin/x64/plugins/cyber_engine_tweaks/mods/arrest_and_jail/'
SCRIPTS = 'r6/scripts/ArrestAndJail/'
ASSETS = {'archive/pc/mod/arrest_and_jail_cell.archive',
          'archive/pc/mod/arrest_and_jail_handcuffs.archive',
          'archive/pc/mod/arrest_and_jail_native_lab.archive',
          'archive/pc/mod/arrest_and_jail_native_lab.archive.xl'}
STATE = '.aaj-deployment.json'
HOT = 'archive/pc/hot/'
HOT_TOOLS = 'red4ext/plugins/RedHotTools/RedHotTools.dll'
HOT_POLLS = 60  # one per second while RedHotTools swaps staged archives


def digest(data):
    return hashlib.sha256(data).hexdigest()


def runtime_path(name):
    p = PurePosixPath(name)
    if chr(92) in name or ':' in name or p.is_absolute() or '..' in p.parts or str(p) != name:
        raise ValueError(f'Unsafe package path: {name}')
    if not (name in (CODE_LICENSE, IMPORT_TOOL, ITEM_TWEAK) or name in ASSETS or name.startswith(MOD) and name.endswith('.lua')
            or name.startswith(SCRIPTS) and name.endswith('.reds')):
        raise ValueError(f'Not an AAJ runtime file: {name}')
    return name


def read_package(package):
    with ZipFile(package) as z:
        result = {}
        for entry in z.infolist():
            name = runtime_path(entry.filename)
            if name.lower() in {n.lower() for n in result}:
                raise ValueError(f'Duplicate package path: {name}')
            result[name] = z.read(entry)
    required = ASSETS | {MOD + 'init.lua', MOD + 'config.lua', SCRIPTS + 'ArrestBridge.reds'}
    if SCRIPTS + 'ItemRecords.reds' in result or ITEM_TWEAK in result:
        required.update({ITEM_TWEAK, SCRIPTS + 'ItemRecords.reds'})
    if not required <= result.keys():
        raise ValueError('Incomplete AAJ runtime package')
    return result


def game_running():
    result = subprocess.run(['tasklist', '/FI', 'IMAGENAME eq Cyberpunk2077.exe', '/FO', 'CSV', '/NH'],
                            capture_output=True, text=True, errors='replace', check=True)
    if result.stderr.strip() or not result.stdout.strip():
        raise RuntimeError('Cannot determine game process state; deployment stopped')
    return any(row and row[0].lower() == 'cyberpunk2077.exe'
               for row in csv.reader(io.StringIO(result.stdout)))


def wait_for_exit(running=game_running, sleep=time.sleep):
    announced = False
    while running():
        if not announced:
            print('WAITING: Cyberpunk2077.exe is running. Close the game normally; deployment will resume automatically.', flush=True)
            announced = True
        sleep(2)
    if announced:
        print('Game exited. Checking deployment conditions again.', flush=True)


def safe_target(game, name):
    target = game / name
    if not target.resolve().is_relative_to(game):
        raise ValueError(f'Path leaves game directory: {name}')
    for part in [target, *target.parents]:
        if part == game:
            break
        if part.is_symlink() or (hasattr(part, 'is_junction') and part.is_junction()):
            raise ValueError(f'Linked path must be removed from its manager first: {name}')
    if target.exists() and (not target.is_file() or target.stat().st_nlink > 1):
        raise ValueError(f'Not a regular unlinked file (possible Vortex hardlink): {name}')
    return target


def check_vortex(game):
    manifest = game / 'vortex.deployment.json'
    if not manifest.exists():
        return
    data = json.loads(manifest.read_text(encoding='utf-8-sig'))
    if not isinstance(data, dict) or not isinstance(data.get('files'), list):
        raise ValueError('Unrecognized Vortex deployment manifest; cannot verify AAJ ownership')
    for row in data['files']:
        name = str(row.get('relPath', '')).replace(chr(92), '/').lower()
        if name in (CODE_LICENSE.lower(), IMPORT_TOOL.lower(), ITEM_TWEAK.lower()) or name.startswith((MOD.lower(), SCRIPTS.lower())) or name in {p.lower() for p in ASSETS}:
            raise ValueError('AAJ is still deployed by Vortex. Remove AAJ there and click Deploy Mods once; other mods may stay enabled.')


def preflight(game, payload):
    if not (game / 'bin/x64/Cyberpunk2077.exe').is_file():
        raise ValueError('Not a Cyberpunk 2077 game directory')
    check_vortex(game)
    state_path = safe_target(game, STATE)
    previous = json.loads(state_path.read_text(encoding='utf-8')) if state_path.exists() else {}
    old = previous.get('files', {})
    if not isinstance(old, dict):
        raise ValueError('Invalid AAJ deployment receipt')
    names = set(payload) | set(old)
    for name in names:
        runtime_path(name)
        target = safe_target(game, name)
        if target.exists():
            current = digest(target.read_bytes())
            if name in old and current != old[name] and (name not in payload or current != digest(payload[name])):
                raise ValueError(f'Local modification needs to be merged before deployment: {name}')
            if name == MOD + 'config.lua' and name not in old and current != digest(payload[name]):
                raise ValueError('Existing config.lua has local/unknown changes; merge it before the first direct deployment')
    return names


def atomic_write(target, data):
    target.parent.mkdir(parents=True, exist_ok=True)
    fd, name = tempfile.mkstemp(prefix='.aaj-', dir=target.parent)
    temporary = Path(name)
    try:
        with os.fdopen(fd, 'wb') as f:
            f.write(data)
            f.flush()
            os.fsync(f.fileno())
        os.replace(temporary, target)
    finally:
        temporary.unlink(missing_ok=True)


def backup_files(game, names, backup_root):
    stamp = datetime.datetime.now(datetime.timezone(datetime.timedelta(hours=8))).strftime('%Y%m%d-%H%M%S-%f')
    backup = backup_root / ('deploy-' + stamp)
    backup.mkdir(parents=True, exist_ok=False)
    originals = {}
    for name in sorted(names | {STATE}):
        target = safe_target(game, name)
        data = target.read_bytes() if target.exists() else None
        originals[name] = data
        if data is not None:
            saved = backup / 'files' / name
            saved.parent.mkdir(parents=True, exist_ok=True)
            saved.write_bytes(data)
    return backup, originals


def hot_deploy(game, package, package_bytes, payload, backup_root, running, sleep):
    """Install into the running game. Returns the report, or None to fall back."""
    lock = safe_target(game, '.aaj-deployment.lock')
    with lock.open('x', encoding='utf-8') as f:
        f.write(str(os.getpid()))
    staged = []
    try:
        names = preflight(game, payload)
        changed = {n for n in names if n not in payload or not (game / n).is_file()
                   or (game / n).read_bytes() != payload[n]}
        archives = {n for n in changed if n.endswith('.archive')}
        if any(n not in payload for n in archives):
            print('HOT: a retired archive is loaded by the game; finishing after the game exits.', flush=True)
            return None
        backup, _ = backup_files(game, names, backup_root)
        report = {'status': 'hot_prepared', 'game': str(game), 'package': str(package),
                  'package_sha256': digest(package_bytes), 'backup': str(backup),
                  'files': {n: digest(b) for n, b in payload.items()},
                  'retired': sorted(names - payload.keys()), 'hot_archives': sorted(archives)}
        report_path = backup / 'deployment.json'
        report_path.write_text(json.dumps(report, indent=2), encoding='utf-8')
        try:
            for name in sorted(changed - archives):
                target = safe_target(game, name)
                if name in payload:
                    atomic_write(target, payload[name])
                else:
                    target.unlink(missing_ok=True)
        except OSError as error:
            print(f'HOT: {error}; finishing after the game exits.', flush=True)
            return None
        for name in sorted(archives):
            hot = safe_target(game, HOT + PurePosixPath(name).name)
            atomic_write(hot, payload[name])
            staged.append(hot)
        if archives:
            print(f'HOT: staged {len(archives)} archive(s) for RedHotTools; waiting for the swap.', flush=True)
        for _ in range(HOT_POLLS):
            if all((game / n).read_bytes() == payload[n] for n in archives):
                break
            if not running():
                print('HOT: game exited before RedHotTools swapped the archives.', flush=True)
                return None
            sleep(1)
        else:
            print('HOT: RedHotTools did not swap the archives in time; finishing after the game exits.', flush=True)
            return None
        for name, data in payload.items():
            if (game / name).read_bytes() != data:
                raise RuntimeError(f'Installed file verification failed: {name}')
        report['status'] = 'installed_hot'
        atomic_write(safe_target(game, STATE), json.dumps(report, indent=2).encode('utf-8'))
        report_path.write_text(json.dumps(report, indent=2), encoding='utf-8')
        print(f'HOT DEPLOYED: {package.name}; verified {len(payload)} files into the running game. Backup: {backup}', flush=True)
        if ITEM_TWEAK in changed:
            print('Restart the game to apply the updated TweakXL item records and scripts together.', flush=True)
        else:
            print('In game: RedHotTools reload scripts if .reds changed, CET "Reload all mods" if Lua changed; '
                  'reload the save for entity, animation or item changes.', flush=True)
        return report
    finally:
        for hot in staged:
            hot.unlink(missing_ok=True)
        lock.unlink(missing_ok=True)


def deploy(game, package, backup_root=ROOT / 'backups', dry_run=False,
           running=game_running, sleep=time.sleep, hot=True):
    game = game.resolve()
    package = package.resolve()
    package_bytes = package.read_bytes()
    payload = read_package(io.BytesIO(package_bytes))
    if dry_run:
        names = preflight(game, payload)
        report = {'dry_run': True, 'game': str(game), 'package': str(package),
                  'files': len(payload), 'retired': sorted(names - payload.keys()), 'would_wait': running(),
                  'hot_reload': (game / HOT_TOOLS).is_file()}
        print(json.dumps(report, ensure_ascii=False, indent=2))
        return report
    if hot and running():
        if (game / HOT_TOOLS).is_file():
            report = hot_deploy(game, package, package_bytes, payload, backup_root, running, sleep)
            if report is not None:
                return report
        else:
            print('HOT: RedHotTools is not installed, so archives cannot be swapped in a running game.', flush=True)
    wait_for_exit(running, sleep)
    preflight(game, payload)
    lock = safe_target(game, '.aaj-deployment.lock')
    with lock.open('x', encoding='utf-8') as f:
        f.write(str(os.getpid()))
    try:
        names = preflight(game, payload)
        backup, originals = backup_files(game, names, backup_root)
        report = {'status': 'prepared', 'game': str(game), 'package': str(package),
                  'package_sha256': digest(package_bytes), 'backup': str(backup),
                  'files': {n: digest(b) for n, b in payload.items()},
                  'retired': sorted(names - payload.keys()),
                  'previously_absent': [n for n, b in originals.items() if b is None]}
        report_path = backup / 'deployment.json'
        report_path.write_text(json.dumps(report, indent=2), encoding='utf-8')
        changed = []
        try:
            preflight(game, payload)
            for name in sorted(names):
                if running():
                    raise RuntimeError('Game started during deployment; restoring previous files. Run deployment again after exiting.')
                target = safe_target(game, name)
                changed.append(name)
                if name in payload:
                    atomic_write(target, payload[name])
                else:
                    target.unlink(missing_ok=True)
            for name, data in payload.items():
                if (game / name).read_bytes() != data:
                    raise RuntimeError(f'Installed file verification failed: {name}')
            if running():
                raise RuntimeError('Game started before deployment completed; rolling back')
            report['status'] = 'installed'
            changed.append(STATE)
            atomic_write(safe_target(game, STATE), json.dumps(report, indent=2).encode('utf-8'))
        except BaseException as error:
            failures = []
            for name in reversed(changed):
                try:
                    target = safe_target(game, name)
                    if originals[name] is None:
                        target.unlink(missing_ok=True)
                    else:
                        atomic_write(target, originals[name])
                except Exception as rollback_error:
                    failures.append(f'{name}: {rollback_error}')
            report.update(status='rollback_failed' if failures else 'rolled_back', error=str(error), rollback_errors=failures)
            report_path.write_text(json.dumps(report, indent=2), encoding='utf-8')
            if failures:
                raise RuntimeError(f'Rollback incomplete; recover files from {backup}: {failures}') from error
            raise
        report_path.write_text(json.dumps(report, indent=2), encoding='utf-8')
        print(f'DEPLOYED: {package.name}; verified {len(payload)} files. You can now start the game. Backup: {backup}', flush=True)
        return report
    finally:
        lock.unlink(missing_ok=True)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--game', type=Path, default=DEFAULT_GAME)
    parser.add_argument('--package', type=Path, default=RUNTIME_PACKAGE)
    parser.add_argument('--dry-run', action='store_true')
    parser.add_argument('--no-hot', action='store_true', help='Always wait for the game to exit')
    args = parser.parse_args()
    try:
        deploy(args.game, args.package, dry_run=args.dry_run, hot=not args.no_hot)
    except (OSError, ValueError, RuntimeError, subprocess.SubprocessError) as error:
        parser.exit(1, f'Deployment stopped: {error}' + chr(10))
    except KeyboardInterrupt:
        parser.exit(130, 'Deployment cancelled.' + chr(10))


if __name__ == '__main__':
    main()
