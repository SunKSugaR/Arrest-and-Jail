"""Import AAJ's personal JSON into TweakXL and missing Mod Settings options."""
import argparse
import json
import os
import re
import tempfile
from decimal import Decimal, ROUND_HALF_UP
from pathlib import Path


LEGACY = Path('bin/x64/plugins/cyber_engine_tweaks/mods/arrest_and_jail')
OUTPUT = Path('r6/tweaks/AAJPersonal/preferences.yaml')
BOOLS = ('severeHandcuffsEnabled', 'severeArrestEnabled', 'prisonCombatRestriction',
         'prisonPoliceSuppression', 'custodyEnabled', 'knockdownArrest', 'policeControlAI')
RANGES = {'finePerStar': (0, 100000), 'secondsPerStar': (10, 3600),
          'gameHoursPerStar': (1, 168), 'officerDistance': (3, 30), 'blindfoldRange': (0, 10)}


def read_object(folder, name):
    path = folder / name
    if not path.exists():
        return {}
    try:
        obj = json.loads(path.read_text(encoding='utf-8-sig'), parse_float=Decimal, parse_int=Decimal)
    except (ValueError, UnicodeError) as exc:
        raise ValueError(f'{path}: {exc}') from exc
    if obj == []:  # CET can serialize an empty Lua table as an array.
        return {}
    if not isinstance(obj, dict):
        raise ValueError(f'{path}: expected a JSON object')
    return obj


def number(value, name, low, high):
    if not isinstance(value, Decimal) or not value.is_finite() or not low <= value <= high:
        raise ValueError(f'{name}: expected a number between {low} and {high}')
    return value


def gameplay_flats(settings):
    flats = {}
    for key in BOOLS:
        if key in settings:
            if type(settings[key]) is not bool:
                raise ValueError(f'settings.json {key}: expected true or false')
            flats[key] = ('Bool', str(settings[key]).lower())
    for key, limits in RANGES.items():
        if key in settings:
            value = number(settings[key], f'settings.json {key}', *limits)
            if key in ('officerDistance', 'blindfoldRange'):
                flats[key] = ('Float', float(value))
            elif value == int(value):
                flats[key] = ('Int32', int(value))
            else:
                raise ValueError(f'settings.json {key}: expected an integer')

    return flats


def render(folder, settings):
    flats = settings.copy()
    prison = read_object(folder, 'prison.json')
    selected = number(prison.get('selectedFacility', Decimal(1)), 'prison.json selectedFacility', 1, 2)
    if selected not in (1, 2):
        raise ValueError('prison.json selectedFacility: expected 1 or 2')
    flats['selected'] = ('Int32', int(selected))
    locations = read_object(folder, 'locations.json')
    points = {key: prison.get(key) for key in ('origin', 'severeOrigin', 'previewReturn')}
    points.update({key: locations.get(key) for key in ('jail', 'release')})
    active = prison.get('activeFacility')
    if active is not None:
        if not isinstance(active, dict) or type(active.get('id')) is not Decimal or active['id'] not in (1, 2):
            raise ValueError('prison.json activeFacility: expected a facility id and origin')
        if active['id'] == selected:
            points['activeOrigin'] = active['origin'] if 'origin' in active else {}
    for key, point in points.items():
        if point is None:
            continue
        if not isinstance(point, dict):
            raise ValueError(f'{key}: expected a position object')
        for axis in ('x', 'y', 'z', 'yaw'):
            value = number(point.get(axis), f'{key}.{axis}', -1000000, 1000000)
            flats[f'{key}_{axis}'] = ('Int32', int((value * 1000).to_integral_value(rounding=ROUND_HALF_UP)))
        flats[f'{key}_valid'] = ('Bool', 'true')
    return ''.join(f'AAJPersonal.{key}:\n  $type: {kind}\n  $value: {value}\n'
                   for key, (kind, value) in flats.items()).encode('ascii')


