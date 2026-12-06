"""Explicit package paths shared by build and deployment; never guess by mtime."""
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
VERSION = '0.10.0-preview.4'
DEFAULT_GAME = Path('D:/SteamLibrary/steamapps/common/Cyberpunk 2077')
SOURCE_PACKAGE = ROOT / f'dist/Arrest-and-Jail-{VERSION}.zip'
RUNTIME_PACKAGE = ROOT / f'dist/Arrest-and-Jail-{VERSION}-Vortex.zip'
