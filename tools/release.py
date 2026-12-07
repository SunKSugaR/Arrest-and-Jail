"""Explicit package paths shared by build and deployment; never guess by mtime."""
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
VERSION = '0.10.2'
ITEM_TWEAK = 'r6/tweaks/ArrestAndJail/items.yaml'
DEFAULT_GAME = Path('D:/SteamLibrary/steamapps/common/Cyberpunk 2077')
SOURCE_PACKAGE = ROOT / f'dist/Arrest-and-Jail-{VERSION}.zip'
RUNTIME_PACKAGE = ROOT / f'dist/Arrest-and-Jail-{VERSION}-Vortex.zip'
