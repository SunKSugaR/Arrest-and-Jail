"""Explicit package paths shared by build and deployment; never guess by mtime."""
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
VERSION = '1.0.0-preview.4'
IMPORT_TOOL = 'tools/ArrestAndJail/import_legacy.py'
CODE_LICENSE = 'tools/ArrestAndJail/LICENSE'
ITEM_TWEAK = 'r6/tweaks/ArrestAndJail/items.yaml'
DEFAULT_GAME = Path('D:/SteamLibrary/steamapps/common/Cyberpunk 2077')
SOURCE_PACKAGE = ROOT / f'dist/Arrest-and-Jail-{VERSION}.zip'
RUNTIME_PACKAGE = ROOT / f'dist/Arrest-and-Jail-{VERSION}-Vortex.zip'
