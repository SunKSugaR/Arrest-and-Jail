"""Skip a deterministic build step when nothing it read or produced has changed.

A step calls ``reuse()`` first. While it runs, an audit hook records every file
under the repository that Python opens (excluding the step's own work tree)
and every file or directory passed to a subprocess, which covers WolvenKit
inputs and the game path. ``save()`` then stores the digests of those inputs,
the step's outputs and the WolvenKit CLI. The next run reuses the previous
result only when every recorded digest still matches. Set AAJ_REBUILD=1 to
force a full rebuild.
"""
import hashlib
import json
import os
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
TOOL = ROOT / '.tools/wolvenkit10/WolvenKit.CLI.dll'
_reads = set()
_external = set()
_ignored = []
_active = False


def _hook(event, args):
    if not _active:
        return
    if event == 'open' and isinstance(args[0], (str, bytes, os.PathLike)):
        mode = str(args[1] or 'r')
        if 'r' in mode and not any(c in mode for c in 'wax+'):
            _note(os.fsdecode(args[0]))
    elif event == 'subprocess.Popen':
        command = args[1]
        if command is None:
            return
        # On Windows Popen audits the flattened command line, not the list.
        if isinstance(command, bytes):
            command = os.fsdecode(command)
        if isinstance(command, (str, os.PathLike)):
            command = _split(os.fspath(command))
        for arg in command:
            if isinstance(arg, (str, os.PathLike)) and os.path.isabs(arg) and os.path.exists(arg):
                _note(os.fspath(arg), subprocess=True)


def _split(line):
    if os.name != 'nt':
        import shlex
        return shlex.split(line)
    import ctypes
    from ctypes import wintypes
    parse = ctypes.windll.shell32.CommandLineToArgvW
    parse.argtypes = [wintypes.LPCWSTR, ctypes.POINTER(ctypes.c_int)]
    parse.restype = ctypes.POINTER(wintypes.LPWSTR)
    count = ctypes.c_int()
    argv = parse(line, ctypes.byref(count))
    try:
        return [argv[i] for i in range(count.value)]
    finally:
        ctypes.windll.kernel32.LocalFree(argv)


def _note(path, subprocess=False):
    try:
        path = Path(path).resolve()
    except OSError:
        return
    if any(path == d or d in path.parents for d in _ignored):
        return
    # Never fingerprint the repository itself, a drive or any ancestor directory.
    if path == ROOT or path in ROOT.parents or path.parent == path:
        return
    if ROOT in path.parents:
        if path.is_file():
            _reads.add(path)
        elif subprocess and path.is_dir():
            _external.add(path)
    elif subprocess:
        _external.add(path)


def _digest(path):
    h = hashlib.sha256()
    with open(path, 'rb') as f:
        for block in iter(lambda: f.read(1 << 20), b''):
            h.update(block)
    return h.hexdigest()


def _tree(path):
    """Fingerprint a directory or file outside the work tree by name, size and mtime."""
    path = Path(path)
    if path.is_file():
        s = path.stat()
        return [[path.name, s.st_size, s.st_mtime_ns]]
    rows = []
    # A game directory is too large to hash. Its base archives and executable
    # decide what WolvenKit reads; mod archives (including AAJ's own) are not used.
    if (path / 'archive/pc/content').is_dir():
        files = sorted([*path.glob('archive/pc/content/*.archive'), *path.glob('archive/pc/ep1/*.archive'),
                        *path.glob('bin/x64/*.exe')])
    else:
        files = sorted(path.rglob('*'))
    for f in files:
        if f.is_file():
            s = f.stat()
            rows.append([f.relative_to(path).as_posix(), s.st_size, s.st_mtime_ns])
    return rows


def _modules():
    tools = ROOT / 'tools'
    return {Path(m.__file__).resolve() for m in list(sys.modules.values())
            if getattr(m, '__file__', None) and Path(m.__file__).resolve().parent == tools}


def _state(inputs, external, outputs):
    return {'version': 1, 'tool': _digest(TOOL) if TOOL.is_file() else None,
            'inputs': {p.relative_to(ROOT).as_posix(): _digest(p) for p in sorted(inputs)},
            'external': {str(p): _tree(p) for p in sorted(external)},
            'outputs': {p.relative_to(ROOT).as_posix(): _digest(p) for p in sorted(outputs)}}


def reuse(state_path, work):
    """Return True when the previous run's results are still valid. Otherwise start recording."""
    global _active
    _ignored[:] = [Path(w).resolve() for w in ([work] if isinstance(work, (str, os.PathLike)) else work)]
    state_path = Path(state_path)
    if os.environ.get('AAJ_REBUILD') != '1' and state_path.is_file():
        try:
            old = json.loads(state_path.read_text(encoding='utf-8'))
            inputs = {ROOT / p for p in old['inputs']} | _modules()
            outputs = [ROOT / p for p in old['outputs']]
            if (all(p.is_file() for p in [*inputs, *outputs])
                    and _state(inputs, {Path(p) for p in old['external']}, outputs) == old):
                return True
        except (OSError, ValueError, KeyError, TypeError):
            pass
    state_path.unlink(missing_ok=True)
    _reads.clear()
    _external.clear()
    _active = True
    return False


def save(state_path, outputs):
    """Record what a successful run read and produced."""
    global _active
    _active = False
    inputs = (_reads | _modules()) - {Path(p).resolve() for p in outputs}
    state = _state(inputs, _external, [Path(p).resolve() for p in outputs])
    Path(state_path).write_text(json.dumps(state, indent=2), encoding='utf-8')


sys.addaudithook(_hook)
