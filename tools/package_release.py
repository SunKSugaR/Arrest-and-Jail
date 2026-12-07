"""Prepare the Nexus/GitHub release upload files without installing into the game."""
import hashlib
import json
from pathlib import Path
import shutil
import subprocess
import sys

from deploy import read_package
from release import ROOT, RUNTIME_PACKAGE, VERSION


def main():
    # Reuse resource/script hash validation; neither command deploys or waits.
    for tool in ('build.py', 'package_vortex.py'):
        subprocess.run([sys.executable, str(ROOT/'tools'/tool)], cwd=ROOT, check=True)
    payload = read_package(RUNTIME_PACKAGE)
    output = ROOT/'dist/nexus'/VERSION
    output.mkdir(parents=True, exist_ok=True)
    files = {f'Arrest-and-Jail-{VERSION}.zip': RUNTIME_PACKAGE,
             'INSTALL.md': ROOT/'docs/INSTALL.md',
             'CHANGELOG.md': ROOT/'docs/CHANGELOG.md',
             'NEXUS-DESCRIPTION.txt': ROOT/'docs/NEXUS-DESCRIPTION.txt',
             'NEXUS-SUMMARY.txt': ROOT/'docs/NEXUS-SUMMARY.txt',
             'NEXUS-FILE-DESCRIPTION.txt': ROOT/'docs/NEXUS-FILE-DESCRIPTION.txt',
             'HEADER.png': ROOT/'assets/marketing/arrest-and-jail-header-1600x800.png'}
    for name, source in files.items():
        shutil.copyfile(source, output/name)
    assert read_package(output/f'Arrest-and-Jail-{VERSION}.zip') == payload
    commit = subprocess.check_output(['git', 'rev-parse', 'HEAD'], cwd=ROOT, text=True).strip()
    metadata = {'version': VERSION, 'source_commit': commit,
                'installer': f'Arrest-and-Jail-{VERSION}.zip', 'runtime_files': len(payload),
                'installation': 'Vortex or extract into the Cyberpunk 2077 installation directory',
                'dependencies_bundled': False}
    (output/'release.json').write_text(json.dumps(metadata, indent=2)+'\n', encoding='utf-8')
    names = [*files, 'release.json']
    checksums = ''.join(f'{hashlib.sha256((output/name).read_bytes()).hexdigest()}  {name}\n' for name in sorted(names))
    (output/'SHA256SUMS.txt').write_text(checksums, encoding='utf-8', newline='\n')
    print(f'Release upload directory: {output}')
    print(f'Installer: Arrest-and-Jail-{VERSION}.zip ({len(payload)} runtime files; no build tools required by players)')
    print('No game files were installed or modified.')


if __name__ == '__main__':
    main()
