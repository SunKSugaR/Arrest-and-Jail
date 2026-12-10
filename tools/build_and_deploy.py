"""Default development workflow: validate, build, deploy AAJ (hot into a running game when possible).

Unchanged handcuff assets and pose checks are reused from the last validated
run (see tools/build_cache.py). Pass --rebuild to run every step from scratch.
"""
import argparse
import os
from pathlib import Path
import subprocess
import sys

from deploy import deploy
from release import DEFAULT_GAME, ROOT, RUNTIME_PACKAGE


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--game', type=Path, default=DEFAULT_GAME)
    parser.add_argument('--dry-run', action='store_true', help='Build and inspect only; never deploy or wait')
    parser.add_argument('--no-hot', action='store_true', help='Always wait for the game to exit')
    parser.add_argument('--rebuild', action='store_true', help='Ignore cached asset builds and validations')
    args = parser.parse_args()
    commands = [
        ['-m', 'unittest', 'discover', '-s', 'tests', '-p', 'test_personal_import.py'],
        ['-m', 'unittest', 'discover', '-s', 'tests', '-p', 'test_deploy.py'],
        ['-m', 'unittest', 'discover', '-s', 'tests', '-p', 'test_build_cache.py'],
        ['-m', 'unittest', 'discover', '-s', 'tests', '-p', 'test_cell_navigation.py'],
        ['-m', 'unittest', 'discover', '-s', 'tests', '-p', 'test_localization.py'],
        ['tools/test.py'],
        ['tools/validate_handcuff_records.py', '--game', str(args.game)],
        ['tools/build_handcuffs.py'],
        ['tools/validate_handcuff_pose.py'],
        ['tools/validate_severe_sleep.py'],
        ['tools/validate_prison_world.py'],
        ['tools/validate_hud.py', '--game', str(args.game)],
        ['tools/validate_installed_scripts.py', '--game', str(args.game)],
        ['tools/build.py'], ['tools/package_vortex.py'],
    ]
    env = {**os.environ, **({'AAJ_REBUILD': '1'} if args.rebuild else {})}
    for command in commands:
        print('RUN: ' + ' '.join(command), flush=True)
        subprocess.run([sys.executable, *command], cwd=ROOT, check=True, env=env)
    deploy(args.game, RUNTIME_PACKAGE, dry_run=args.dry_run, hot=not args.no_hot)


if __name__ == '__main__':
    try:
        main()
    except KeyboardInterrupt:
        raise SystemExit('Cancelled; no further deployment will run.')
    except (OSError, ValueError, RuntimeError, subprocess.SubprocessError) as error:
        raise SystemExit(f'Build/deployment stopped: {error}')
