"""Filesystem integration tests in temporary fake games; no installed game writes."""
import contextlib
import io
import json
import os
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest
from unittest.mock import patch
from zipfile import ZipFile

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / 'tools'))
import deploy as installer
import build_and_deploy


class DeploymentTests(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory()
        self.addCleanup(self.temp.cleanup)
        self.root = Path(self.temp.name)
        self.game = self.root / 'game'
        self.write('bin/x64/Cyberpunk2077.exe', b'fake executable')
        self.package = self.root / 'release.zip'
        self.payload = {name: b'asset' for name in installer.ASSETS}
        self.payload.update({installer.MOD + 'init.lua': b'new code',
                             installer.MOD + 'config.lua': b'default config',
                             installer.SCRIPTS + 'ArrestBridge.reds': b'new script'})
        self.pack()
        self.output = contextlib.redirect_stdout(io.StringIO())
        self.output.__enter__()
        self.addCleanup(self.output.__exit__, None, None, None)

    def write(self, name, data):
        target = self.game / name
        target.parent.mkdir(parents=True, exist_ok=True)
        target.write_bytes(data)
        return target

    def pack(self):
        with ZipFile(self.package, 'w') as z:
            for name, data in self.payload.items():
                z.writestr(name, data)

    def run_deploy(self, **kwargs):
        return installer.deploy(self.game, self.package, self.root / 'backups',
                                **({'running': lambda: False} | kwargs))

    def snapshot(self):
        return {p.relative_to(self.game).as_posix(): p.read_bytes()
                for p in self.game.rglob('*') if p.is_file()}

    def test_wait_then_install_preserving_settings_and_other_mods(self):
        self.write('vortex.deployment.json', json.dumps({'files': [{'relPath': 'r6/scripts/Other.reds'}]}).encode())
        self.write(installer.MOD + 'settings.json', b'user settings')
        self.write(installer.MOD + 'prison.json', b'user prison')
        self.write('r6/scripts/Other.reds', b'other mod')
        before = self.snapshot()
        states = iter([True, True, False])
        sleeps = []

        def sleep(seconds):
            self.assertEqual(self.snapshot(), before, 'Waiting must not write into the game')
            sleeps.append(seconds)

        report = self.run_deploy(running=lambda: next(states, False), sleep=sleep)
        self.assertEqual(sleeps, [2, 2])
        self.assertEqual(report['status'], 'installed')
        for name, data in self.payload.items():
            self.assertEqual((self.game / name).read_bytes(), data)
        for name, data in before.items():
            self.assertEqual((self.game / name).read_bytes(), data)
        self.assertTrue((self.game / installer.STATE).is_file())

    def test_vortex_aaj_ownership_blocks_without_writes(self):
        self.write('vortex.deployment.json', json.dumps({'files': [{'relPath': installer.MOD + 'init.lua'}]}).encode())
        before = self.snapshot()
        with self.assertRaisesRegex(ValueError, 'still deployed by Vortex'):
            self.run_deploy()
        self.assertEqual(before, self.snapshot())

    def test_hardlink_never_changes_staging(self):
        target = self.write(installer.MOD + 'init.lua', b'vortex content')
        staging = self.root / 'vortex-staging.lua'
        os.link(target, staging)
        before = self.snapshot()
        with self.assertRaisesRegex(ValueError, 'hardlink'):
            self.run_deploy()
        self.assertEqual(staging.read_bytes(), b'vortex content')
        self.assertEqual(before, self.snapshot())

    def test_retired_owned_code_removed_with_backup(self):
        old_name = installer.SCRIPTS + 'Retired.reds'
        self.payload[old_name] = b'old code'
        self.pack()
        self.run_deploy()
        del self.payload[old_name]
        self.payload[installer.MOD + 'init.lua'] = b'next release'
        self.pack()
        report = self.run_deploy()
        self.assertFalse((self.game / old_name).exists())
        self.assertEqual((Path(report['backup']) / 'files' / old_name).read_bytes(), b'old code')

    def test_local_edits_are_not_silently_overwritten(self):
        self.run_deploy()
        self.write(installer.MOD + 'config.lua', b'custom edit')
        before = self.snapshot()
        with self.assertRaisesRegex(ValueError, 'Local modification'):
            self.run_deploy()
        self.assertEqual(self.snapshot(), before)

    def test_mid_copy_error_restores_original_files_and_receipt(self):
        self.run_deploy()
        before = self.snapshot()
        self.payload[installer.MOD + 'init.lua'] = b'changed'
        self.payload[installer.SCRIPTS + 'New.reds'] = b'new'
        self.pack()
        real_write = installer.atomic_write
        failed = False

        def fail_once(target, data):
            nonlocal failed
            if target.name == 'New.reds' and not failed:
                failed = True
                raise OSError('injected disk failure')
            return real_write(target, data)

        with patch.object(installer, 'atomic_write', side_effect=fail_once):
            with self.assertRaisesRegex(OSError, 'injected disk failure'):
                self.run_deploy()
        self.assertEqual(self.snapshot(), before)
        reports = [json.loads(p.read_text()) for p in (self.root / 'backups').glob('*/deployment.json')]
        self.assertIn('rolled_back', [r['status'] for r in reports])

    def test_game_restart_during_copy_rolls_back(self):
        before = self.snapshot()
        states = iter([False, False, True])
        with self.assertRaisesRegex(RuntimeError, 'Game started'):
            self.run_deploy(running=lambda: next(states, True))
        self.assertEqual(self.snapshot(), before)

    def test_dry_run_does_not_wait_or_write(self):
        before = self.snapshot()
        report = self.run_deploy(dry_run=True, running=lambda: True,
                                 sleep=lambda _: self.fail('Dry run must not wait'))
        self.assertTrue(report['would_wait'])
        self.assertEqual(self.snapshot(), before)
        self.assertFalse((self.root / 'backups').exists())

    def test_invalid_package_is_rejected_before_wait(self):
        for name in ['../outside.lua', installer.MOD + '../outside.lua', installer.MOD + 'settings.json']:
            with self.subTest(name=name):
                with ZipFile(self.package, 'w') as z:
                    z.writestr(name, 'bad')
                with self.assertRaises(ValueError):
                    self.run_deploy(running=lambda: self.fail('Invalid package must not wait'))

    def test_existing_lock_blocks_parallel_deploy(self):
        self.write('.aaj-deployment.lock', b'other process')
        before = self.snapshot()
        with self.assertRaises(FileExistsError):
            self.run_deploy()
        self.assertEqual(before, self.snapshot())

    def test_tasklist_failure_is_not_treated_as_game_exit(self):
        with patch.object(installer.subprocess, 'run', side_effect=subprocess.CalledProcessError(1, 'tasklist')):
            with self.assertRaises(subprocess.CalledProcessError):
                installer.game_running()

    def test_build_failure_never_starts_deployment(self):
        with patch.object(sys, 'argv', ['build_and_deploy.py']), \
                patch.object(build_and_deploy.subprocess, 'run', side_effect=subprocess.CalledProcessError(1, 'validation')), \
                patch.object(build_and_deploy, 'deploy') as deploy:
            with self.assertRaises(subprocess.CalledProcessError):
                build_and_deploy.main()
            deploy.assert_not_called()


if __name__ == '__main__':
    unittest.main()