def merge_menu_settings(original, settings):
    """Insert only missing AAJ keys. Keep the original encoding, comments and other sections."""
    if not settings:
        return original
    if b'\x00' in original:
        raise ValueError('Mod Settings user.ini has an unsupported encoding')
    # Operate on bytes so third-party labels and comments survive verbatim.
    bom = b'\xef\xbb\xbf' if original.startswith(b'\xef\xbb\xbf') else b''
    lines = original[len(bom):].splitlines(keepends=True)
    newline = b'\r\n' if b'\r\n' in original or not original else b'\n'
    section = b'aajgameplaysettings'
    in_aaj = found = False
    end = len(lines)
    missing = {key.encode('ascii').lower(): (key, value) for key, (_, value) in settings.items()}
    for index, line in enumerate(lines):
        stripped = line.strip()
        if stripped.startswith(b'['):
            header = re.fullmatch(rb'\[([^\]]+)\]\s*(?:[;#].*)?', stripped)
            if not header:
                raise ValueError('Mod Settings user.ini has an invalid section header')
            if in_aaj:
                end = index
            in_aaj = header[1].strip().lower() == section
            if in_aaj and found:
                raise ValueError('Mod Settings user.ini has duplicate AAJ sections')
            found |= in_aaj
        elif in_aaj and b'=' in stripped:
            missing.pop(stripped.split(b'=', 1)[0].strip().lower(), None)
    if not missing:
        return original
    prefix = b''.join(lines[:end])
    if prefix and not prefix.endswith(b'\n'):
        prefix += newline
    if not found:
        prefix += (newline if prefix else b'') + b'[AAJGameplaySettings]' + newline
    additions = b''.join(f'{key} = {value}'.encode('ascii') + newline for key, value in missing.values())
    return bom + prefix + additions + b''.join(lines[end:])


def seed_menu(path, settings):
    original = path.read_bytes() if path.exists() else None
    data = merge_menu_settings(original or b'', settings)
    if data == (original or b''):
        return
    if path.is_symlink() or (original is not None and path.stat().st_nlink > 1):
        raise ValueError(f'{path} is linked. Import these options through the Mod Settings menu.')
    with tempfile.NamedTemporaryFile(dir=path.parent, delete=False) as tmp:
        temp = Path(tmp.name)
    try:
        temp.write_bytes(data)
        if original is None:
            os.link(temp, path)
        else:
            if path.read_bytes() != original:
                raise ValueError(f'{path} changed during import. Close the game and retry.')
            os.replace(temp, path)
    finally:
        temp.unlink(missing_ok=True)


def convert(game):
    folder = game / LEGACY
    if not any((folder / name).is_file() for name in ('settings.json', 'prison.json', 'locations.json')):
        raise ValueError(f'No AAJ personal JSON found in {folder}')
    settings = gameplay_flats(read_object(folder, 'settings.json'))
    data = render(folder, settings)
    output = game / OUTPUT
    output.parent.mkdir(parents=True, exist_ok=True)
    # Publish a complete file without overwriting another import or a player's edits.
    with tempfile.NamedTemporaryFile(dir=output.parent, suffix='.tmp', delete=False) as tmp:
        temp = Path(tmp.name)
    try:
        temp.write_bytes(data)
        try:
            os.link(temp, output)
        except FileExistsError:
            if output.read_bytes() != data:
                raise ValueError(f'{output} already contains different preferences. Move it to a backup before reimporting.')
    finally:
        temp.unlink(missing_ok=True)
    mod_settings = game / 'red4ext/plugins/mod_settings'
    if (mod_settings / 'mod_settings.dll').is_file():
        seed_menu(mod_settings / 'user.ini', settings)
    return output


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--game', type=Path, default=Path(__file__).resolve().parents[2])
    try:
        print(convert(parser.parse_args().game))
    except (OSError, ValueError) as exc:
        parser.exit(1, f'Import stopped: {exc}\n')
